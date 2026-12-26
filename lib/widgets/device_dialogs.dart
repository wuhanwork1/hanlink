import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../models/device_item.dart';
import '../models/device_meta.dart';
import '../models/tail_device.dart';
import '../state/app_scope.dart';
import 'device_actions.dart';
import 'ui_primitives.dart';
import 'wallpaper_picker.dart';

Future<void> showDeviceDetailDialog(
    BuildContext context, DeviceItem item) async {
  final res = await showDialog<({DeviceItem item, bool connectNow})>(
    context: context,
    builder: (_) => _DeviceDetailDialog(item: item),
  );
  if (res == null || !context.mounted) return;

  final appState = AppScope.of(context);
  await appState.store.saveMeta(res.item.key, res.item.meta);
  if (!context.mounted) return;

  if (res.connectNow) {
    await connectAndNotify(context, appState, res.item);
  } else {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('已保存设备设置')),
    );
  }
}

class _DeviceDetailDialog extends StatefulWidget {
  final DeviceItem item;

  const _DeviceDetailDialog({required this.item});

  @override
  State<_DeviceDetailDialog> createState() => _DeviceDetailDialogState();
}

class _DeviceDetailDialogState extends State<_DeviceDetailDialog> {
  late final TextEditingController _aliasCtrl;
  late final TextEditingController _groupCtrl;
  late final TextEditingController _portCtrl;
  late final TextEditingController _pwdCtrl;
  late final TextEditingController _noteCtrl;
  late int _wallpaperIndex;
  late String _wallpaperPath;
  bool _obscure = true;

  PortCheckResult? _portResult;
  TailscalePingResult? _pingResult;
  bool _testing = false;
  bool _pinging = false;

  @override
  void initState() {
    super.initState();
    final m = widget.item.meta;
    _aliasCtrl = TextEditingController(text: m.alias);
    _groupCtrl = TextEditingController(text: m.group);
    _portCtrl = TextEditingController(text: m.port.toString());
    _pwdCtrl = TextEditingController(text: m.password);
    _noteCtrl = TextEditingController(text: m.note);
    _wallpaperIndex = m.wallpaperIndex;
    _wallpaperPath = m.wallpaperPath;
  }

  @override
  void dispose() {
    _aliasCtrl.dispose();
    _groupCtrl.dispose();
    _portCtrl.dispose();
    _pwdCtrl.dispose();
    _noteCtrl.dispose();
    super.dispose();
  }

  DeviceItem _buildUpdatedItem() {
    final port = int.tryParse(_portCtrl.text.trim()) ?? 21118;
    final meta = widget.item.meta.copyWith(
      alias: _aliasCtrl.text.trim(),
      group: _groupCtrl.text.trim(),
      port: port.clamp(1, 65535),
      password: _pwdCtrl.text,
      note: _noteCtrl.text.trim(),
      wallpaperIndex: _wallpaperIndex,
      wallpaperPath: _wallpaperPath,
    );
    return DeviceItem(key: widget.item.key, meta: meta, tail: widget.item.tail);
  }

  @override
  Widget build(BuildContext context) {
    final appState = AppScope.of(context);
    final p = AppPalette.of(context);
    final item = widget.item;

    return AppDialogFrame(
      title: item.displayName,
      subtitle: '设备地址：${item.connectAddress}',
      maxWidth: 560,
      actions: <Widget>[
        if (item.meta.isCustom)
          TextButton(
            onPressed: () async {
              await appState.store.removeMeta(item.key);
              if (context.mounted) Navigator.of(context).pop();
            },
            child: Text('删除设备', style: TextStyle(color: AppColors.red)),
          )
        else
          TextButton(
            onPressed: () async {
              await appState.store
                  .saveMeta(item.key, item.meta.copyWith(hidden: true));
              if (context.mounted) Navigator.of(context).pop();
            },
            child: Text('隐藏设备', style: TextStyle(color: p.textSub)),
          ),
        OutlinedButton(
          onPressed: () {
            Navigator.of(context)
                .pop((item: _buildUpdatedItem(), connectNow: false));
          },
          child: const Text('保存修改'),
        ),
        FilledButton.icon(
          onPressed: item.online == false
              ? null
              : () => Navigator.of(context)
                  .pop((item: _buildUpdatedItem(), connectNow: true)),
          icon: const Icon(Icons.arrow_forward_rounded, size: 17),
          label: const Text('进入桌面'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              DeviceStatusBadge(online: item.online, frosted: false),
              OsBadge(os: item.os, frosted: false),
              if (item.tail != null && item.tail!.hasActiveDirectStream)
                StatusPill(
                  text: 'P2P 直连活动',
                  color: AppColors.green,
                  backgroundColor: p.greenSoft,
                ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _aliasCtrl,
                  decoration: InputDecoration(
                    labelText: '备注名称（留空显示原名 ${item.tail?.hostname ?? ''}）',
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _groupCtrl,
                  decoration: const InputDecoration(labelText: '分组（可选）'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Row(
            children: <Widget>[
              Expanded(
                child: TextField(
                  controller: _portCtrl,
                  keyboardType: TextInputType.number,
                  decoration:
                      const InputDecoration(labelText: '直连端口（默认 21118）'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                flex: 2,
                child: TextField(
                  controller: _pwdCtrl,
                  obscureText: _obscure,
                  decoration: InputDecoration(
                    labelText: '固定访问密码（仅存本机）',
                    suffixIcon: IconButton(
                      icon: Icon(
                          _obscure
                              ? Icons.visibility_outlined
                              : Icons.visibility_off_outlined,
                          size: 19),
                      onPressed: () => setState(() => _obscure = !_obscure),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _noteCtrl,
            decoration: const InputDecoration(labelText: '备注说明（可选）'),
          ),
          const SizedBox(height: 18),
          WallpaperPicker(
            selectedIndex: _wallpaperIndex,
            imagePath: _wallpaperPath,
            onIndexChanged: (i) => setState(() => _wallpaperIndex = i),
            onPathChanged: (path) => setState(() => _wallpaperPath = path),
          ),
          const SizedBox(height: 18),
          Divider(height: 1, color: p.border),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              OutlinedButton.icon(
                onPressed: _testing
                    ? null
                    : () async {
                        setState(() => _testing = true);
                        final res = await appState.testDevicePort(item);
                        if (mounted) {
                          setState(() {
                            _testing = false;
                            _portResult = res;
                          });
                        }
                      },
                icon: _testing
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.network_ping, size: 17),
                label: const Text('测试直连端口'),
              ),
              OutlinedButton.icon(
                onPressed: _pinging
                    ? null
                    : () async {
                        setState(() => _pinging = true);
                        final res = await appState
                            .pingDeviceTailscale(item.connectAddress);
                        if (mounted) {
                          setState(() {
                            _pinging = false;
                            _pingResult = res;
                          });
                        }
                      },
                icon: _pinging
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.bolt_outlined, size: 17),
                label: const Text('内网链路打洞'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  await Clipboard.setData(
                      ClipboardData(text: item.connectAddress));
                  if (context.mounted) {
                    ScaffoldMessenger.of(context)
                        .showSnackBar(const SnackBar(content: Text('IP 已复制')));
                  }
                },
                icon: const Icon(Icons.copy, size: 16),
                label: const Text('复制 IP'),
              ),
            ],
          ),
          if (_portResult != null) ...<Widget>[
            const SizedBox(height: 10),
            Text(_portResult!.message,
                style: TextStyle(
                    fontSize: 12.5,
                    color: _portResult!.reachable
                        ? AppColors.green
                        : AppColors.red)),
          ],
          if (_pingResult != null) ...<Widget>[
            const SizedBox(height: 6),
            Text(_pingResult!.summary,
                style: TextStyle(
                    fontSize: 12.5,
                    color: _pingResult!.reachedDirect
                        ? AppColors.green
                        : p.textSub)),
          ],
        ],
      ),
    );
  }
}

Future<void> showAddDeviceDialog(BuildContext context,
    {String initialAddress = ''}) async {
  final result = await showDialog<DeviceMeta>(
    context: context,
    builder: (_) => _AddDeviceDialog(initialAddress: initialAddress),
  );
  if (result == null || !context.mounted) return;
  final appState = AppScope.of(context);
  final key = 'manual_${DateTime.now().millisecondsSinceEpoch}';
  await appState.store.saveMeta(key, result);
  if (context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('已添加设备')));
  }
}

class _AddDeviceDialog extends StatefulWidget {
  final String initialAddress;

  const _AddDeviceDialog({required this.initialAddress});

  @override
  State<_AddDeviceDialog> createState() => _AddDeviceDialogState();
}

class _AddDeviceDialogState extends State<_AddDeviceDialog> {
  late final TextEditingController _addressCtrl =
      TextEditingController(text: widget.initialAddress);
  final TextEditingController _aliasCtrl = TextEditingController();
  final TextEditingController _portCtrl = TextEditingController(text: '21118');
  final TextEditingController _pwdCtrl = TextEditingController();
  String _os = 'windows';
  int _wallpaperIndex = 0;
  String _error = '';

  @override
  void dispose() {
    _addressCtrl.dispose();
    _aliasCtrl.dispose();
    _portCtrl.dispose();
    _pwdCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppDialogFrame(
      title: '添加设备',
      subtitle: '支持添加 Tailscale 内网 IP、局域网 IP 或自定义直连地址',
      maxWidth: 500,
      actions: <Widget>[
        OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('取消')),
        FilledButton(
          onPressed: () {
            final addr = _addressCtrl.text.trim();
            if (addr.isEmpty) {
              setState(() => _error = '请填写连接地址（例如 100.x.x.x）');
              return;
            }
            final port = int.tryParse(_portCtrl.text.trim());
            if (port == null || port < 1 || port > 65535) {
              setState(() => _error = '端口号需在 1–65535 之间');
              return;
            }
            Navigator.of(context).pop(
              DeviceMeta(
                isCustom: true,
                customAddress: addr,
                alias: _aliasCtrl.text.trim(),
                customOs: _os,
                port: port,
                password: _pwdCtrl.text,
                wallpaperIndex: _wallpaperIndex,
              ),
            );
          },
          child: const Text('添加'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            controller: _addressCtrl,
            autofocus: true,
            decoration: const InputDecoration(
                labelText: '连接地址', hintText: '例如 100.64.1.25'),
          ),
          const SizedBox(height: 12),
          TextField(
              controller: _aliasCtrl,
              decoration: const InputDecoration(
                  labelText: '设备名称（可选）', hintText: '例如：家里台式机')),
          const SizedBox(height: 12),
          Row(
            children: <Widget>[
              Expanded(
                child: DropdownButtonFormField<String>(
                  value: _os,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: '对方系统'),
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem(value: 'windows', child: Text('Windows')),
                    DropdownMenuItem(value: 'macos', child: Text('macOS')),
                    DropdownMenuItem(value: 'android', child: Text('Android')),
                    DropdownMenuItem(value: 'ios', child: Text('iOS')),
                    DropdownMenuItem(value: 'linux', child: Text('Linux')),
                  ],
                  onChanged: (v) {
                    if (v != null) setState(() => _os = v);
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                    controller: _portCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: '端口')),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextField(
              controller: _pwdCtrl,
              decoration: const InputDecoration(labelText: '固定密码（可选）')),
          if (_error.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            Text(_error,
                style: const TextStyle(fontSize: 12, color: AppColors.red)),
          ],
          const SizedBox(height: 16),
          WallpaperPicker(
            selectedIndex: _wallpaperIndex,
            imagePath: '',
            onIndexChanged: (i) => setState(() => _wallpaperIndex = i),
            onPathChanged: (_) {},
          ),
        ],
      ),
    );
  }
}
