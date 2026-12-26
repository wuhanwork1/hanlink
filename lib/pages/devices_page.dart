import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/connection_log.dart';
import '../models/device_item.dart';
import '../state/app_scope.dart';
import '../state/app_state.dart';
import '../widgets/brand_logo.dart';
import '../widgets/device_actions.dart';
import '../widgets/device_card_desktop.dart';
import '../widgets/device_dialogs.dart';
import '../widgets/device_tile_mobile.dart';
import '../widgets/guide_dialog.dart';
import '../widgets/ui_primitives.dart';

class DevicesPage extends StatefulWidget {
  final bool favoritesOnly;

  const DevicesPage({super.key, this.favoritesOnly = false});

  @override
  State<DevicesPage> createState() => _DevicesPageState();
}

class _DevicesPageState extends State<DevicesPage> {
  TextEditingController? _mobileSearchCtrl;

  @override
  void dispose() {
    _mobileSearchCtrl?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final p = AppPalette.of(context);

    if (!appState.initialized) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: const <Widget>[
            CircularProgressIndicator(strokeWidth: 2.4),
            SizedBox(height: 14),
            Text('正在读取内网设备…'),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final mobile = constraints.maxWidth < 860;
        final items =
            appState.filteredDevices(favoritesOnly: widget.favoritesOnly);
        final all = appState.allDevices;
        final hasFilter =
            appState.searchQuery.trim().isNotEmpty || appState.osFilter != '全部';

        return RefreshIndicator(
          color: AppColors.primary,
          onRefresh: () => appState.refresh(),
          child: ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
                mobile ? 14 : 24, mobile ? 12 : 20, mobile ? 14 : 24, 32),
            children: <Widget>[
              if (mobile) ...<Widget>[
                Row(
                  children: <Widget>[
                    HanLinkLogo(size: 30),
                    const SizedBox(width: 10),
                    Text('HanLink',
                        style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w800,
                            color: p.textMain)),
                    const Spacer(),
                    IconButton(
                      tooltip: '收藏设备',
                      onPressed: () => appState.selectSection('favorites'),
                      icon: Icon(Icons.star_outline_rounded, color: p.textSub),
                    ),
                    IconButton(
                      tooltip: '添加设备',
                      onPressed: () => showAddDeviceDialog(context),
                      icon: Icon(Icons.add_circle_outline, color: p.primary),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                _buildMobileSearch(appState, p),
                const SizedBox(height: 12),
              ],

              // 顶部标题与操作按钮
              _buildHeader(context, appState, p, mobile, all),

              if (!appState.status.isRunning) ...<Widget>[
                const SizedBox(height: 14),
                _TailscaleBanner(
                  onOpenTailscale: () => appState.openTailscale(),
                  onGuide: () => showGuideDialog(context),
                ),
              ],

              const SizedBox(height: 16),
              _buildFilterRow(appState, p, mobile),
              const SizedBox(height: 16),

              if (items.isEmpty)
                EmptyStatePanel(
                  icon: widget.favoritesOnly
                      ? Icons.star_border_rounded
                      : Icons.devices_outlined,
                  title: widget.favoritesOnly
                      ? '还没有收藏的设备'
                      : (hasFilter ? '没有匹配的设备' : '还没有发现内网设备'),
                  description: widget.favoritesOnly
                      ? '在设备卡片上点亮 ☆ 星标，常用设备就会出现在这里。'
                      : (hasFilter
                          ? '试试更换关键词或清除类型筛选。'
                          : '请确认主控与被控设备都登录了同一个 Tailscale 账号并开启连接；也可手动添加内网 IP 直连。'),
                  actions: <Widget>[
                    if (hasFilter)
                      FilledButton(
                        onPressed: () => appState.setOsFilter('全部'),
                        child: const Text('清除类型筛选'),
                      )
                    else ...<Widget>[
                      FilledButton.icon(
                        onPressed: () => appState.openTailscale(),
                        icon: const Icon(Icons.vpn_lock_outlined, size: 18),
                        label: const Text('打开 Tailscale'),
                      ),
                      OutlinedButton.icon(
                        onPressed: () => showAddDeviceDialog(context),
                        icon: const Icon(Icons.add, size: 18),
                        label: const Text('手动添加 IP'),
                      ),
                    ],
                  ],
                )
              else if (mobile)
                Column(
                  children: <Widget>[
                    for (final item in items) ...<Widget>[
                      DeviceTileMobile(item: item),
                      const SizedBox(height: 10),
                    ],
                  ],
                )
              else
                _buildDesktopGrid(
                    items,
                    mobile
                        ? constraints.maxWidth - 28
                        : constraints.maxWidth - 48),

              // 最近连接（非收藏页且无搜索时展示）
              if (!widget.favoritesOnly &&
                  !hasFilter &&
                  appState.recentDevices.isNotEmpty) ...<Widget>[
                const SizedBox(height: 26),
                Row(
                  children: <Widget>[
                    Text('最近连接',
                        style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: p.textMain)),
                    const Spacer(),
                    TextButton(
                      onPressed: () => appState.selectSection('history'),
                      child:
                          const Text('连接记录', style: TextStyle(fontSize: 12.5)),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LayoutBuilder(
                  builder: (context, box) {
                    final w = box.maxWidth;
                    final cols =
                        w < 560 ? 1 : (w < 900 ? 2 : (w < 1180 ? 3 : 4));
                    const gap = 14.0;
                    final cw = (w - (cols - 1) * gap) / cols;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: <Widget>[
                        for (final item in appState.recentDevices)
                          SizedBox(
                              width: cw, child: _RecentDeviceTile(item: item)),
                      ],
                    );
                  },
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _buildMobileSearch(AppState appState, AppPalette p) {
    _mobileSearchCtrl ??= TextEditingController(text: appState.searchQuery);
    return SizedBox(
      height: 42,
      child: TextField(
        controller: _mobileSearchCtrl,
        onChanged: appState.setSearchQuery,
        style: TextStyle(fontSize: 13, color: p.textMain),
        decoration: InputDecoration(
          hintText: '搜索设备名称或内网 IP',
          prefixIcon: Icon(Icons.search, size: 19, color: p.textMuted),
          contentPadding:
              const EdgeInsets.symmetric(vertical: 0, horizontal: 12),
        ),
      ),
    );
  }

  Widget _buildHeader(
    BuildContext context,
    AppState appState,
    AppPalette p,
    bool mobile,
    List<DeviceItem> all,
  ) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                widget.favoritesOnly ? '收藏设备' : '我的设备',
                style: TextStyle(
                    fontSize: mobile ? 19 : 22,
                    fontWeight: FontWeight.w800,
                    color: p.textMain),
              ),
              const SizedBox(height: 4),
              Text(
                '在线 ${appState.onlineCount} 台 · 共 ${all.length} 台',
                style: TextStyle(fontSize: 12.5, color: p.textSub),
              ),
            ],
          ),
        ),
        if (mobile)
          IconButton(
            tooltip: '刷新',
            onPressed: appState.isRefreshing ? null : () => appState.refresh(),
            icon: Icon(Icons.refresh, size: 20, color: p.textSub),
          )
        else ...<Widget>[
          OutlinedButton.icon(
            onPressed: () => showAddDeviceDialog(context),
            icon: const Icon(Icons.add, size: 17),
            label: const Text('添加设备'),
          ),
          const SizedBox(width: 10),
          FilledButton.icon(
            onPressed:
                appState.isInspecting ? null : appState.runNetworkInspection,
            icon: appState.isInspecting
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Icon(Icons.radar_rounded, size: 18),
            label: Text(appState.isInspecting ? '巡检中…' : '内网巡检'),
          ),
        ],
      ],
    );
  }

  Widget _buildFilterRow(AppState appState, AppPalette p, bool mobile) {
    const filters = <String>['全部', '电脑', '手机平板'];
    final chips = <Widget>[
      for (final f in filters)
        _FilterChipPill(
          label: f,
          selected: appState.osFilter == f,
          onTap: () => appState.setOsFilter(f),
        ),
    ];

    if (mobile) {
      return Row(
        children: <Widget>[
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(children: chips),
            ),
          ),
          TextButton(
            onPressed:
                appState.isInspecting ? null : appState.runNetworkInspection,
            child: Text(appState.isInspecting ? '巡检中' : '测延迟',
                style: const TextStyle(fontSize: 12.5)),
          ),
        ],
      );
    }

    return Row(
      children: <Widget>[
        ...chips,
        const Spacer(),
        if (appState.searchQuery.isNotEmpty)
          TextButton.icon(
            onPressed: () => appState.setSearchQuery(''),
            icon: const Icon(Icons.clear, size: 15),
            label: Text('清除搜索「${appState.searchQuery}」',
                style: const TextStyle(fontSize: 12)),
          ),
      ],
    );
  }

  Widget _buildDesktopGrid(List<DeviceItem> items, double availableWidth) {
    final w = availableWidth.clamp(240.0, 3000.0);
    final cols = w < 520 ? 1 : (w < 820 ? 2 : (w < 1060 ? 3 : 4));
    const gap = 16.0;
    final cw = (w - (cols - 1) * gap) / cols;
    return Wrap(
      spacing: gap,
      runSpacing: gap,
      children: <Widget>[
        for (final item in items)
          SizedBox(
              width: cw, height: 218, child: DeviceCardDesktop(item: item)),
      ],
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipPill(
      {required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 130),
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 7),
          decoration: BoxDecoration(
            color: selected ? p.primarySoft : p.surface,
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
                color: selected ? p.primary.withAlpha(70) : p.border),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: selected ? p.primary : p.textSub,
            ),
          ),
        ),
      ),
    );
  }
}

class _RecentDeviceTile extends StatelessWidget {
  final DeviceItem item;

  const _RecentDeviceTile({required this.item});

  String _formatLogTime(List<ConnectionLogEntry> logs, String address) {
    for (final l in logs) {
      if (l.address == address) {
        final diff = DateTime.now().difference(l.time);
        if (diff.inMinutes < 1) return '刚刚连接过';
        if (diff.inHours < 1) return '${diff.inMinutes} 分钟前连接';
        if (diff.inDays < 1) return '${diff.inHours} 小时前连接';
        return '${diff.inDays} 天前连接';
      }
    }
    return item.connectAddress;
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final p = AppPalette.of(context);
    final subtitle =
        _formatLogTime(appState.connectionLogs, item.connectAddress);

    return Container(
      height: 66,
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 14),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
                color: p.primarySoft, borderRadius: BorderRadius.circular(10)),
            child: Icon(Icons.desktop_windows_outlined,
                size: 20, color: p.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(item.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.textMain)),
                const SizedBox(height: 3),
                Text(subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: p.textMuted)),
              ],
            ),
          ),
          TextButton(
            onPressed: item.online == false
                ? null
                : () => connectAndNotify(context, appState, item),
            style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8)),
            child: const Text('进入桌面',
                style: TextStyle(fontSize: 12.5, color: AppColors.primary)),
          ),
        ],
      ),
    );
  }
}

class _TailscaleBanner extends StatelessWidget {
  final VoidCallback onOpenTailscale;
  final VoidCallback onGuide;

  const _TailscaleBanner(
      {required this.onOpenTailscale, required this.onGuide});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8EB),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFDE2B3)),
      ),
      child: Row(
        children: <Widget>[
          const Icon(Icons.info_outline_rounded,
              size: 19, color: Color(0xFFD97706)),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              '未检测到 Tailscale 内网连接：请先打开 Tailscale 登录并开启连接，之后点右上角刷新即可自动列出设备。',
              style: const TextStyle(
                  fontSize: 12.5, height: 1.4, color: Color(0xFF92400E)),
            ),
          ),
          TextButton(
              onPressed: onOpenTailscale, child: const Text('打开 Tailscale')),
          TextButton(onPressed: onGuide, child: const Text('查看指南')),
        ],
      ),
    );
  }
}
