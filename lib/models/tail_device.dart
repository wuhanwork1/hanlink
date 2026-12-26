/// Tailscale 单台设备的网络信息。
class TailDevice {
  final String tailscaleId;
  final String hostname;
  final String dnsName;
  final String ipv4;
  final String ipv6;
  final String os;
  final bool online;
  final bool active;
  final String curAddr;
  final String relay;
  final DateTime? lastSeen;
  final int rxBytes;
  final int txBytes;
  final bool isSelf;
  final List<String> tags;

  const TailDevice({
    required this.tailscaleId,
    required this.hostname,
    required this.dnsName,
    required this.ipv4,
    required this.ipv6,
    required this.os,
    required this.online,
    required this.active,
    required this.curAddr,
    required this.relay,
    this.lastSeen,
    this.rxBytes = 0,
    this.txBytes = 0,
    this.isSelf = false,
    this.tags = const <String>[],
  });

  String get preferredAddress {
    if (ipv4.isNotEmpty) return ipv4;
    if (ipv6.isNotEmpty) return ipv6;
    return dnsName;
  }

  bool get hasActiveDirectStream => curAddr.isNotEmpty;
}

/// 一次 Tailscale 状态快照。
class TailscaleStatus {
  final String backendState;
  final bool reachable;
  final String source;
  final TailDevice? self;
  final List<TailDevice> peers;
  final List<String> health;
  final List<String> diagnostics;
  final String magicDnsSuffix;
  final String tailnetName;
  final String loginName;
  final DateTime fetchedAt;

  const TailscaleStatus({
    required this.backendState,
    required this.reachable,
    required this.source,
    this.self,
    this.peers = const <TailDevice>[],
    this.health = const <String>[],
    this.diagnostics = const <String>[],
    this.magicDnsSuffix = '',
    this.tailnetName = '',
    this.loginName = '',
    required this.fetchedAt,
  });

  bool get isRunning => reachable && backendState == 'Running';

  String get displayAccount {
    if (loginName.isNotEmpty) return loginName;
    if (tailnetName.isNotEmpty) return tailnetName;
    return 'Tailscale 内网';
  }

  factory TailscaleStatus.unreachable(List<String> diagnostics) {
    return TailscaleStatus(
      backendState: 'Unreachable',
      reachable: false,
      source: 'none',
      diagnostics: diagnostics,
      fetchedAt: DateTime.now(),
    );
  }
}

class TailscalePingResult {
  final bool success;
  final bool reachedDirect;
  final bool reachedRelay;
  final double? latencyMs;
  final String summary;
  final String rawOutput;

  const TailscalePingResult({
    required this.success,
    required this.reachedDirect,
    required this.reachedRelay,
    this.latencyMs,
    required this.summary,
    required this.rawOutput,
  });
}

class PortCheckResult {
  final bool reachable;
  final int elapsedMs;
  final String message;

  const PortCheckResult({
    required this.reachable,
    required this.elapsedMs,
    required this.message,
  });
}
