// Unified platform patcher for HanLink (pure Dart, zero package dependencies).
// Usage: dart --disable-dart-dev tool/patch_platforms.dart [projectRoot]
//
// Copies native stream bridge templates and patches AndroidManifest, Windows
// runner sources/CMake, and macOS entitlements/plist deterministically on all OSes.

import 'dart:convert';
import 'dart:io';

late final String root;

String p(String rel) => '$root/$rel';

String readUtf8(String path) {
  return File(path).readAsStringSync(encoding: utf8).replaceFirst('﻿', '');
}

void writeUtf8(String path, String content) {
  final parent = File(path).parent;
  if (!parent.existsSync()) parent.createSync(recursive: true);
  File(path).writeAsStringSync(content, encoding: utf8, flush: true);
}

void copyTemplate(String relSrc, String relDst) {
  final src = File(p(relSrc));
  if (!src.existsSync()) {
    throw StateError('Missing template: ${src.path}');
  }
  writeUtf8(p(relDst), readUtf8(src.path));
  stdout.writeln('  copied $relSrc -> $relDst');
}

void main(List<String> args) {
  root = (args.isNotEmpty ? args.first : Directory.current.path)
      .replaceAll('\\', '/');
  if (root.endsWith('/')) root = root.substring(0, root.length - 1);

  stdout.writeln('Running HanLink unified platform patcher at $root');
  _patchAndroid();
  _patchWindows();
  _patchMacOS();
  stdout.writeln('All platform patches applied OK.');
}

// ---------------- Android ----------------

String _addAndroidPermission(String xml, String perm) {
  if (xml.contains('android:name="$perm"')) return xml;
  final m = RegExp(r'<manifest\b[^>]*>').firstMatch(xml);
  if (m == null) throw StateError('AndroidManifest.xml missing <manifest>');
  final insert = '\n    <uses-permission android:name="$perm" />';
  return xml.substring(0, m.end) + insert + xml.substring(m.end);
}

String _setAppAttr(String xml, String key, String value) {
  return xml.replaceFirstMapped(RegExp(r'<application\b[^>]*>'), (m) {
    var tag = m.group(0)!;
    final attrRe = RegExp('${RegExp.escape(key)}="[^"]*"');
    if (tag.contains(attrRe)) {
      tag = tag.replaceAll(attrRe, '$key="$value"');
    } else {
      final insertPos = tag.endsWith('/>') ? tag.length - 2 : tag.length - 1;
      tag =
          '${tag.substring(0, insertPos)} $key="$value"${tag.substring(insertPos)}';
    }
    return tag;
  });
}

void _patchAndroid() {
  final androidDir = Directory(p('android'));
  if (!androidDir.existsSync()) {
    stdout.writeln('  android/ not present, skipping Android patch');
    return;
  }

  final mainSrc = Directory(p('android/app/src/main'));
  if (mainSrc.existsSync()) {
    for (final entity in mainSrc.listSync(recursive: true)) {
      if (entity is File &&
          entity.path.replaceAll('\\', '/').endsWith('/MainActivity.kt') &&
          !entity.path.replaceAll('\\', '/').contains('/io/hanlink/hanlink/')) {
        entity.deleteSync();
      }
    }
  }

  copyTemplate('tool/platform_templates/MainActivity.kt',
      'android/app/src/main/kotlin/io/hanlink/hanlink/MainActivity.kt');
  copyTemplate('tool/platform_templates/android/HanLinkCaptureService.kt',
      'android/app/src/main/kotlin/io/hanlink/hanlink/HanLinkCaptureService.kt');
  copyTemplate('tool/platform_templates/android/HanLinkInputService.kt',
      'android/app/src/main/kotlin/io/hanlink/hanlink/HanLinkInputService.kt');
  copyTemplate('tool/platform_templates/android/hanlink_accessibility.xml',
      'android/app/src/main/res/xml/hanlink_accessibility.xml');

  final manifestFile = File(p('android/app/src/main/AndroidManifest.xml'));
  var xml = readUtf8(manifestFile.path);
  for (final perm in <String>[
    'android.permission.INTERNET',
    'android.permission.ACCESS_NETWORK_STATE',
    'android.permission.FOREGROUND_SERVICE',
    'android.permission.FOREGROUND_SERVICE_MEDIA_PROJECTION',
    'android.permission.POST_NOTIFICATIONS',
  ]) {
    xml = _addAndroidPermission(xml, perm);
  }

  xml = _setAppAttr(xml, 'android:label', 'HanLink');
  xml = _setAppAttr(xml, 'android:usesCleartextTraffic', 'true');

  if (!xml.contains('HanLinkCaptureService')) {
    const servicesXml = '''
        <service
            android:name=".HanLinkCaptureService"
            android:exported="false"
            android:foregroundServiceType="mediaProjection" />
        <service
            android:name=".HanLinkInputService"
            android:exported="true"
            android:label="HanLink Input"
            android:permission="android.permission.BIND_ACCESSIBILITY_SERVICE">
            <intent-filter>
                <action android:name="android.accessibilityservice.AccessibilityService" />
            </intent-filter>
            <meta-data
                android:name="android.accessibilityservice"
                android:resource="@xml/hanlink_accessibility" />
        </service>
    ''';
    final closeApp = xml.lastIndexOf('</application>');
    if (closeApp < 0) {
      throw StateError('AndroidManifest.xml missing </application>');
    }
    xml = xml.substring(0, closeApp) + servicesXml + xml.substring(closeApp);
  }

  if (!xml.contains('<queries>')) {
    const queriesXml = '''
    <queries>
        <package android:name="com.tailscale.ipn" />
        <intent>
            <action android:name="android.intent.action.VIEW" />
            <data android:scheme="https" />
        </intent>
    </queries>

''';
    final closeManifest = xml.lastIndexOf('</manifest>');
    if (closeManifest < 0) {
      throw StateError('AndroidManifest.xml missing </manifest>');
    }
    xml = xml.substring(0, closeManifest) +
        queriesXml +
        xml.substring(closeManifest);
  }

  writeUtf8(manifestFile.path, xml);
  stdout.writeln('  patched AndroidManifest.xml');
}

// ---------------- Windows ----------------

void _patchWindows() {
  final winDir = Directory(p('windows'));
  if (!winDir.existsSync()) {
    stdout.writeln('  windows/ not present, skipping Windows patch');
    return;
  }

  final mainCpp = File(p('windows/runner/main.cpp'));
  writeUtf8(mainCpp.path,
      readUtf8(mainCpp.path).replaceAll('L"hanlink"', 'L"HanLink"'));

  final rootCMake = File(p('windows/CMakeLists.txt'));
  writeUtf8(
    rootCMake.path,
    readUtf8(rootCMake.path).replaceAllMapped(
      RegExp(r'set\(BINARY_NAME\s+"hanlink"\)'),
      (_) => 'set(BINARY_NAME "HanLink")',
    ),
  );

  copyTemplate('tool/platform_templates/windows/hanlink_stream_win.h',
      'windows/runner/hanlink_stream_win.h');

  final fwFile = File(p('windows/runner/flutter_window.cpp'));
  var fw = readUtf8(fwFile.path);
  if (!fw.contains('#include "hanlink_stream_win.h"')) {
    const anchorInc = '#include "flutter_window.h"';
    if (!fw.contains(anchorInc)) {
      throw StateError('flutter_window.cpp missing include anchor');
    }
    fw = fw.replaceFirst(
        anchorInc, '$anchorInc\n#include "hanlink_stream_win.h"');
  }
  if (!fw.contains('HanLinkStream_Register(')) {
    const anchorReg = 'RegisterPlugins(flutter_controller_->engine());';
    if (!fw.contains(anchorReg)) {
      throw StateError('flutter_window.cpp missing RegisterPlugins anchor');
    }
    fw = fw.replaceFirst(
      anchorReg,
      '$anchorReg\n  HanLinkStream_Register(flutter_controller_->engine()->messenger());',
    );
  }
  writeUtf8(fwFile.path, fw);
  stdout.writeln('  patched flutter_window.cpp');

  final runnerCmake = File(p('windows/runner/CMakeLists.txt'));
  var cmake = readUtf8(runnerCmake.path);
  if (!cmake.contains('windowscodecs')) {
    final anchor =
        r'target_link_libraries(${BINARY_NAME} PRIVATE "dwmapi.lib")';
    if (!cmake.contains(anchor)) {
      throw StateError('runner CMakeLists missing dwmapi anchor');
    }
    cmake = cmake.replaceFirst(
      anchor,
      '$anchor\n'
      r'target_link_libraries(${BINARY_NAME} PRIVATE windowscodecs)'
      '\n'
      r'target_compile_options(${BINARY_NAME} PRIVATE /utf-8)',
    );
  }
  writeUtf8(runnerCmake.path, cmake);
  stdout.writeln('  patched windows/runner/CMakeLists.txt');
}

// ---------------- macOS ----------------

String _setPlistBool(String text, String key, String val) {
  final pattern =
      RegExp('(<key>${RegExp.escape(key)}</key>\\s*)<(true|false)\\s*/>');
  if (pattern.hasMatch(text)) {
    return text.replaceAllMapped(pattern, (m) => '${m.group(1)}<$val/>');
  }
  final idx = text.lastIndexOf('</dict>');
  if (idx < 0) throw StateError('plist missing </dict>');
  return '${text.substring(0, idx)}\t<key>$key</key>\n\t<$val/>\n${text.substring(idx)}';
}

void _patchMacOS() {
  final macDir = Directory(p('macos'));
  if (!macDir.existsSync()) {
    stdout.writeln('  macos/ not present, skipping macOS patch');
    return;
  }

  copyTemplate('tool/platform_templates/macos/AppDelegate.swift',
      'macos/Runner/AppDelegate.swift');

  final xcFile = File(p('macos/Runner/Configs/AppInfo.xcconfig'));
  writeUtf8(
    xcFile.path,
    readUtf8(xcFile.path).replaceAllMapped(
        RegExp(r'^PRODUCT_NAME\s*=.*$', multiLine: true),
        (_) => 'PRODUCT_NAME = HanLink'),
  );

  for (final name in <String>[
    'DebugProfile.entitlements',
    'Release.entitlements'
  ]) {
    final ent = File(p('macos/Runner/$name'));
    var text = readUtf8(ent.path);
    text = _setPlistBool(text, 'com.apple.security.app-sandbox', 'false');
    text = _setPlistBool(text, 'com.apple.security.network.client', 'true');
    text = _setPlistBool(text, 'com.apple.security.network.server', 'true');
    writeUtf8(ent.path, text);
  }

  final plistFile = File(p('macos/Runner/Info.plist'));
  var plist = readUtf8(plistFile.path);
  if (!plist.contains('NSAppTransportSecurity')) {
    const ats = '''
	<key>NSAppTransportSecurity</key>
	<dict>
		<key>NSAllowsArbitraryLoads</key>
		<true/>
		<key>NSAllowsLocalNetworking</key>
		<true/>
	</dict>
''';
    final idx = plist.lastIndexOf('</dict>');
    if (idx < 0) throw StateError('Info.plist missing </dict>');
    plist = plist.substring(0, idx) + ats + plist.substring(idx);
  }
  if (!plist.contains('NSCaptureScreenUsageDescription')) {
    const cap = '''
	<key>NSCaptureScreenUsageDescription</key>
	<string>HanLink captures your screen to share it directly with your peer.</string>
''';
    final idx = plist.lastIndexOf('</dict>');
    if (idx < 0) throw StateError('Info.plist missing </dict>');
    plist = plist.substring(0, idx) + cap + plist.substring(idx);
  }
  writeUtf8(plistFile.path, plist);
  stdout.writeln('  patched macOS entitlements & Info.plist');
}
