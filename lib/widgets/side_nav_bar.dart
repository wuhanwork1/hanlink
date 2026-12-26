import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../state/app_scope.dart';

class SideNavBar extends StatelessWidget {
  const SideNavBar({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final p = AppPalette.of(context);
    final section = appState.currentSection;
    final status = appState.status;

    return Container(
      width: 210,
      decoration: BoxDecoration(
        color: p.surface,
        border: Border(right: BorderSide(color: p.border)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 18, 12, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                _NavItem(
                  icon: Icons.devices_outlined,
                  selectedIcon: Icons.devices,
                  label: '我的设备',
                  selected: section == 'devices',
                  badgeCount: appState.onlineCount,
                  onTap: () => appState.selectSection('devices'),
                ),
                _NavItem(
                  icon: Icons.screen_share_outlined,
                  selectedIcon: Icons.screen_share,
                  label: '远程协助',
                  selected: section == 'assist',
                  onTap: () => appState.selectSection('assist'),
                ),
                _NavItem(
                  icon: Icons.star_border_rounded,
                  selectedIcon: Icons.star_rounded,
                  label: '收藏设备',
                  selected: section == 'favorites',
                  onTap: () => appState.selectSection('favorites'),
                ),
                _NavItem(
                  icon: Icons.history_rounded,
                  selectedIcon: Icons.history_rounded,
                  label: '连接记录',
                  selected: section == 'history',
                  onTap: () => appState.selectSection('history'),
                ),
                _NavItem(
                  icon: Icons.handyman_outlined,
                  selectedIcon: Icons.handyman_rounded,
                  label: '工具箱',
                  selected: section == 'tools',
                  onTap: () => appState.selectSection('tools'),
                ),
              ],
            ),
          ),
          const Spacer(),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
            child: _NavItem(
              icon: Icons.settings_outlined,
              selectedIcon: Icons.settings_rounded,
              label: '设置',
              selected: section == 'settings',
              onTap: () => appState.selectSection('settings'),
            ),
          ),
          Divider(height: 1, color: p.border),
          // 左下角 Tailscale 内网账号状态卡（对应 UU 远程底部账号卡）
          Padding(
            padding: const EdgeInsets.all(14),
            child: InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => appState.selectSection('settings'),
              child: Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: p.surfaceSoft,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: <Widget>[
                    CircleAvatar(
                      radius: 17,
                      backgroundColor: p.primary.withAlpha(28),
                      child: Icon(Icons.person_outline,
                          size: 19, color: p.primary),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            status.isRunning ? status.displayAccount : '未登录内网',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: p.textMain,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: <Widget>[
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  color: status.isRunning
                                      ? AppColors.green
                                      : p.textMuted,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 5),
                              Expanded(
                                child: Text(
                                  status.isRunning
                                      ? (status.self?.ipv4 ?? '已连接')
                                      : '点击去配置内网',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style:
                                      TextStyle(fontSize: 11, color: p.textSub),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavItem extends StatefulWidget {
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  final bool selected;
  final int? badgeCount;
  final VoidCallback onTap;

  const _NavItem({
    required this.icon,
    required this.selectedIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.badgeCount,
  });

  @override
  State<_NavItem> createState() => _NavItemState();
}

class _NavItemState extends State<_NavItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final bg = widget.selected
        ? p.primarySoft
        : (_hover ? p.surfaceSoft : Colors.transparent);
    final fg = widget.selected ? p.primary : p.textSub;

    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: MouseRegion(
        onEnter: (_) => setState(() => _hover = true),
        onExit: (_) => setState(() => _hover = false),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: widget.onTap,
            borderRadius: BorderRadius.circular(9),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 130),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
              decoration: BoxDecoration(
                color: bg,
                borderRadius: BorderRadius.circular(9),
              ),
              child: Row(
                children: <Widget>[
                  Icon(widget.selected ? widget.selectedIcon : widget.icon,
                      size: 19, color: fg),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Text(
                      widget.label,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight:
                            widget.selected ? FontWeight.w600 : FontWeight.w500,
                        color: widget.selected
                            ? p.primary
                            : p.textMain.withAlpha(225),
                      ),
                    ),
                  ),
                  if (widget.badgeCount != null && widget.badgeCount! > 0)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: widget.selected
                            ? p.primary.withAlpha(28)
                            : p.surfaceSoft,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${widget.badgeCount}',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: widget.selected ? p.primary : p.textMuted,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
