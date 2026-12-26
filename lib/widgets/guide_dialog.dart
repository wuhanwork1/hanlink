import 'package:flutter/material.dart';

import '../core/theme.dart';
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
      subtitle: 'Tailscale 内网互联 + HanLink 自研内嵌画面 · 无需任何第三方远控',
      maxWidth: 640,
      actions: <Widget>[
        OutlinedButton.icon(
          onPressed: () => appState.tailscaleService
              .openExternalUrl('https://tailscale.com/download'),
          icon: const Icon(Icons.download, size: 16),
          label: const Text('下载 Tailscale'),
        ),
        OutlinedButton.icon(
          onPressed: () {
            Navigator.of(context).pop();
            appState.selectSection('assist');
          },
          icon: const Icon(Icons.shield_outlined, size: 16),
          label: const Text('本机被控开关'),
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
            title: '在被控设备开启「HanLink 本机被控」',
            lines: <String>[
              '打开 HanLink「远程协助」页，点右侧「开启本机被控（自研内嵌）」，系统弹屏幕录制授权时点允许。',
              'Windows 若弹防火墙提示请点「允许访问」；Mac 在系统设置「隐私与安全性」允许「屏幕录制」（观看）与「辅助功能」（控制）。',
              '安卓手机被控点「开启本机被控」允许录屏即可观看；需鼠标操控手机再开启页面上的「控制权限」。',
            ],
          ),
          SizedBox(height: 12),
          _StepCard(
            number: '3',
            title: '在 HanLink 点「连接」或「进入桌面」',
            lines: <String>[
              '「我的设备」自动列出内网设备，点「连接 / 进入桌面」即可直接在 HanLink 窗口内看到对方画面（默认适应窗口）。',
              '也可在「远程协助」输入对方 100.x IP 点连接；如提示验证码，输入对方「本机被控信息」上显示的 6 位验证码。',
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
