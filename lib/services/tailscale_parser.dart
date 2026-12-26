import 'dart:convert';

import '../models/device_meta.dart';
import '../models/tail_device.dart';

/// 解析 `tailscale status --json` 或 LocalAPI `/localapi/v0/status` 返回的 JSON。
TailscaleStatus parseTailscaleStatusJson(String source, String rawJson) {
  final dynamic decoded = json.decode(rawJson);
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Tailscale 返回的 JSON 顶层不是对象');
  }

  final backendState = (decoded['BackendState'] as String?) ?? 'Unknown';
  final magicDnsSuffix = (decoded['MagicDNSSuffix'] as String?) ?? '';

  String tailnetName = magicDnsSuffix;
  final rawTailnet = decoded['CurrentTailnet'];
  if (rawTailnet is Map) {
    final name = rawTailnet['Name'];
    if (name is String && name.isNotEmpty) tailnetName = name;
  }

  final rawUsers = decoded['User'];
  final userMap = rawUsers is Map
      ? Map<String, dynamic>.from(rawUsers)
      : <String, dynamic>{};

  final rawSelf = decoded['Self'];
  TailDevice? self;
  String loginName = '';
  if (rawSelf is Map) {
    self = _parsePeer(Map<String, dynamic>.from(rawSelf), isSelf: true);
    final selfUid = rawSelf['UserID']?.toString() ?? '';
    final matchedUser = userMap[selfUid];
    if (matchedUser is Map && matchedUser['LoginName'] is String) {
      loginName = matchedUser['LoginName'] as String;
    }
  }
  if (loginName.isEmpty) {
    for (final entry in userMap.entries) {
      final v = entry.value;
      if (v is Map &&
          v['LoginName'] is String &&
          (v['LoginName'] as String).isNotEmpty) {
        loginName = v['LoginName'] as String;
        break;
      }
    }
  }

  final List<TailDevice> peers = <TailDevice>[];
  final rawPeer = decoded['Peer'];
  final selfTsId = self?.tailscaleId ?? '';
  if (rawPeer is Map) {
    rawPeer.forEach((key, value) {
      if (value is Map) {
        final m = Map<String, dynamic>.from(value);
        final id = (m['ID'] as String?) ?? key.toString();
        peers.add(_parsePeer(m, isSelf: selfTsId.isNotEmpty && id == selfTsId));
      }
    });
  } else if (rawPeer is List) {
    for (final item in rawPeer) {
      if (item is Map) {
        final m = Map<String, dynamic>.from(item);
        peers.add(_parsePeer(m, isSelf: false));
      }
    }
  }

  final List<String> health = <String>[];
  final rawHealth = decoded['Health'];
  if (rawHealth is List) {
    for (final h in rawHealth) {
      if (h != null && h.toString().trim().isNotEmpty) health.add(h.toString());
    }
  }

  return TailscaleStatus(
    backendState: backendState,
    reachable: true,
    source: source,
    self: self,
    peers: peers,
    health: health,
    magicDnsSuffix: magicDnsSuffix,
    tailnetName: tailnetName,
    loginName: loginName,
    fetchedAt: DateTime.now(),
  );
}

TailDevice _parsePeer(Map<String, dynamic> map, {required bool isSelf}) {
  final rawIps = map['TailscaleIPs'];
  final ips = <String>[];
  if (rawIps is List) {
    for (final ip in rawIps) {
      if (ip != null) ips.add(ip.toString());
    }
  }

  var ipv4 = '';
  for (final ip in ips) {
    if (ip.startsWith('100.')) {
      ipv4 = ip;
      break;
    }
  }
  if (ipv4.isEmpty) {
    for (final ip in ips) {
      if (!ip.contains(':')) {
        ipv4 = ip;
        break;
      }
    }
  }

  var ipv6 = '';
  for (final ip in ips) {
    if (ip.contains(':')) {
      ipv6 = ip;
      break;
    }
  }

  var dnsName = ((map['DNSName'] as String?) ?? '').trim();
  if (dnsName.endsWith('.')) {
    dnsName = dnsName.substring(0, dnsName.length - 1);
  }

  DateTime? lastSeen;
  final rawLastSeen = map['LastSeen'];
  if (rawLastSeen is String && rawLastSeen.isNotEmpty) {
    lastSeen = DateTime.tryParse(rawLastSeen)?.toLocal();
  }

  final rawTags = map['Tags'];
  final tags = <String>[];
  if (rawTags is List) {
    for (final t in rawTags) {
      if (t != null) tags.add(t.toString());
    }
  }

  return TailDevice(
    tailscaleId: (map['ID'] as String?) ?? '',
    hostname: ((map['HostName'] as String?) ?? '').trim(),
    dnsName: dnsName,
    ipv4: ipv4,
    ipv6: ipv6,
    os: ((map['OS'] as String?) ?? '').toLowerCase(),
    online: (map['Online'] as bool?) ?? false,
    active: (map['Active'] as bool?) ?? false,
    curAddr: ((map['CurAddr'] as String?) ?? '').trim(),
    relay: ((map['Relay'] as String?) ?? '').trim(),
    lastSeen: lastSeen,
    rxBytes: (map['RxBytes'] as num?)?.toInt() ?? 0,
    txBytes: (map['TxBytes'] as num?)?.toInt() ?? 0,
    isSelf: isSelf || (map['Self'] as bool?) == true,
    tags: tags,
  );
}

TailscalePingResult parseTailscalePingOutput(
  int exitCode,
  String stdoutText,
  String stderrText,
) {
  final combined = <String>[
    ...stdoutText.split(RegExp(r'\r?\n')),
    ...stderrText.split(RegExp(r'\r?\n')),
  ].where((line) => line.trim().isNotEmpty).toList();

  final raw = combined.join('\n');
  var reachedDirect = false;
  var reachedRelay = false;
  double? lastLatency;

  final viaRegex = RegExp(r'via\s+(.+?)\s+in\s+([0-9.]+)ms');
  for (final line in combined) {
    final match = viaRegex.firstMatch(line);
    if (match == null) continue;
    final via = match.group(1) ?? '';
    final ms = double.tryParse(match.group(2) ?? '');
    if (ms != null) lastLatency = ms;
    if (via.toUpperCase().startsWith('DERP')) {
      reachedRelay = true;
    } else {
      reachedDirect = reachedDirect || via.isNotEmpty;
    }
  }

  final success = reachedDirect || reachedRelay;

  String summary;
  if (reachedDirect) {
    summary = lastLatency != null
        ? 'P2P 点对点直连已打通（约 ${lastLatency.toStringAsFixed(0)} ms）'
        : 'P2P 点对点直连已打通';
  } else if (reachedRelay) {
    summary = lastLatency != null
        ? '当前走 DERP 中继（约 ${lastLatency.toStringAsFixed(0)} ms），直连仍在协商'
        : '当前走 DERP 中继，直连仍在协商';
  } else if (raw.isNotEmpty) {
    summary = '未收到 pong：${raw.split('\n').first.trim()}';
  } else {
    summary = '未收到响应，请确认对方 Tailscale 在线';
  }

  return TailscalePingResult(
    success: success,
    reachedDirect: reachedDirect,
    reachedRelay: reachedRelay,
    latencyMs: lastLatency,
    summary: summary,
    rawOutput: raw,
  );
}

String buildRustDeskTarget(String address, int port) {
  final trimmed = address.trim();
  if (trimmed.isEmpty) return trimmed;
  if (trimmed.startsWith('[')) return trimmed;
  final colonCount = ':'.allMatches(trimmed).length;
  if (colonCount == 1) return trimmed;
  if (colonCount > 1) {
    return port != DeviceMeta.defaultDirectPort ? '[$trimmed]:$port' : trimmed;
  }
  return port != DeviceMeta.defaultDirectPort ? '$trimmed:$port' : trimmed;
}
