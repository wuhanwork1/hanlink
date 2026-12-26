import 'package:flutter_test/flutter_test.dart';
import 'package:hanlink/models/device_meta.dart';
import 'package:hanlink/services/tailscale_parser.dart';

void main() {
  group('parseTailscaleStatusJson', () {
    test('解析标准状态 JSON 并提取登录账号与内网名称', () {
      const raw = '''
{
  "BackendState": "Running",
  "MagicDNSSuffix": "hanlink.ts.net",
  "CurrentTailnet": { "Name": "han@outlook.com", "MagicDNSSuffix": "hanlink.ts.net" },
  "User": {
    "12345": { "ID": 12345, "LoginName": "han@outlook.com", "DisplayName": "Han" }
  },
  "Self": {
    "ID": "self1",
    "UserID": 12345,
    "HostName": "DESKTOP-HAN",
    "DNSName": "desktop-han.hanlink.ts.net.",
    "OS": "windows",
    "TailscaleIPs": ["100.64.0.8"],
    "Online": true
  },
  "Peer": {
    "nodekey:1": {
      "ID": "n1",
      "HostName": "HOME-PC",
      "OS": "windows",
      "TailscaleIPs": ["fd7a::2", "100.64.0.11"],
      "Online": true,
      "Active": true,
      "CurAddr": "183.136.21.8:41641"
    }
  }
}
''';
      final s = parseTailscaleStatusJson('cli', raw);
      expect(s.isRunning, isTrue);
      expect(s.loginName, 'han@outlook.com');
      expect(s.tailnetName, 'han@outlook.com');
      expect(s.displayAccount, 'han@outlook.com');
      expect(s.self, isNotNull);
      expect(s.self!.dnsName, 'desktop-han.hanlink.ts.net');
      expect(s.peers, hasLength(1));
      expect(s.peers.single.ipv4, '100.64.0.11');
      expect(s.peers.single.hasActiveDirectStream, isTrue);
    });

    test('未登录状态 Self 为 null 不崩溃', () {
      final s = parseTailscaleStatusJson(
          'cli', '{"BackendState":"NeedsLogin","Self":null}');
      expect(s.isRunning, isFalse);
      expect(s.backendState, 'NeedsLogin');
      expect(s.peers, isEmpty);
    });
  });

  group('ping 与 RustDesk 目标拼接', () {
    test('识别 P2P 直连与 DERP 中继', () {
      final direct = parseTailscalePingOutput(
        0,
        'pong from a (100.64.0.11) via DERP(hkg) in 90ms\npong from a (100.64.0.11) via 1.2.3.4:41641 in 15ms\n',
        '',
      );
      expect(direct.reachedDirect, isTrue);
      expect(direct.reachedRelay, isTrue);

      final relayOnly = parseTailscalePingOutput(
          0, 'pong from a (100.64.0.11) via DERP(hkg) in 90ms', '');
      expect(relayOnly.reachedDirect, isFalse);
      expect(relayOnly.reachedRelay, isTrue);
    });

    test('buildRustDeskTarget 端口规则', () {
      expect(buildRustDeskTarget('100.64.0.11', 21118), '100.64.0.11');
      expect(buildRustDeskTarget('100.64.0.11', 22222), '100.64.0.11:22222');
      expect(
          buildRustDeskTarget('100.64.0.11:33333', 21118), '100.64.0.11:33333');
      expect(DeviceMeta.defaultDirectPort, 21118);
    });
  });
}
