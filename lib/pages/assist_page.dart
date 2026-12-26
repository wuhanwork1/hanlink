import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/theme.dart';
import '../models/connection_log.dart';
import '../state/app_scope.dart';
import '../state/app_state.dart';
import '../widgets/device_actions.dart';
import '../widgets/ui_primitives.dart';

class AssistPage extends StatefulWidget {
  const AssistPage({super.key});

  @override
  State<AssistPage> createState() => _AssistPageState();
}

class _AssistPageState extends State<AssistPage> {
  final TextEditingController _inputCtrl = TextEditingController();
  bool _connecting = false;
  bool _togglingHost = false;
  bool _obscurePin = true;

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect(AppState appState) async {
    if (_connecting) return;
    setState(() => _connecting = true);
    try {
      await openHanLinkSessionForAddress(
        context,
        appState,
        _inputCtrl.text,
      );
      if (mounted) setState(() {});
    } finally {
      if (mounted) setState(() => _connecting = false);
    }
  }

  Future<void> _toggleHost(AppState appState) async {
    if (_togglingHost) return;
    setState(() => _togglingHost = true);
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (appState.hostServer.isRunning) {
        await appState.stopHostService();
        messenger.showSnackBar(
          const SnackBar(content: Text('本机被控服务已停止')),
        );
      } else {
        final err = await appState.startHostService();
        if (err != null) {
          messenger.showSnackBar(
            SnackBar(content: Text(err), duration: const Duration(seconds: 5)),
          );
        } else {
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                '本机被控已开启（端口 ${appState.store.streamPort}），伙伴可输入内网 IP 直接连入',
              ),
              duration: const Duration(seconds: 4),
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _togglingHost = false);
    }
  }

  Future<void> _editPin(AppState appState) async {
    final ctrl = TextEditingController(text: appState.store.hostPin);
    final val = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('设置本机连接验证码'),
        content: SizedBox(
          width: 340,
          child: TextField(
            controller: ctrl,
            maxLength: 12,
            decoration: const InputDecoration(
              hintText: '4~12 位数字或字母，伙伴连接本机时需输入',
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text.trim()),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (val != null && val.trim().isNotEmpty) {
      await appState.updateHostSettings(hostPin: val.trim());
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
              narrow ? 14 : 24,
              narrow ? 16 : 22,
              narrow ? 14 : 24,
              32,
            ),
            children: <Widget>[
              Text(
                '远程协助',
                style: TextStyle(
                  fontSize: narrow ? 20 : 22,
                  fontWeight: FontWeight.w800,
                  color: p.textMain,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                'HanLink 自研内嵌画面直连：画面直接显示在 HanLink 窗口内，无需安装 RustDesk',
                style: TextStyle(fontSize: 13, color: p.textSub),
              ),
              const SizedBox(height: 20),
              if (narrow)
                Column(
                  children: <Widget>[
                    _buildConnectCard(appState, p),
                    const SizedBox(height: 16),
                    _buildSelfInfoCard(appState, p),
                  ],
                )
              else
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      Expanded(flex: 7, child: _buildConnectCard(appState, p)),
                      const SizedBox(width: 18),
                      Expanded(
                        flex: 6,
                        child: _buildSelfInfoCard(appState, p),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              Row(
                children: <Widget>[
                  Text(
                    '最近连接历史',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: p.textMain,
                    ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => appState.selectSection('history'),
                    child: const Text('全部记录', style: TextStyle(fontSize: 12.5)),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              if (appState.connectionLogs.isEmpty)
                const EmptyStatePanel(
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
                            child: _buildHistoryCard(appState, p, log),
                          ),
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
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(Icons.screen_share_outlined,
                    color: p.primary, size: 21),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '连接伙伴设备',
                  style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: p.textMain),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          Text(
            '伙伴内网 IP / 设备名称',
            style: TextStyle(
                fontSize: 13, fontWeight: FontWeight.w500, color: p.textSub),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _inputCtrl,
            style: TextStyle(
                fontSize: 16, color: p.textMain, fontWeight: FontWeight.w500),
            textInputAction: TextInputAction.go,
            onSubmitted: (_) => _connect(appState),
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: '例如 100.64.1.20（可写 IP:端口 自定义端口）',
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
                          strokeWidth: 2.2, color: Colors.white),
                    )
                  : const Text('连  接（内嵌桌面）',
                      style: TextStyle(fontSize: 15, letterSpacing: 1.5)),
            ),
          ),
          const SizedBox(height: 14),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(Icons.verified_user_outlined, size: 15, color: p.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '自研 HLK1 直连协议 · 默认端口 45900 · 画面在 HanLink 内嵌渲染',
                  style: TextStyle(fontSize: 11.5, color: p.textMuted),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSelfInfoCard(AppState appState, AppPalette p) {
    return AnimatedBuilder(
      animation: appState.hostServer,
      builder: (context, _) {
        final host = appState.hostServer;
        final running = host.isRunning;
        final pin = appState.store.hostPin;
        final streamPort = appState.store.streamPort;
        final selfIp = appState.status.self?.ipv4 ??
            (PlatformEnv.isWeb ? '100.64.0.8' : '未获取');

        return Container(
          padding: const EdgeInsets.all(22),
          decoration: p.cardDecoration(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '本机被控信息',
                      style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: p.textMain),
                    ),
                  ),
                  StatusPill(
                    text: running
                        ? (host.activeClients > 0
                            ? '被控中 · ${host.activeClients}台'
                            : '服务运行中')
                        : '未开启',
                    color: running ? AppColors.green : AppColors.amber,
                    backgroundColor:
                        running ? p.greenSoft : const Color(0xFFFFF4E5),
                    showDot: true,
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '开启后把内网 IP 与验证码发给伙伴即可被远控',
                style: TextStyle(fontSize: 12, color: p.textSub),
              ),
              const SizedBox(height: 16),
              _kvRow(
                p,
                label: '本机直连地址',
                child: Expanded(
                  child: Text(
                    '$selfIp:$streamPort',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: p.primary),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              _kvRow(
                p,
                label: '连接验证码',
                child: Expanded(
                  child: Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          _obscurePin
                              ? List<String>.filled(pin.length, '•').join()
                              : pin,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: p.textMain,
                            letterSpacing: _obscurePin ? 1.5 : 1,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() => _obscurePin = !_obscurePin),
                        child: Icon(
                          _obscurePin
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 17,
                          color: p.textMuted,
                        ),
                      ),
                      const SizedBox(width: 10),
                      InkWell(
                        onTap: () => appState.regenerateHostPin(),
                        child: Text(
                          '随机',
                          style: TextStyle(
                              fontSize: 12.5,
                              color: p.primary,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                      const SizedBox(width: 10),
                      InkWell(
                        onTap: () => _editPin(appState),
                        child: Text(
                          '修改',
                          style: TextStyle(
                              fontSize: 12.5,
                              color: p.primary,
                              fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 18),
              SizedBox(
                width: double.infinity,
                height: 42,
                child: FilledButton.icon(
                  onPressed: _togglingHost ? null : () => _toggleHost(appState),
                  icon: _togglingHost
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(
                              strokeWidth: 2, color: Colors.white),
                        )
                      : Icon(
                          running
                              ? Icons.stop_circle_outlined
                              : Icons.play_circle_outline,
                          size: 18),
                  label: Text(running ? '停止本机被控服务' : '开启本机被控（自研内嵌）'),
                  style: running
                      ? FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFE11D48),
                          foregroundColor: Colors.white,
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () async {
                        final text = '内网直连：$selfIp:$streamPort\n连接验证码：$pin';
                        final messenger = ScaffoldMessenger.of(context);
                        await appState.tailscaleService.copyText(text);
                        messenger.showSnackBar(
                          const SnackBar(content: Text('连接信息已复制，可直接发送给伙伴')),
                        );
                      },
                      icon: const Icon(Icons.copy_rounded, size: 15),
                      label:
                          const Text('复制信息', style: TextStyle(fontSize: 12.5)),
                    ),
                  ),
                  if (PlatformEnv.isAndroid || PlatformEnv.isMacOS) ...<Widget>[
                    const SizedBox(width: 8),
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: () {
                          if (PlatformEnv.isAndroid) {
                            appState.hostServer.backend
                                .openAccessibilitySettings();
                          } else {
                            appState.hostServer.backend.openScreenSettings();
                          }
                        },
                        icon: const Icon(Icons.settings_accessibility_outlined,
                            size: 15),
                        label: Text(
                          PlatformEnv.isAndroid ? '控制权限' : '屏幕权限',
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              if (PlatformEnv.isAndroid && running) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  '安卓被控：屏幕录制开启后即可观看；若需鼠标触控操作，请点上方「控制权限」开启 HanLink 无障碍服务',
                  style:
                      TextStyle(fontSize: 11, color: p.textMuted, height: 1.4),
                ),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _kvRow(AppPalette p, {required String label, required Widget child}) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        SizedBox(
          width: 82,
          child:
              Text(label, style: TextStyle(fontSize: 12.5, color: p.textSub)),
        ),
        const SizedBox(width: 6),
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
              color: p.primarySoft,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(Icons.history_rounded, size: 18, color: p.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  log.name.isEmpty ? log.address : log.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: p.textMain),
                ),
                const SizedBox(height: 2),
                Text(
                  '${log.address} · ${_relTime(log.time)}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, color: p.textMuted),
                ),
              ],
            ),
          ),
          TextButton(
            onPressed: _connecting
                ? null
                : () async {
                    await openHanLinkSessionForAddress(
                        context, appState, log.address);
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
