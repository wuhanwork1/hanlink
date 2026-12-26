import 'device_meta.dart';
import 'tail_device.dart';

/// 界面展示用的统一设备项。
class DeviceItem {
  final String key;
  final DeviceMeta meta;
  final TailDevice? tail;

  const DeviceItem({required this.key, required this.meta, this.tail});

  String get displayName {
    if (meta.alias.trim().isNotEmpty) return meta.alias.trim();
    if (tail != null && tail!.hostname.trim().isNotEmpty) {
      return tail!.hostname.trim();
    }
    if (meta.customAddress.isNotEmpty) return meta.customAddress;
    return '未命名设备';
  }

  String get connectAddress {
    if (meta.isCustom) return meta.customAddress.trim();
    return tail?.preferredAddress ?? '';
  }

  /// null 表示未知（手动添加的地址）。
  bool? get online {
    if (meta.isCustom) return null;
    return tail?.online ?? false;
  }

  String get os => meta.isCustom ? meta.customOs : (tail?.os ?? 'windows');

  String get groupLabel => meta.group.trim().isEmpty ? '默认' : meta.group.trim();

  bool matchesQuery(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    final haystack = <String>[
      displayName,
      connectAddress,
      tail?.hostname ?? '',
      tail?.dnsName ?? '',
      meta.group,
      meta.note,
      os,
    ].join(' ').toLowerCase();
    return haystack.contains(q);
  }
}
