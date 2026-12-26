import '../stream/protocol.dart';

/// 解析用户输入的内网地址，支持纯 IP / 主机名以及 `IP:端口` 形式。
class StreamTarget {
  final String host;
  final int port;

  const StreamTarget({required this.host, required this.port});

  @override
  String toString() => '$host:$port';
}

StreamTarget parseStreamTarget(String rawInput,
    {int defaultPort = HlStreamProtocol.defaultPort}) {
  final s = rawInput.trim();
  if (s.isEmpty) {
    throw const FormatException('地址不能为空');
  }
  if (s.startsWith('[')) {
    final closeIdx = s.indexOf(']');
    if (closeIdx > 0) {
      final host = s.substring(1, closeIdx);
      final rest = s.substring(closeIdx + 1);
      if (rest.startsWith(':')) {
        final p = int.tryParse(rest.substring(1));
        if (p != null && p > 0 && p <= 65535) {
          return StreamTarget(host: host, port: p);
        }
      }
      return StreamTarget(host: host, port: defaultPort);
    }
  }
  final colonCount = ':'.allMatches(s).length;
  if (colonCount == 1) {
    final parts = s.split(':');
    final host = parts[0].trim();
    final p = int.tryParse(parts[1].trim());
    if (host.isEmpty) {
      throw const FormatException('IP 不能为空');
    }
    if (p == null || p <= 0 || p > 65535) {
      throw FormatException('端口号无效：${parts[1]}');
    }
    return StreamTarget(host: host, port: p);
  }
  return StreamTarget(host: s, port: defaultPort);
}
