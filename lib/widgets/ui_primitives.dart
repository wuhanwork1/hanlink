import 'package:flutter/material.dart';

import '../core/app_config.dart';
import '../core/theme.dart';

class OsBadge extends StatelessWidget {
  final String os;
  final bool frosted;

  const OsBadge({super.key, required this.os, this.frosted = true});

  IconData get _icon {
    switch (os.toLowerCase()) {
      case 'windows':
        return Icons.desktop_windows_outlined;
      case 'macos':
      case 'darwin':
        return Icons.laptop_mac_outlined;
      case 'android':
        return Icons.android_outlined;
      case 'ios':
        return Icons.phone_iphone_outlined;
      case 'linux':
        return Icons.terminal_outlined;
      default:
        return Icons.devices_other_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final bg = frosted
        ? Colors.white.withAlpha(230)
        : (p.isDark ? p.surfaceSoft : AppColors.lightSoft);
    final fg = frosted ? const Color(0xFF2B364C) : p.textSub;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(_icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            PlatformEnv.osLabel(os),
            style:
                TextStyle(fontSize: 11, color: fg, fontWeight: FontWeight.w500),
          ),
        ],
      ),
    );
  }
}

class StatusPill extends StatelessWidget {
  final String text;
  final Color color;
  final Color backgroundColor;
  final bool showDot;

  const StatusPill({
    super.key,
    required this.text,
    required this.color,
    required this.backgroundColor,
    this.showDot = true,
  });

  factory StatusPill.online(BuildContext context) {
    final p = AppPalette.of(context);
    return StatusPill(
      text: '在线',
      color: AppColors.green,
      backgroundColor:
          Colors.white.withAlpha(235).withAlpha(p.isDark ? 225 : 240),
      showDot: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (showDot) ...<Widget>[
            Container(
              width: 6,
              height: 6,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: color == AppColors.green
                      ? const Color(0xFF12966B)
                      : color),
            ),
          ),
        ],
      ),
    );
  }
}

class DeviceStatusBadge extends StatelessWidget {
  final bool? online;
  final bool frosted;

  const DeviceStatusBadge(
      {super.key, required this.online, this.frosted = true});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    if (online == null) {
      return StatusPill(
        text: '手动地址',
        color: p.primary,
        backgroundColor: frosted ? Colors.white.withAlpha(232) : p.primarySoft,
      );
    }
    if (online!) {
      return StatusPill(
        text: '在线',
        color: AppColors.green,
        backgroundColor: frosted ? Colors.white.withAlpha(235) : p.greenSoft,
      );
    }
    return StatusPill(
      text: '离线',
      color: const Color(0xFF64748B),
      backgroundColor: frosted ? Colors.white.withAlpha(235) : p.surfaceSoft,
    );
  }
}

/// UU 远程风格的简洁白色圆角弹窗外壳。
class AppDialogFrame extends StatelessWidget {
  final String title;
  final String? subtitle;
  final Widget child;
  final List<Widget> actions;
  final double maxWidth;

  const AppDialogFrame({
    super.key,
    required this.title,
    this.subtitle,
    required this.child,
    this.actions = const <Widget>[],
    this.maxWidth = 520,
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: Dialog(
        backgroundColor: p.surface,
        elevation: 8,
        shadowColor: Colors.black.withAlpha(40),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: maxWidth,
            maxHeight: media.size.height * 0.88,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 20, 16, 0),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            title,
                            style: TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: p.textMain),
                          ),
                          if (subtitle != null) ...<Widget>[
                            const SizedBox(height: 4),
                            Text(subtitle!,
                                style: TextStyle(
                                    fontSize: 12.5, color: p.textSub)),
                          ],
                        ],
                      ),
                    ),
                    IconButton(
                      onPressed: () => Navigator.of(context).pop(),
                      icon: Icon(Icons.close, size: 20, color: p.textMuted),
                    ),
                  ],
                ),
              ),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(24, 18, 24, 8),
                  child: child,
                ),
              ),
              if (actions.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 20),
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    alignment: WrapAlignment.end,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: actions,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 空状态提示面板。
class EmptyStatePanel extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final List<Widget> actions;

  const EmptyStatePanel({
    super.key,
    required this.icon,
    required this.title,
    required this.description,
    this.actions = const <Widget>[],
  });

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 44, horizontal: 24),
      decoration: BoxDecoration(
        color: p.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: p.border),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 68,
            height: 68,
            decoration: BoxDecoration(
                color: p.primarySoft, borderRadius: BorderRadius.circular(20)),
            child: Icon(icon, size: 34, color: p.primary),
          ),
          const SizedBox(height: 18),
          Text(title,
              style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: p.textMain)),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Text(
              description,
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, height: 1.55, color: p.textSub),
            ),
          ),
          if (actions.isNotEmpty) ...<Widget>[
            const SizedBox(height: 20),
            Wrap(
                spacing: 10,
                runSpacing: 10,
                alignment: WrapAlignment.center,
                children: actions),
          ],
        ],
      ),
    );
  }
}
