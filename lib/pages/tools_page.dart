import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../services/rustdesk_service.dart';
import '../state/app_scope.dart';
import '../state/app_state.dart';

class ToolsPage extends StatefulWidget {
  const ToolsPage({super.key});

  @override
  State<ToolsPage> createState() => _ToolsPageState();
}

class _ToolsPageState extends State<ToolsPage> {
  final TextEditingController _ipCtrl =
      TextEditingController(text: '100.64.0.11');
  final TextEditingController _portCtrl = TextEditingController(text: '45900');
  String _diagResult = '';
  bool _diagBusy = false;

  @override
  void dispose() {
    _ipCtrl.dispose();
    _portCtrl.dispose();
    super.dispose();
  }

  Future<void> _runPortTest(AppState appState) async {
    setState(() {
      _diagBusy = true;
      _diagResult = '正在测试端口连通性…';
    });
    final port = int.tryParse(_portCtrl.text.trim()) ?? 45900;
    final r =
        await appState.tailscaleService.checkTcpPort(_ipCtrl.text.trim(), port);
    if (mounted) {
      setState(() {
        _diagBusy = false;
        _diagResult = r.message;
      });
    }
  }

  Future<void> _runPing(AppState appState) async {
    setState(() {
      _diagBusy = true;
      _diagResult = '正在通过 Tailscale 打洞 ping（最多约 15 秒）…';
    });
    final r = await appState.pingDeviceTailscale(_ipCtrl.text.trim());
    if (mounted) {
      setState(() {
        _diagBusy = false;
        _diagResult = r.summary;
      });
    }
  }

  Future<void> _manualImport(AppState appState) async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('粘贴 JSON 配置'),
        content: SizedBox(
          width: 480,
          child: TextField(
              controller: ctrl,
              maxLines: 10,
              decoration:
                  const InputDecoration(hintText: '粘贴从另一台设备导出的配置 JSON…')),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text),
              child: const Text('导入')),
        ],
      ),
    );
    ctrl.dispose();
    if (text == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final n = await appState.store.importJson(text);
      messenger.showSnackBar(SnackBar(content: Text('导入成功：合并了 $n 条设备配置')));
    } on FormatException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('导入失败：${e.message}')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final p = AppPalette.of(context);

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: <Widget>[
        Text('工具箱',
            style: TextStyle(
                fontSize: 22, fontWeight: FontWeight.w800, color: p.textMain)),
        const SizedBox(height: 4),
        Text('内网诊断、被控配置与跨设备配置同步（无需任何服务器）',
            style: TextStyle(fontSize: 12.5, color: p.textSub)),
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, box) {
            final twoCols = box.maxWidth >= 820;
            final cw = twoCols ? (box.maxWidth - 18) / 2 : box.maxWidth;
            return Wrap(
              spacing: 18,
              runSpacing: 18,
              children: <Widget>[
                SizedBox(width: cw, child: _buildDiagCard(appState, p)),
                SizedBox(width: cw, child: _buildHostConfigCard(appState, p)),
                SizedBox(width: cw, child: _buildSyncCard(appState, p)),
                SizedBox(width: cw, child: _buildQuickLinksCard(appState, p)),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildDiagCard(AppState appState, AppPalette p) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: p.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _toolTitle(p, Icons.network_ping_rounded, '链路诊断与打洞'),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: TextField(
                    controller: _ipCtrl,
                    decoration: const InputDecoration(labelText: '目标内网 IP')),
              ),
              const SizedBox(width: 10),
              Expanded(
                flex: 2,
                child: TextField(
                    controller: _portCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '端口')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              FilledButton(
                  onPressed: _diagBusy ? null : () => _runPortTest(appState),
                  child: const Text('测试端口')),
              OutlinedButton(
                  onPressed: _diagBusy ? null : () => _runPing(appState),
                  child: const Text('内网打洞测试')),
            ],
          ),
          if (_diagResult.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: p.surfaceSoft,
                  borderRadius: BorderRadius.circular(10)),
              child: SelectableText(_diagResult,
                  style: TextStyle(fontSize: 12.5, color: p.textMain)),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHostConfigCard(AppState appState, AppPalette p) {
    const cmd =
        r'powershell -NoProfile -ExecutionPolicy Bypass -File .\setup-host.ps1';
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: p.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _toolTitle(p, Icons.settings_suggest_rounded, '本机被控入口与兼容工具'),
          const SizedBox(height: 10),
          Text('自研内嵌版无需配置脚本：请直接在「远程协助」页开启本机被控（端口 45900）。下方按钮仅用于旧版兼容直连。',
              style: TextStyle(fontSize: 12.5, height: 1.5, color: p.textSub)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              FilledButton.tonal(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final r = await appState.tailscaleService
                      .enableLocalDirectAccess(21118);
                  messenger.showSnackBar(SnackBar(
                      content: Text(r.message),
                      duration: const Duration(seconds: 6)));
                },
                child: const Text('开启旧版兼容直连'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await Clipboard.setData(ClipboardData(text: cmd));
                  messenger
                      .showSnackBar(const SnackBar(content: Text('脚本命令已复制')));
                },
                icon: const Icon(Icons.copy, size: 15),
                label: const Text('复制配置脚本命令'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSyncCard(AppState appState, AppPalette p) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: p.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _toolTitle(p, Icons.sync_alt_rounded, '配置备份与跨端同步'),
          const SizedBox(height: 10),
          Text('把设备备注、分组、端口与固定密码导出为 JSON，在电脑和手机间同步（请在私人渠道传输，内含明文密码）。',
              style: TextStyle(fontSize: 12.5, height: 1.5, color: p.textSub)),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              FilledButton.icon(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await Clipboard.setData(
                      ClipboardData(text: appState.store.exportJson()));
                  messenger.showSnackBar(const SnackBar(
                      content: Text('配置已导出到剪贴板，请粘贴保存或发送给另一台设备')));
                },
                icon: const Icon(Icons.copy_all, size: 16),
                label: const Text('导出到剪贴板'),
              ),
              OutlinedButton(
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  final data = await Clipboard.getData('text/plain');
                  if (data?.text == null || data!.text!.isEmpty) {
                    messenger
                        .showSnackBar(const SnackBar(content: Text('剪贴板为空')));
                    return;
                  }
                  try {
                    final n = await appState.store.importJson(data.text!);
                    messenger.showSnackBar(
                        SnackBar(content: Text('已导入合并 $n 条设备配置')));
                  } on FormatException catch (e) {
                    messenger.showSnackBar(
                        SnackBar(content: Text('导入失败：${e.message}')));
                  }
                },
                child: const Text('从剪贴板导入'),
              ),
              OutlinedButton(
                  onPressed: () => _manualImport(appState),
                  child: const Text('粘贴文本导入')),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildQuickLinksCard(AppState appState, AppPalette p) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: p.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          _toolTitle(p, Icons.open_in_new_rounded, '常用入口'),
          const SizedBox(height: 8),
          _linkRow(p, '打开 RustDesk 主界面', Icons.desktop_windows_outlined,
              () async {
            final messenger = ScaffoldMessenger.of(context);
            final ok = await appState.rustdeskService
                .openRustDeskMainApp(customPath: appState.store.rustdeskPath);
            if (!ok) {
              messenger.showSnackBar(
                  const SnackBar(content: Text('未找到 RustDesk 客户端')));
            }
          }),
          _linkRow(
              p,
              '下载官方 RustDesk',
              Icons.download_outlined,
              () => appState.tailscaleService
                  .openExternalUrl(RustDeskService.downloadUrl)),
          _linkRow(
              p,
              '下载官方 Tailscale',
              Icons.vpn_lock_outlined,
              () => appState.tailscaleService
                  .openExternalUrl('https://tailscale.com/download')),
          _linkRow(
              p,
              '查看内网设备管理后台',
              Icons.admin_panel_settings_outlined,
              () => appState.tailscaleService.openExternalUrl(
                  'https://login.tailscale.com/admin/machines')),
        ],
      ),
    );
  }

  Widget _toolTitle(AppPalette p, IconData icon, String title) {
    return Row(
      children: <Widget>[
        Icon(icon, size: 20, color: p.primary),
        const SizedBox(width: 8),
        Text(title,
            style: TextStyle(
                fontSize: 16, fontWeight: FontWeight.w700, color: p.textMain)),
      ],
    );
  }

  Widget _linkRow(
      AppPalette p, String label, IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 4),
        child: Row(
          children: <Widget>[
            Icon(icon, size: 18, color: p.textSub),
            const SizedBox(width: 10),
            Expanded(
                child: Text(label,
                    style: TextStyle(fontSize: 13, color: p.textMain))),
            Icon(Icons.chevron_right, size: 18, color: p.textMuted),
          ],
        ),
      ),
    );
  }
}
