import 'dart:async';

import 'package:flutter/material.dart';

import '../models/device_item.dart';
import '../pages/remote_session_page.dart';
import '../state/app_state.dart';
import '../stream/target_parser.dart';

/// 设备卡片「连接 / 进入桌面」入口：默认打开 HanLink 自研内嵌远控会话页。
Future<void> connectAndNotify(
  BuildContext context,
  AppState appState,
  DeviceItem item,
) async {
  final key = item.meta.isCustom ? null : item.key;
  await openHanLinkSession(
    context,
    appState,
    host: item.connectAddress,
    port: appState.store.streamPort,
    pin: item.meta.password,
    title: item.displayName,
    metaKey: key,
  );
}

Future<void> openHanLinkSessionForAddress(
  BuildContext context,
  AppState appState,
  String rawInput, {
  String pin = '',
}) async {
  StreamTarget target;
  try {
    target = parseStreamTarget(
      rawInput,
      defaultPort: appState.store.streamPort,
    );
  } on FormatException catch (e) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(e.message)),
    );
    return;
  }

  DeviceItem? matched;
  for (final item in appState.allDevices) {
    if (item.connectAddress == target.host ||
        item.displayName.toLowerCase() == target.host.toLowerCase()) {
      matched = item;
      break;
    }
  }

  await openHanLinkSession(
    context,
    appState,
    host: target.host,
    port: target.port,
    pin: pin.isNotEmpty ? pin : (matched?.meta.password ?? ''),
    title: matched?.displayName ?? target.host,
    metaKey: matched != null && !matched.meta.isCustom ? matched.key : null,
  );
}

Future<void> openHanLinkSession(
  BuildContext context,
  AppState appState, {
  required String host,
  required int port,
  required String pin,
  required String title,
  String? metaKey,
}) async {
  if (host.trim().isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('连接地址为空，无法发起连接')),
    );
    return;
  }
  if (!context.mounted) return;

  final route = MaterialPageRoute<void>(
    builder: (_) => RemoteSessionPage(
      host: host,
      port: port,
      pin: pin,
      title: title,
      onAttemptResult: ({required success, required message, required pin}) {
        unawaited(
          appState.store.addConnectionLog(
            address: '$host:$port',
            name: title,
            success: success,
            message: message,
          ),
        );
        if (success && metaKey != null && pin.trim().isNotEmpty) {
          final cur = appState.store.metaOf(metaKey);
          if (cur.password != pin.trim()) {
            unawaited(
              appState.store.saveMeta(
                metaKey,
                cur.copyWith(password: pin.trim()),
              ),
            );
          }
        }
      },
    ),
  );

  // 推入全屏会话页，不阻塞等待会话结束，让界面立即进入内嵌桌面。
  unawaited(Navigator.of(context, rootNavigator: true).push(route));
}
