import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/theme.dart';
import '../models/connection_log.dart';
import '../state/app_scope.dart';
import '../state/app_state.dart';
import '../widgets/ui_primitives.dart';

class AssistPage extends StatefulWidget {
  const AssistPage({super.key});

  @override
  State<AssistPage> createState() => _AssistPageState();
}

class _AssistPageState extends State<AssistPage> {
  final TextEditingController _inputCtrl = TextEditingController();
  bool _connecting = false;
  bool _obscureLocalPwd = true;

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect(AppState appState) async {
    if (_connecting) return;
    setState(() => _connecting = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      final res = await appState.connectRawAddress(_inputCtrl.text);
      messenger.showSnackBar(SnackBar(
          content: Text(res.message), duration: const Duration(seconds: 4)));
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _editLocalPassword(AppState appState) async {
    final ctrl = TextEditingController(text: appState.store.selfPasswordHint);
    final val = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('本机固定密码备忘'),
        content: SizedBox(
          width: 360,
          child: TextField(
            controller: ctrl,
            decoration: const InputDecoration(
              hintText: '填入本机 RustDesk 的固定密码（仅本地备忘）',
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('取消')),
          FilledButton(
              onPressed: () => Navigator.of(ctx).pop(ctrl.text),
              child: const Text('保存')),
        ],
      ),
    );
    ctrl.dispose();
    if (val != null) {
      await appState.store.updateSettings(selfPasswordHint: val);
    }
  }

  String _relTime(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return '刚刚';
    if (d.inHours < 1) return '${d.inMinutes} 分钟前';
    if (d.inDays < 1) return '${d.inHours} 小时前';
    return '${d.inDays} 天前';
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final p = AppPalette.of(context);
    final status = appState.status;
    final selfIp =
        status.self?.ipv4 ?? (PlatformEnv.isWeb ? '100.64.0.8' : '未获取');

    return RefreshIndicator(
      onRefresh: () async {
        await appState.refresh();
        await appState.refreshLocalDirectStatus();
      },
      child: LayoutBuilder(
        builder: (context, constraints) {
          final narrow = constraints.maxWidth < 860;
          return ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: EdgeInsets.fromLTRB(
                narrow ? 14 : 24, narrow ? 16 : 22, narrow ? 14 : 24, 32),
            children: <Widget>[
              Text('远程协助',
                  style: TextStyle(
                      fontSize: narrow ? 20 : 22,
                      fontWeight: FontWeight.w800,
                      color: p.textMain)),
              const SizedBox(height: 5),
              Text('输入伙伴设备的内网 IP 即可直连，也可把本机信息发给伙伴让对方连入',
                  style: TextStyle(fontSize: 13, color: p.textSub)),
              const SizedBox(height: 20),
              if (narrow)
                Column(children: <Widget>[
                  _buildConnectCard(appState, p),
                  const SizedBox(height: 16),
                  _buildSelfInfoCard(appState, p, selfIp),
                ])
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(flex: 7, child: _buildConnectCard(appState, p)),
                      const SizedBox(width: 18),
                      Expanded(
                          flex: 5,
                          child: _buildSelfInfoCard(appState, p, selfIp)),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              Row(
                children: <Widget>[
                  Text('最近连接历史',
                      style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: p.textMain)),
                  const Spacer(),
                  TextButton(
                    onPressed: () => appState.selectSection('history'),
                    child: const Text('全部记录', style: TextStyle(fontSize: 12.5)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (appState.connectionLogs.isEmpty)
                EmptyStatePanel(
                  icon: Icons.history_rounded,
                  title: '暂无连接历史',
                  description: '连接过的设备会自动出现在这里，方便下次一键重连。',
                )
              else
                LayoutBuilder(
                  builder: (context, box) {
                    final cols =
                        box.maxWidth < 520 ? 1 : (box.maxWidth < 900 ? 2 : 3);
                    const gap = 12.0;
                    final cw = (box.maxWidth - (cols - 1) * gap) / cols;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: <Widget>[
                        for (final log in appState.connectionLogs.take(6))
                          SizedBox(
                              width: cw,
                              child: _buildHistoryCard(appState, p, log)),
                      ],
                    );
                  },
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildConnectCard(AppState appState, AppPalette p) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: p.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                    color: p.primarySoft,
                    borderRadius: BorderRadius.circular(11)),
                child: Icon(Icons.screen_share_outlined,
                    color: p.primary, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text('连接伙伴设备',
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: p.textMain)),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text('伙伴内网 IP / 设备名称',
              style: TextStyle(
                  fontSize: 13, fontWeight: FontWeight.w500, color: p.textSub)),
          const SizedBox(height: 8),
          TextField(
            controller: _inputCtrl,
            style: TextStyle(
                fontSize: 16, color: p.textMain, fontWeight: FontWeight.w500),
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _connect(appState),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: '例如 100.64.1.20（也可填名称或 IP:端口）',
              prefixIcon: const Icon(Icons.tag_rounded, size: 20),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
              suffixIcon: _inputCtrl.text.isNotEmpty
                  ? IconButton(
                      icon: Icon(Icons.cancel, size: 19, color: p.textMuted),
                      onPressed: () {
                        _inputCtrl.clear();
                        setState(() {});
                      },
                    )
                  : null,
            ),
          ),
          const SizedBox(height: 16),
          SizedBox(
            width: double.infinity,
            height: 46,
            child: FilledButton(
              onPressed: _connecting ? null : () => _connect(appState),
              child: _connecting
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                          strokeWidth: 2.2, color: Colors.white))
                  : const Text('连  接',
                      style: TextStyle(fontSize: 15, letterSpacing: 2)),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Icon(Icons.shield_outlined, size: 15, color: p.textMuted),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '基于 Tailscale 内网直连（默认端口 21118），不经过公共远控服务器',
                  style: TextStyle(fontSize: 11.5, color: p.textMuted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSelfInfoCard(AppState appState, AppPalette p, String selfIp) {
    final listening = appState.localPortListening;
    final pwd = appState.store.selfPasswordHint;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: p.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text('本机被控信息',
              style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: p.textMain)),
          const SizedBox(height: 4),
          Text('伙伴在自己设备上输入这些信息即可连入本机',
              style: TextStyle(fontSize: 12, color: p.textSub)),
          const SizedBox(height: 16),
          _kvRow(
            p,
            label: '本机内网 IP',
            child: Expanded(
              child: Text(selfIp,
                  style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: p.primary)),
            ),
          ),
          const SizedBox(height: 12),
          _kvRow(
            p,
            label: '被控直连状态',
            child: Expanded(
              child: Row(
                children: <Widget>[
                  Flexible(
                    child: StatusPill(
                      text: listening == null
                          ? '检测中…'
                          : (listening ? '端口 21118 已就绪' : '直连端口未监听'),
                      color: listening == false
                          ? AppColors.amber
                          : AppColors.green,
                      backgroundColor: listening == false
                          ? const Color(0xFFFFF4E5)
                          : p.greenSoft,
                      showDot: true,
                    ),
                  ),
                  IconButton(
                    tooltip: '重新检测',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints:
                        const BoxConstraints(minWidth: 28, minHeight: 28),
                    onPressed: appState.refreshLocalDirectStatus,
                    icon: Icon(Icons.refresh, size: 16, color: p.textMuted),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _kvRow(
            p,
            label: '固定密码备忘',
            child: Expanded(
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      pwd.isEmpty
                          ? '未填写'
                          : (_obscureLocalPwd
                              ? List<String>.filled(pwd.length, '•').join()
                              : pwd),
                      style: TextStyle(
                          fontSize: 13,
                          color: pwd.isEmpty ? p.textMuted : p.textMain),
                    ),
                  ),
                  if (pwd.isNotEmpty)
                    GestureDetector(
                      onTap: () =>
                          setState(() => _obscureLocalPwd = !_obscureLocalPwd),
                      child: Icon(
                          _obscureLocalPwd
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 17,
                          color: p.textMuted),
                    ),
                  const SizedBox(width: 8),
                  InkWell(
                    onTap: () => _editLocalPassword(appState),
                    child: Text('设置',
                        style: TextStyle(
                            fontSize: 12.5,
                            color: p.primary,
                            fontWeight: FontWeight.w600)),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          Row(
            children: <Widget>[
              Expanded(
                child: FilledButton.icon(
                  onPressed: () async {
                    final text = StringBuffer('我的内网直连地址：$selfIp\n');
                    if (pwd.isNotEmpty) text.write('密码：$pwd');
                    final messenger = ScaffoldMessenger.of(context);
                    await appState.tailscaleService.copyText(text.toString());
                    messenger.showSnackBar(
                        const SnackBar(content: Text('本机连接信息已复制，可直接粘贴发送')));
                  },
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('复制信息'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              onPressed: () async {
                final messenger = ScaffoldMessenger.of(context);
                final res = await appState.tailscaleService
                    .enableLocalDirectAccess(21118);
                messenger.showSnackBar(SnackBar(
                    content: Text(res.message),
                    duration: const Duration(seconds: 6)));
              },
              icon: const Icon(Icons.settings_suggest_outlined, size: 16),
              label: const Text('一键开启本机直连', style: TextStyle(fontSize: 12.5)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kvRow(AppPalette p, {required String label, required Widget child}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        SizedBox(
          width: 88,
          child:
              Text(label, style: TextStyle(fontSize: 12.5, color: p.textSub)),
        ),
        const SizedBox(width: 8),
        child,
      ],
    );
  }

  Widget _buildHistoryCard(
      AppState appState, AppPalette p, ConnectionLogEntry log) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Row(
        children: <Widget>[
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
                color: p.primarySoft, borderRadius: BorderRadius.circular(9)),
            child: Icon(Icons.history_rounded, size: 18, color: p.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(log.name.isEmpty ? log.address : log.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: p.textMain)),
                const SizedBox(height: 2),
                Text('${log.address} · ${_relTime(log.time)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11, color: p.textMuted)),
              ],
            ),
          ),
          TextButton(
            onPressed: _connecting
                ? null
                : () async {
                    final messenger = ScaffoldMessenger.of(context);
                    final r = await appState.connectRawAddress(log.address);
                    messenger.showSnackBar(SnackBar(content: Text(r.message)));
                  },
            style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 8)),
            child: const Text('连接', style: TextStyle(fontSize: 12.5)),
          ),
        ],
      ),
    );
  }
}
