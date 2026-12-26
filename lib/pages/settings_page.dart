import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/theme.dart';
import '../state/app_scope.dart';
import '../widgets/brand_logo.dart';
import '../widgets/guide_dialog.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  final TextEditingController _pathCtrl = TextEditingController();
  bool _pathInit = false;

  @override
  void dispose() {
    _pathCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final store = appState.store;
    final p = AppPalette.of(context);
    if (!_pathInit) {
      _pathCtrl.text = store.rustdeskPath;
      _pathInit = true;
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: <Widget>[
        Text('设置',
            style: TextStyle(
                fontSize: 22, fontWeight: FontWeight.w800, color: p.textMain)),
        const SizedBox(height: 18),
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                if (PlatformEnv.isWeb ||
                    MediaQuery.of(context).size.width < 860) ...<Widget>[
                  if (MediaQuery.of(context).size.width < 860) ...<Widget>[
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: <Widget>[
                        OutlinedButton.icon(
                          onPressed: () => appState.selectSection('favorites'),
                          icon: const Icon(Icons.star_border_rounded, size: 17),
                          label: const Text('收藏设备'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => appState.selectSection('history'),
                          icon: const Icon(Icons.history_rounded, size: 17),
                          label: const Text('连接记录'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                  ],
                ],
                _section(
                  p,
                  title: '外观',
                  children: <Widget>[
                    _rowTitle('界面主题模式', '默认采用 UU 远程风格的浅色蓝白主题'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      children: <Widget>[
                        _chip('浅色模式', store.themeMode == 'light',
                            () => store.updateSettings(themeMode: 'light')),
                        _chip('深色模式', store.themeMode == 'dark',
                            () => store.updateSettings(themeMode: 'dark')),
                        _chip('跟随系统', store.themeMode == 'system',
                            () => store.updateSettings(themeMode: 'system')),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _section(
                  p,
                  title: '刷新与连接',
                  children: <Widget>[
                    _rowTitle('自动刷新内网状态间隔', '定时更新设备在线列表，关闭后不自动轮询'),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: <Widget>[
                        _chip('关闭自动刷新', store.autoRefreshSeconds == 0,
                            () => store.updateSettings(autoRefreshSeconds: 0)),
                        _chip('5 秒', store.autoRefreshSeconds == 5,
                            () => store.updateSettings(autoRefreshSeconds: 5)),
                        _chip('10 秒', store.autoRefreshSeconds == 10,
                            () => store.updateSettings(autoRefreshSeconds: 10)),
                        _chip('30 秒', store.autoRefreshSeconds == 30,
                            () => store.updateSettings(autoRefreshSeconds: 30)),
                      ],
                    ),
                    if (PlatformEnv.isAndroid) ...<Widget>[
                      const SizedBox(height: 10),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('兼容模式自动复制密码到剪贴板',
                            style: TextStyle(fontSize: 14)),
                        subtitle: const Text('仅旧版兼容跳转 RustDesk 时使用；自研内嵌直连无需此项'),
                        value: store.autoCopyPasswordOnAndroid,
                        onChanged: (v) =>
                            store.updateSettings(autoCopyPasswordOnAndroid: v),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 14),
                _section(
                  p,
                  title: '旧版兼容（可选 RustDesk 客户端）',
                  children: <Widget>[
                    Text('自研内嵌直连不需要安装 RustDesk，以下仅留给旧版兼容场景。',
                        style: TextStyle(fontSize: 12, color: p.textSub)),
                    const SizedBox(height: 10),
                    if (PlatformEnv.isDesktopNative) ...<Widget>[
                      TextField(
                        controller: _pathCtrl,
                        decoration: InputDecoration(
                          labelText: 'rustdesk 可执行文件路径（留空自动查找）',
                          hintText: PlatformEnv.isWindows
                              ? r'C:\Program Files\RustDesk\rustdesk.exe'
                              : '/Applications/RustDesk.app/Contents/MacOS/RustDesk',
                          suffixIcon: IconButton(
                            icon: const Icon(Icons.save_outlined),
                            onPressed: () {
                              store.updateSettings(
                                  rustdeskPath: _pathCtrl.text.trim());
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(content: Text('路径已保存')));
                            },
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: <Widget>[
                        OutlinedButton.icon(
                          onPressed: () async {
                            final ok = await appState.rustdeskService
                                .openRustDeskMainApp(
                                    customPath: store.rustdeskPath);
                            if (!ok && context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                      content: Text('未找到 RustDesk，请先安装')));
                            }
                          },
                          icon: const Icon(Icons.open_in_new, size: 16),
                          label: const Text('打开 RustDesk 主界面'),
                        ),
                        TextButton(
                          onPressed: () => appState.tailscaleService
                              .openExternalUrl('https://rustdesk.com/zh/'),
                          child: const Text('下载官方 RustDesk'),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                _section(
                  p,
                  title: 'Tailscale 内网状态',
                  children: <Widget>[
                    Wrap(
                      spacing: 24,
                      runSpacing: 8,
                      children: <Widget>[
                        Text('运行状态：${appState.status.backendState}',
                            style: TextStyle(fontSize: 13, color: p.textSub)),
                        Text('本机内网 IP：${appState.status.self?.ipv4 ?? '未获取'}',
                            style: TextStyle(fontSize: 13, color: p.textSub)),
                        Text('账号：${appState.status.displayAccount}',
                            style: TextStyle(fontSize: 13, color: p.textSub)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: <Widget>[
                        OutlinedButton(
                            onPressed: appState.openTailscale,
                            child: const Text('打开 Tailscale 客户端')),
                        OutlinedButton(
                            onPressed: () => appState.refresh(),
                            child: const Text('立即刷新内网状态')),
                      ],
                    ),
                  ],
                ),
                if (appState.hiddenDevices.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 14),
                  _section(
                    p,
                    title: '隐藏的设备（${appState.hiddenDevices.length}）',
                    children: <Widget>[
                      for (final d in appState.hiddenDevices)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: Text(d.displayName),
                          subtitle: Text(d.connectAddress),
                          trailing: TextButton(
                            onPressed: () => store.saveMeta(
                                d.key, d.meta.copyWith(hidden: false)),
                            child: const Text('恢复显示'),
                          ),
                        ),
                    ],
                  ),
                ],
                const SizedBox(height: 14),
                _section(
                  p,
                  title: '关于 HanLink',
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        HanLinkLogo(size: 44),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: <Widget>[
                              Text('HanLink v2.0.0（自研内嵌版）',
                                  style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w700,
                                      color: p.textMain)),
                              const SizedBox(height: 4),
                              Text(
                                  'HanLink 自研 HLK1 画面推流与内嵌渲染引擎 · 基于 Tailscale 内网直连。\n画面在 HanLink 窗口内直接呈现，无需第三方远控内核。',
                                  style: TextStyle(
                                      fontSize: 12,
                                      height: 1.45,
                                      color: p.textSub)),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: OutlinedButton.icon(
                        onPressed: () => showGuideDialog(context),
                        icon: const Icon(Icons.menu_book_outlined, size: 17),
                        label: const Text('查看使用指南'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _chip(String label, bool selected, VoidCallback onTap) {
    return ChoiceChip(
        label: Text(label), selected: selected, onSelected: (_) => onTap());
  }

  Widget _rowTitle(String title, String subtitle) {
    final builder = Builder(builder: (context) {
      final p = AppPalette.of(context);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title,
              style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w600,
                  color: p.textMain)),
          const SizedBox(height: 3),
          Text(subtitle, style: TextStyle(fontSize: 12, color: p.textSub)),
        ],
      );
    });
    return builder;
  }

  Widget _section(AppPalette p,
      {required String title, required List<Widget> children}) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: p.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(title,
              style: TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w700,
                  color: p.textMain)),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}
