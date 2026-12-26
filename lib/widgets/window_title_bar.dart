import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/hanlink_window.dart';
import '../core/theme.dart';
import '../state/app_scope.dart';
import 'brand_logo.dart';
import 'guide_dialog.dart';

class WindowTitleBar extends StatefulWidget {
  final TextEditingController searchController;

  const WindowTitleBar({super.key, required this.searchController});

  @override
  State<WindowTitleBar> createState() => _WindowTitleBarState();
}

class _WindowTitleBarState extends State<WindowTitleBar> {
  String _titleFor(String section) {
    switch (section) {
      case 'devices':
        return '我的设备';
      case 'assist':
        return '远程协助';
      case 'favorites':
        return '收藏设备';
      case 'history':
        return '连接记录';
      case 'tools':
        return '工具箱';
      case 'settings':
        return '设置';
      default:
        return 'HanLink';
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final p = AppPalette.of(context);
    final status = appState.status;
    final isMac = PlatformEnv.isMacOS && !PlatformEnv.isWeb;

    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(bottom: BorderSide(color: p.border)),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 920;
          return GestureDetector(
            behavior: HitTestBehavior.translucent,
            onPanStart: (_) => HanLinkWindow.startDragging(),
            onDoubleTap: () => HanLinkWindow.toggleMaximize(),
            child: Padding(
              padding: EdgeInsets.only(left: isMac ? 78 : 20, right: 8),
              child: Row(
                children: <Widget>[
                  HanLinkLogo(size: 28),
                  const SizedBox(width: 10),
                  Text(
                    'HanLink',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: p.textMain,
                      letterSpacing: 0.2,
                    ),
                  ),
                  if (wide) ...<Widget>[
                    const SizedBox(width: 14),
                    Container(width: 1, height: 16, color: p.border),
                    const SizedBox(width: 14),
                    Text(
                      _titleFor(appState.currentSection),
                      style: TextStyle(
                          fontSize: 13,
                          color: p.textSub,
                          fontWeight: FontWeight.w500),
                    ),
                    const Spacer(),
                    SizedBox(
                      width: 300,
                      height: 34,
                      child: TextField(
                        controller: widget.searchController,
                        onChanged: (v) {
                          if (appState.currentSection != 'devices' &&
                              appState.currentSection != 'favorites') {
                            appState.selectSection('devices');
                          }
                          appState.setSearchQuery(v);
                        },
                        style: TextStyle(fontSize: 12.5, color: p.textMain),
                        decoration: InputDecoration(
                          hintText: '搜索设备名称或内网 IP',
                          prefixIcon:
                              Icon(Icons.search, size: 17, color: p.textMuted),
                          prefixIconConstraints:
                              const BoxConstraints(minWidth: 34, minHeight: 34),
                          contentPadding: EdgeInsets.zero,
                          isDense: true,
                        ),
                      ),
                    ),
                  ] else
                    const Spacer(),

                  // Tailscale 内网状态胶囊
                  Tooltip(
                    message: status.isRunning
                        ? '本机内网地址：${status.self?.ipv4 ?? ''}（点击打开 Tailscale）'
                        : '点击尝试打开 Tailscale 并连接内网',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(16),
                      onTap: () async {
                        final ok = await appState.openTailscale();
                        if (!ok) {
                          await appState.tailscaleService.openExternalUrl(
                              'https://tailscale.com/download');
                        }
                        await appState.refresh();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 11, vertical: 6),
                        decoration: BoxDecoration(
                          color: status.isRunning
                              ? p.greenSoft
                              : const Color(0xFFFFF4E5),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              width: 7,
                              height: 7,
                              decoration: BoxDecoration(
                                color: status.isRunning
                                    ? AppColors.green
                                    : AppColors.amber,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              status.isRunning ? '内网已连接' : '内网未连接',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: status.isRunning
                                    ? const Color(0xFF12966B)
                                    : const Color(0xFFB45309),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton(
                    tooltip: '刷新设备列表',
                    onPressed:
                        appState.isRefreshing ? null : () => appState.refresh(),
                    icon: appState.isRefreshing
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Icon(Icons.refresh, size: 20, color: p.textSub),
                  ),
                  IconButton(
                    tooltip: '配置指南',
                    onPressed: () => showGuideDialog(context),
                    icon: Icon(Icons.help_outline, size: 20, color: p.textSub),
                  ),
                  if (constraints.maxWidth >= 760) ...<Widget>[
                    Container(
                      width: 1,
                      height: 20,
                      color: p.border,
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                    ),
                    _WindowButton(
                      icon: Icons.minimize,
                      tooltip: '最小化',
                      onTap: HanLinkWindow.minimize,
                    ),
                    _WindowButton(
                      icon: Icons.crop_square,
                      tooltip: '最大化 / 还原',
                      onTap: HanLinkWindow.toggleMaximize,
                    ),
                    _WindowButton(
                      icon: Icons.close,
                      tooltip: '关闭',
                      isClose: true,
                      onTap: () {
                        if (PlatformEnv.isWeb) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('当前为界面预览模式，直接关闭浏览器标签页即可'),
                              duration: Duration(seconds: 2),
                            ),
                          );
                        } else {
                          HanLinkWindow.close();
                        }
                      },
                    ),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _WindowButton extends StatefulWidget {
  final IconData icon;
  final String tooltip;
  final bool isClose;
  final VoidCallback onTap;

  const _WindowButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
    this.isClose = false,
  });

  @override
  State<_WindowButton> createState() => _WindowButtonState();
}

class _WindowButtonState extends State<_WindowButton> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    Color bg = Colors.transparent;
    Color fg = p.textSub;
    if (_hover) {
      if (widget.isClose) {
        bg = const Color(0xFFE81123);
        fg = Colors.white;
      } else {
        bg = p.surfaceSoft;
        fg = p.textMain;
      }
    }
    return Tooltip(
      message: widget.tooltip,
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: GestureDetector(
          onTap: widget.onTap,
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
                color: bg, borderRadius: BorderRadius.circular(8)),
            child: Icon(widget.icon, size: 17, color: fg),
          ),
        ),
      ),
    );
  }
}
