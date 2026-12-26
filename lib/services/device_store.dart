import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/app_config.dart';
import '../models/connection_log.dart';
import '../models/device_meta.dart';
import '../models/tail_device.dart';
import '../stream/protocol.dart';

String keyForTailDevice(TailDevice device) {
  if (device.ipv4.isNotEmpty) return 'ts_${device.ipv4}';
  if (device.tailscaleId.isNotEmpty) return 'ts_${device.tailscaleId}';
  return 'ts_name_${device.hostname}';
}

/// 本地持久化：设备元数据、设置、连接记录、本机密码备忘。
class DeviceStore extends ChangeNotifier {
  static const String _kMetasKey = 'hanlink_metas_v1';
  static const String _kLogsKey = 'hanlink_logs_v1';

  SharedPreferences? _prefs;
  Map<String, DeviceMeta> _metas = <String, DeviceMeta>{};
  List<ConnectionLogEntry> _logs = <ConnectionLogEntry>[];

  String _themeMode = 'light';
  int _autoRefreshSeconds = 10;
  String _rustdeskPath = '';
  bool _autoCopyPasswordOnAndroid = true;
  String _selfPasswordHint = '';
  int _streamPort = HlStreamProtocol.defaultPort;
  String _hostPin = '';
  bool _loaded = false;

  bool get isLoaded => _loaded;
  String get themeMode => _themeMode;
  int get autoRefreshSeconds => _autoRefreshSeconds;
  String get rustdeskPath => _rustdeskPath;
  bool get autoCopyPasswordOnAndroid => _autoCopyPasswordOnAndroid;
  String get selfPasswordHint => _selfPasswordHint;
  int get streamPort => _streamPort;
  String get hostPin => _hostPin;
  Map<String, DeviceMeta> get metas =>
      Map<String, DeviceMeta>.unmodifiable(_metas);
  List<ConnectionLogEntry> get logs =>
      List<ConnectionLogEntry>.unmodifiable(_logs);

  Future<void> load() async {
    _prefs = await SharedPreferences.getInstance();
    final prefs = _prefs!;

    _themeMode = prefs.getString('themeMode') ?? 'light';
    _autoRefreshSeconds = prefs.getInt('autoRefreshSeconds') ?? 10;
    _rustdeskPath = prefs.getString('rustdeskPath') ?? '';
    _autoCopyPasswordOnAndroid =
        prefs.getBool('autoCopyPasswordOnAndroid') ?? true;
    _selfPasswordHint = prefs.getString('selfPasswordHint') ?? '';
    _streamPort = prefs.getInt('streamPort') ?? HlStreamProtocol.defaultPort;
    _hostPin = prefs.getString('hostPin') ?? '';
    if (_hostPin.isEmpty) {
      _hostPin = generatePinCode();
      await prefs.setString('hostPin', _hostPin);
    }

    final metasRaw = prefs.getString(_kMetasKey);
    if (metasRaw != null && metasRaw.isNotEmpty) {
      try {
        final decoded = json.decode(metasRaw);
        if (decoded is Map) {
          final map = <String, DeviceMeta>{};
          decoded.forEach((k, v) {
            if (k is String && v is Map) {
              map[k] = DeviceMeta.fromJson(Map<String, dynamic>.from(v));
            }
          });
          _metas = map;
        }
      } catch (_) {}
    }

    final logsRaw = prefs.getString(_kLogsKey);
    if (logsRaw != null && logsRaw.isNotEmpty) {
      try {
        final decoded = json.decode(logsRaw);
        if (decoded is List) {
          _logs = decoded
              .whereType<Map>()
              .map(
                (m) =>
                    ConnectionLogEntry.fromJson(Map<String, dynamic>.from(m)),
              )
              .toList();
        }
      } catch (_) {}
    }

    if (PlatformEnv.useMockBackend) {
      final qTheme = PlatformEnv.queryParam('theme');
      if (qTheme == 'dark' || qTheme == 'light') _themeMode = qTheme!;
    }

    _loaded = true;
    notifyListeners();
  }

  DeviceMeta metaOf(String key) => _metas[key] ?? const DeviceMeta();

  Future<void> saveMeta(String key, DeviceMeta meta) async {
    _metas = <String, DeviceMeta>{..._metas, key: meta};
    await _persistMetas();
    notifyListeners();
  }

  Future<void> removeMeta(String key) async {
    if (!_metas.containsKey(key)) return;
    final next = <String, DeviceMeta>{..._metas}..remove(key);
    _metas = next;
    await _persistMetas();
    notifyListeners();
  }

  Future<void> toggleFavorite(String key) async {
    final cur = metaOf(key);
    await saveMeta(key, cur.copyWith(favorite: !cur.favorite));
  }

  Future<void> updateSettings({
    String? themeMode,
    int? autoRefreshSeconds,
    String? rustdeskPath,
    bool? autoCopyPasswordOnAndroid,
    String? selfPasswordHint,
    int? streamPort,
    String? hostPin,
  }) async {
    if (themeMode != null) _themeMode = themeMode;
    if (autoRefreshSeconds != null) _autoRefreshSeconds = autoRefreshSeconds;
    if (rustdeskPath != null) _rustdeskPath = rustdeskPath;
    if (autoCopyPasswordOnAndroid != null) {
      _autoCopyPasswordOnAndroid = autoCopyPasswordOnAndroid;
    }
    if (selfPasswordHint != null) _selfPasswordHint = selfPasswordHint;
    if (streamPort != null) _streamPort = streamPort;
    if (hostPin != null && hostPin.trim().isNotEmpty) {
      _hostPin = hostPin.trim();
    }
    await _persistSettings();
    notifyListeners();
  }

  static String generatePinCode() {
    final r = math.Random.secure();
    return (100000 + r.nextInt(900000)).toString();
  }

  Future<void> addConnectionLog({
    required String address,
    required String name,
    required bool success,
    String message = '',
  }) async {
    final entry = ConnectionLogEntry(
      time: DateTime.now(),
      address: address,
      name: name,
      success: success,
      message: message,
    );
    _logs = <ConnectionLogEntry>[entry, ..._logs].take(60).toList();
    await _persistLogs();
    notifyListeners();
  }

  Future<void> clearLogs() async {
    _logs = <ConnectionLogEntry>[];
    await _persistLogs();
    notifyListeners();
  }

  /// 预览与测试模式首次初始化演示数据（仅在本机无已有数据时填入）。
  Future<void> seedDemoData({
    required Map<String, DeviceMeta> demoMetas,
    required List<ConnectionLogEntry> demoLogs,
  }) async {
    if (!PlatformEnv.useMockBackend) return;
    if (_metas.isNotEmpty || _logs.isNotEmpty) return;
    _metas = Map<String, DeviceMeta>.from(demoMetas);
    _logs = List<ConnectionLogEntry>.from(demoLogs);
    await _persistMetas();
    await _persistLogs();
    notifyListeners();
  }

  String exportJson() {
    const encoder = JsonEncoder.withIndent('  ');
    return encoder.convert(<String, dynamic>{
      'app': 'hanlink',
      'version': 1,
      'exportedAt': DateTime.now().toIso8601String(),
      'metas': <String, dynamic>{
        for (final e in _metas.entries) e.key: e.value.toJson(),
      },
      'settings': <String, dynamic>{
        'themeMode': _themeMode,
        'autoRefreshSeconds': _autoRefreshSeconds,
        'rustdeskPath': _rustdeskPath,
        'autoCopyPasswordOnAndroid': _autoCopyPasswordOnAndroid,
        'streamPort': _streamPort,
        'hostPin': _hostPin,
      },
    });
  }

  Future<int> importJson(String rawJson) async {
    dynamic decoded;
    try {
      decoded = json.decode(rawJson.trim());
    } catch (_) {
      throw const FormatException('不是有效的 JSON 文本');
    }
    if (decoded is! Map) throw const FormatException('配置应为 JSON 对象');

    final rawMetas = decoded['metas'];
    final merged = <String, DeviceMeta>{..._metas};
    var count = 0;
    if (rawMetas is Map) {
      rawMetas.forEach((k, v) {
        if (k is String && v is Map) {
          merged[k] = DeviceMeta.fromJson(Map<String, dynamic>.from(v));
          count++;
        }
      });
    }
    _metas = merged;
    await _persistMetas();

    final rawSettings = decoded['settings'];
    if (rawSettings is Map) {
      await updateSettings(
        themeMode: rawSettings['themeMode'] as String?,
        autoRefreshSeconds: rawSettings['autoRefreshSeconds'] as int?,
        rustdeskPath: rawSettings['rustdeskPath'] as String?,
        autoCopyPasswordOnAndroid:
            rawSettings['autoCopyPasswordOnAndroid'] as bool?,
        streamPort: (rawSettings['streamPort'] as num?)?.toInt(),
        hostPin: rawSettings['hostPin'] as String?,
      );
    }
    notifyListeners();
    return count;
  }

  Future<void> _persistMetas() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    _prefs = prefs;
    final map = <String, dynamic>{
      for (final e in _metas.entries) e.key: e.value.toJson(),
    };
    await prefs.setString(_kMetasKey, json.encode(map));
  }

  Future<void> _persistSettings() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    _prefs = prefs;
    await prefs.setString('themeMode', _themeMode);
    await prefs.setInt('autoRefreshSeconds', _autoRefreshSeconds);
    await prefs.setString('rustdeskPath', _rustdeskPath);
    await prefs.setBool(
      'autoCopyPasswordOnAndroid',
      _autoCopyPasswordOnAndroid,
    );
    await prefs.setString('selfPasswordHint', _selfPasswordHint);
    await prefs.setInt('streamPort', _streamPort);
    await prefs.setString('hostPin', _hostPin);
  }

  Future<void> _persistLogs() async {
    final prefs = _prefs ?? await SharedPreferences.getInstance();
    _prefs = prefs;
    await prefs.setString(
      _kLogsKey,
      json.encode(_logs.map((e) => e.toJson()).toList()),
    );
  }
}
