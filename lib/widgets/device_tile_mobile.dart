import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/device_item.dart';
import '../state/app_scope.dart';
import 'device_actions.dart';
import 'device_dialogs.dart';
import 'wallpaper_painter.dart';

/// 手机端设备列表项（仿 UU 远程 App 卡片：左侧壁纸小图 + 中间名称与状态 + 右侧蓝色「进入桌面」按钮）。
class DeviceTileMobile extends StatelessWidget {
  final DeviceItem item;

  const DeviceTileMobile({super.key, required this.item});

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final p = AppPalette.of(context);
    final isOffline = item.online == false;
    final isConnecting = appState.connectingKeys.contains(item.key);
    final portResult = appState.portResults[item.key];

    return Container(
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
        boxShadow: <BoxShadow>[
          BoxShadow(
              color: Colors.black.withAlpha(p.isDark ? 20 : 8),
              blurRadius: 12,
              offset: const Offset(0, 3)),
        ],
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => showDeviceDetailDialog(context, item),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: <Widget>[
              Stack(
                children: <Widget>[
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: SizedBox(
                      width: 78,
                      height: 62,
                      child: WallpaperPreview(
                        presetIndex: item.meta.wallpaperIndex,
                        imagePath: item.meta.wallpaperPath,
                      ),
                    ),
                  ),
                  Positioned(
                    left: 5,
                    top: 5,
                    child: Container(
                      width: 8,
                      height: 8,
                      decoration: BoxDecoration(
                        color: item.online == true
                            ? AppColors.green
                            : (isOffline ? const Color(0xFF94A3B8) : p.primary),
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.white, width: 1.5),
                      ),
                    ),
                  ),
                  Positioned(
                    right: 4,
                    bottom: 4,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                          color: Colors.black.withAlpha(90),
                          borderRadius: BorderRadius.circular(4)),
                      child: Icon(
                        _osIcon(item.os),
                        size: 11,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      item.displayName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isOffline ? p.textSub : p.textMain),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      item.connectAddress,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12, color: p.textSub),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isOffline
                          ? '离线'
                          : (portResult != null && portResult.reachable
                              ? '直连就绪 · ${portResult.elapsedMs} ms'
                              : (item.meta.password.isNotEmpty
                                  ? '已存密码 · 端口 ${item.meta.port}'
                                  : '端口 ${item.meta.port}')),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11,
                        color: portResult != null && portResult.reachable
                            ? AppColors.green
                            : p.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton(
                onPressed: (isOffline || isConnecting)
                    ? null
                    : () => connectAndNotify(context, appState, item),
                style: FilledButton.styleFrom(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  minimumSize: const Size(0, 36),
                  textStyle: const TextStyle(
                      fontSize: 13, fontWeight: FontWeight.w600),
                ),
                child: isConnecting
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: Colors.white),
                      )
                    : Text(isOffline ? '离线' : '进入桌面'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _osIcon(String os) {
    switch (os.toLowerCase()) {
      case 'windows':
        return Icons.desktop_windows;
      case 'macos':
        return Icons.laptop_mac;
      case 'android':
        return Icons.android;
      case 'ios':
        return Icons.phone_iphone;
      default:
        return Icons.devices;
    }
  }
}
