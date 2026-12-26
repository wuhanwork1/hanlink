import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../services/rustdesk_service.dart';
import '../state/app_scope.dart';
import 'ui_primitives.dart';

Future<void> showGuideDialog(BuildContext context) {
  return showDialog<void>(
      context: context, builder: (_) => const _GuideDialog());
}

class _GuideDialog extends StatelessWidget {
  const _GuideDialog();

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    return AppDialogFrame(
      title: '三步跑通远程直连',
      subtitle: 'Tailscale 负责内网互联 · RustDesk 负责桌面控制 · 无需服务器',
      maxWidth: 640,
      actions: <Widget>[
        OutlinedButton.icon(
          onPressed: () => appState.tailscaleService
              .openExternalUrl('https://tailscale.com/download'),
          icon: const Icon(Icons.download, size: 16),
          label: const Text('下载 Tailscale'),
        ),
        OutlinedButton.icon(
          onPressed: () => appState.tailscaleService
              .openExternalUrl(RustDeskService.downloadUrl),
          icon: const Icon(Icons.download, size: 16),
          label: const Text('下载 RustDesk'),
        ),
        FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('知道了')),
      ],
      child: Column(
        children: const <Widget>[
          _StepCard(
            number: '1',
            title: '所有设备登录同一个 Tailscale 账号',
            lines: <String>[
              '电脑、安卓手机、Mac 都安装 Tailscale，推荐统一用微软账号（Microsoft）登录（国内直连无需梯子）。',
              '手机端打开 Tailscale 顶部的 Connect 开关，安卓系统弹出 VPN 请求点 OK。',
            ],
          ),
          SizedBox(height: 12),
          _StepCard(
            number: '2',
            title: '被控电脑开启「启用直接 IP 访问」',
            lines: <String>[
              'Windows：安装 RustDesk 后点主界面「安装/启动服务」，然后 设置 → 安全 → 点「解锁」 → 勾选「启用直接 IP 访问」（端口默认 21118）。',
              'macOS：系统设置 → 隐私与安全性 中授予 RustDesk「屏幕录制」和「辅助功能」，重启 RustDesk 后同样在 设置 → 安全 开启直接 IP 访问。',
              '建议在同一安全页设置一个 8 位以上的固定密码（方便无人值守直连）。',
            ],
          ),
          SizedBox(height: 12),
          _StepCard(
            number: '3',
            title: '在 HanLink 点「连接」或「进入桌面」',
            lines: <String>[
              '「我的设备」会自动列出同一内网下的电脑，点设备卡片上的「连接」即可自动调起本机 RustDesk 直连对方 100.x IP。',
              '提前在设备详情里填好固定密码，桌面端 RustDesk 1.4+ 可免输密码直达桌面；安卓端会自动复制密码方便粘贴。',
            ],
          ),
        ],
      ),
    );
  }
}

class _StepCard extends StatelessWidget {
  final String number;
  final String title;
  final List<String> lines;

  const _StepCard(
      {required this.number, required this.title, required this.lines});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: p.surfaceSoft,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: p.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: 26,
            height: 26,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
                color: AppColors.primary, shape: BoxShape.circle),
            child: Text(number,
                style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 13)),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(title,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: p.textMain)),
                const SizedBox(height: 6),
                for (final l in lines)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text('• $l',
                        style: TextStyle(
                            fontSize: 12.5, height: 1.45, color: p.textSub)),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
