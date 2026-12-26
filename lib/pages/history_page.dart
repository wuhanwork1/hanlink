import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../models/connection_log.dart';
import '../state/app_scope.dart';
import '../widgets/ui_primitives.dart';

class HistoryPage extends StatelessWidget {
  const HistoryPage({super.key});

  String _fmt(DateTime t) {
    String two(int v) => v.toString().padLeft(2, '0');
    return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final p = AppPalette.of(context);
    final logs = appState.connectionLogs;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text('连接记录',
                      style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                          color: p.textMain)),
                  const SizedBox(height: 4),
                  Text('共 ${logs.length} 条连接历史（保存在本机）',
                      style: TextStyle(fontSize: 12.5, color: p.textSub)),
                ],
              ),
            ),
            if (logs.isNotEmpty)
              OutlinedButton.icon(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      title: const Text('清空连接记录？'),
                      content: const Text('仅清空本机历史记录列表，不影响已保存的设备备注与密码。'),
                      actions: <Widget>[
                        TextButton(
                            onPressed: () => Navigator.of(ctx).pop(false),
                            child: const Text('取消')),
                        FilledButton(
                            onPressed: () => Navigator.of(ctx).pop(true),
                            child: const Text('清空')),
                      ],
                    ),
                  );
                  if (ok == true) appState.store.clearLogs();
                },
                icon: const Icon(Icons.delete_outline, size: 17),
                label: const Text('清空记录'),
              ),
          ],
        ),
        const SizedBox(height: 18),
        if (logs.isEmpty)
          const EmptyStatePanel(
            icon: Icons.history_rounded,
            title: '还没有连接记录',
            description: '从「我的设备」或「远程协助」发起连接后，这里会记录每次连接的时间与结果。',
          )
        else
          Container(
            decoration: p.cardDecoration(),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: <Widget>[
                for (var i = 0; i < logs.length; i++) ...<Widget>[
                  if (i > 0) Divider(height: 1, color: p.border),
                  _HistoryRow(
                    log: logs[i],
                    timeText: _fmt(logs[i].time),
                    onReconnect: () async {
                      final r =
                          await appState.connectRawAddress(logs[i].address);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context)
                            .showSnackBar(SnackBar(content: Text(r.message)));
                      }
                    },
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}

class _HistoryRow extends StatelessWidget {
  final ConnectionLogEntry log;
  final String timeText;
  final VoidCallback onReconnect;

  const _HistoryRow(
      {required this.log, required this.timeText, required this.onReconnect});

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: <Widget>[
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: log.success ? p.greenSoft : p.surfaceSoft,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              log.success ? Icons.check_circle_outline : Icons.error_outline,
              size: 19,
              color: log.success ? AppColors.green : p.textMuted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(log.name.isEmpty ? log.address : log.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: p.textMain)),
          ),
          Expanded(
            flex: 3,
            child: Text(log.address,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12.5, color: p.textSub)),
          ),
          Expanded(
            flex: 3,
            child: Text(timeText,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: p.textMuted)),
          ),
          TextButton(
              onPressed: onReconnect,
              child: const Text('再次连接', style: TextStyle(fontSize: 12.5))),
        ],
      ),
    );
  }
}
