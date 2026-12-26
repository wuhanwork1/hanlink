import 'package:flutter/material.dart';

import '../state/app_state.dart';
import '../models/device_item.dart';

Future<void> connectAndNotify(
  BuildContext context,
  AppState appState,
  DeviceItem item,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final result = await appState.connectDevice(item);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      content: Text(result.message),
      duration: const Duration(seconds: 4),
    ),
  );
}
