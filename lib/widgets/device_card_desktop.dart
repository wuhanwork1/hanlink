import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/device_item.dart';
import '../models/tail_device.dart';
import '../state/app_scope.dart';
import '../state/app_state.dart';
import 'device_actions.dart';
import 'device_dialogs.dart';
import 'ui_primitives.dart';
import 'wallpaper_painter.dart';

/// UU 远程 PC 端设备卡片：上方壁纸预览区 + 悬停「连接」按钮 + 下方白底名称/IP 信息栏。
class DeviceCardDesktop extends StatefulWidget {
  final DeviceItem item;

  const DeviceCardDesktop({super.key, required this.item});

  @override
  State<DeviceCardDesktop> createState() => _DeviceCardDesktopState();
}

class _DeviceCardDesktopState extends State<DeviceCardDesktop> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final p = AppPalette.of(context);
    final item = widget.item;
    final isOffline = item.online == false;
    final isConnecting = appState.connectingKeys.contains(item.key);
    final stageText = appState.connectingStage[item.key] ?? '正在连接…';
    final portResult = appState.portResults[item.key];

    Widget previewContent = Stack(
      fit: StackFit.expand,
      children: <Widget>[
        WallpaperPreview(
          presetIndex: item.meta.wallpaperIndex,
          imagePath: item.meta.wallpaperPath,
        ),
        // 底部柔和暗色渐变，衬托状态胶囊
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          height: 44,
          child: DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[Colors.transparent, Colors.black.withAlpha(55)],
              ),
            ),
          ),
        ),
        // 左上角在线状态
        Positioned(
          left: 10,
          top: 10,
          child: DeviceStatusBadge(online: item.online),
        ),
        // 右上角系统胶囊
        Positioned(
          right: 10,
          top: 10,
          child: OsBadge(os: item.os),
        ),
        // 左下角内网 IP 小字（半透明白字）
        Positioned(
          left: 12,
          bottom: 9,
          child: Text(
            item.connectAddress,
            style: TextStyle(
              fontSize: 11.5,
              color: Colors.white.withAlpha(235),
              fontWeight: FontWeight.w500,
              letterSpacing: 0.2,
              shadows: const <Shadow>[
                Shadow(color: Colors.black26, blurRadius: 4)
              ],
            ),
          ),
        ),
        // 右下角实测延迟胶囊（巡检后出现）
        if (portResult != null && portResult.reachable)
          Positioned(
            right: 10,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: Colors.black.withAlpha(110),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                '${portResult.elapsedMs} ms',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF6EE7B7),
                ),
              ),
            ),
          ),
        // 居中连接按钮（悬停时高亮浮现）
        Positioned.fill(
          child: Center(
            child: _ConnectOverlayButton(
              hovering: _hover,
              disabled: isOffline,
              connecting: isConnecting,
              stageText: stageText,
              onTap: () => connectAndNotify(context, appState, item),
            ),
          ),
        ),
      ],
    );

    if (isOffline) {
      previewContent = ColorFiltered(
        colorFilter: const ColorFilter.matrix(<double>[
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0.2126,
          0.7152,
          0.0722,
          0,
          0,
          0,
          0,
          0,
          1,
          0,
        ]),
        child: Opacity(opacity: 0.86, child: previewContent),
      );
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: _hover ? p.primary.withAlpha(160) : p.border,
            width: _hover ? 1.4 : 1,
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: _hover
                  ? p.primary.withAlpha(p.isDark ? 36 : 28)
                  : Colors.black.withAlpha(p.isDark ? 24 : 10),
              blurRadius: _hover ? 22 : 12,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(13),
            onTap: () => showDeviceDetailDialog(context, item),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(12),
                    topRight: Radius.circular(12),
                  ),
                  child: SizedBox(height: 126, child: previewContent),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 11, 8, 10),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: <Widget>[
                              Text(
                                item.displayName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w600,
                                  color: isOffline ? p.textSub : p.textMain,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Row(
                                children: <Widget>[
                                  Icon(
                                    Icons.link_rounded,
                                    size: 13,
                                    color: p.textMuted,
                                  ),
                                  const SizedBox(width: 3),
                                  Expanded(
                                    child: Text(
                                      item.connectAddress,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                          fontSize: 12, color: p.textSub),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: item.meta.favorite ? '取消收藏' : '设为收藏',
                          visualDensity: VisualDensity.compact,
                          padding: EdgeInsets.zero,
                          constraints:
                              const BoxConstraints(minWidth: 32, minHeight: 32),
                          onPressed: () =>
                              appState.store.toggleFavorite(item.key),
                          icon: Icon(
                            item.meta.favorite
                                ? Icons.star_rounded
                                : Icons.star_border_rounded,
                            size: 20,
                            color: item.meta.favorite
                                ? const Color(0xFFF5A623)
                                : p.textMuted,
                          ),
                        ),
                        PopupMenuButton<String>(
                          tooltip: '更多',
                          icon: Icon(Icons.more_vert,
                              size: 19, color: p.textMuted),
                          onSelected: (v) =>
                              _handleMenu(context, v, appState, item),
                          itemBuilder: (_) => <PopupMenuEntry<String>>[
                            const PopupMenuItem<String>(
                                value: 'detail', child: Text('设备详情与备注')),
                            const PopupMenuItem<String>(
                                value: 'test', child: Text('测试直连端口')),
                            const PopupMenuItem<String>(
                                value: 'ping', child: Text('内网打洞测试')),
                            const PopupMenuItem<String>(
                                value: 'copy', child: Text('复制内网 IP')),
                            if (item.meta.password.isNotEmpty)
                              const PopupMenuItem<String>(
                                  value: 'copy_pwd', child: Text('复制固定密码')),
                            if (!item.meta.isCustom)
                              const PopupMenuItem<String>(
                                  value: 'hide', child: Text('隐藏此设备')),
                            if (item.meta.isCustom)
                              PopupMenuItem<String>(
                                value: 'delete',
                                child: Text('删除该设备',
                                    style: TextStyle(color: AppColors.red)),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _handleMenu(
    BuildContext context,
    String value,
    AppState appState,
    DeviceItem item,
  ) async {
    final messenger = ScaffoldMessenger.of(context);
    switch (value) {
      case 'detail':
        if (context.mounted) showDeviceDetailDialog(context, item);
        break;
      case 'test':
        final res = await appState.testDevicePort(item);
        messenger.showSnackBar(SnackBar(content: Text(res.message)));
        break;
      case 'ping':
        messenger.showSnackBar(
            SnackBar(content: Text('正在对 ${item.connectAddress} 打洞测试…')));
        final TailscalePingResult r =
            await appState.pingDeviceTailscale(item.connectAddress);
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(SnackBar(
            content: Text(r.summary), duration: const Duration(seconds: 5)));
        break;
      case 'copy':
        await appState.tailscaleService.copyText(item.connectAddress);
        messenger.showSnackBar(
            SnackBar(content: Text('已复制：${item.connectAddress}')));
        break;
      case 'copy_pwd':
        await appState.tailscaleService.copyText(item.meta.password);
        messenger.showSnackBar(const SnackBar(content: Text('固定密码已复制到剪贴板')));
        break;
      case 'hide':
        await appState.store
            .saveMeta(item.key, item.meta.copyWith(hidden: true));
        messenger.showSnackBar(
            const SnackBar(content: Text('已隐藏，可在「设置 → 隐藏的设备」中恢复')));
        break;
      case 'delete':
        await appState.store.removeMeta(item.key);
        messenger.showSnackBar(const SnackBar(content: Text('已删除手动设备')));
        break;
    }
  }
}

class _ConnectOverlayButton extends StatelessWidget {
  final bool hovering;
  final bool disabled;
  final bool connecting;
  final String stageText;
  final VoidCallback onTap;

  const _ConnectOverlayButton({
    required this.hovering,
    required this.disabled,
    required this.connecting,
    required this.stageText,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    if (connecting) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(242),
          borderRadius: BorderRadius.circular(20),
          boxShadow: const <BoxShadow>[
            BoxShadow(color: Colors.black26, blurRadius: 10)
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            const SizedBox(
              width: 13,
              height: 13,
              child: CircularProgressIndicator(
                  strokeWidth: 2, color: AppColors.primary),
            ),
            const SizedBox(width: 7),
            Text(stageText,
                style: const TextStyle(fontSize: 12, color: Color(0xFF2B364C))),
          ],
        ),
      );
    }

    if (disabled) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(220),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Text('设备离线',
            style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: Color(0xFF7B8496))),
      );
    }

    final solid = hovering;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 150),
      decoration: BoxDecoration(
        color: solid ? AppColors.primary : Colors.white.withAlpha(236),
        borderRadius: BorderRadius.circular(22),
        boxShadow: const <BoxShadow>[
          BoxShadow(color: Colors.black26, blurRadius: 12, offset: Offset(0, 3))
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  Icons.power_settings_new_rounded,
                  size: 15,
                  color: solid ? Colors.white : AppColors.primary,
                ),
                const SizedBox(width: 5),
                Text(
                  '连接',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: solid ? Colors.white : AppColors.primary,
                    letterSpacing: 1,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
