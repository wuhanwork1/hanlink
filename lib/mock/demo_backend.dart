import '../models/connection_log.dart';
import '../models/device_meta.dart';
import '../models/tail_device.dart';
import '../services/device_store.dart';
import '../services/rustdesk_service.dart';
import '../services/tailscale_service.dart';

/// Web 预览与自动化测试用的模拟后端：返回逼真的 Tailscale 设备与延迟数据。
class DemoTailscaleService extends TailscaleService {
  int _tick = 0;

  @override
  Future<TailscaleStatus> fetchStatus() async {
    _tick++;
    final now = DateTime.now();
    return TailscaleStatus(
      backendState: 'Running',
      reachable: true,
      source: 'cli',
      loginName: 'han@outlook.com',
      tailnetName: 'han@outlook.com',
      magicDnsSuffix: 'hanlink.ts.net',
      self: const TailDevice(
        tailscaleId: 'self-node',
        hostname: 'DESKTOP-HAN',
        dnsName: 'desktop-han.hanlink.ts.net',
        ipv4: '100.64.0.8',
        ipv6: '',
        os: 'windows',
        online: true,
        active: true,
        curAddr: '',
        relay: 'hkg',
        isSelf: true,
      ),
      peers: <TailDevice>[
        const TailDevice(
          tailscaleId: 'n1',
          hostname: 'HOME-PC',
          dnsName: 'home-pc.hanlink.ts.net',
          ipv4: '100.64.0.11',
          ipv6: '',
          os: 'windows',
          online: true,
          active: true,
          curAddr: '183.136.21.8:41641',
          relay: 'hkg',
          rxBytes: 125829120,
          txBytes: 88238800,
        ),
        const TailDevice(
          tailscaleId: 'n2',
          hostname: 'MacBook-Pro',
          dnsName: 'macbook-pro.hanlink.ts.net',
          ipv4: '100.64.0.22',
          ipv6: '',
          os: 'macos',
          online: true,
          active: true,
          curAddr: '183.136.22.19:41641',
          relay: 'hkg',
        ),
        const TailDevice(
          tailscaleId: 'n3',
          hostname: 'V2546A',
          dnsName: 'v2546a.hanlink.ts.net',
          ipv4: '100.64.0.33',
          ipv6: '',
          os: 'android',
          online: true,
          active: false,
          curAddr: '',
          relay: 'hkg',
        ),
        const TailDevice(
          tailscaleId: 'n4',
          hostname: 'iPad-Air',
          dnsName: 'ipad-air.hanlink.ts.net',
          ipv4: '100.64.0.44',
          ipv6: '',
          os: 'ios',
          online: true,
          active: false,
          curAddr: '',
          relay: 'hkg',
        ),
        const TailDevice(
          tailscaleId: 'n5',
          hostname: 'OFFICE-PC',
          dnsName: 'office-pc.hanlink.ts.net',
          ipv4: '100.64.0.55',
          ipv6: '',
          os: 'windows',
          online: true,
          active: false,
          curAddr: '',
          relay: 'hkg',
        ),
        TailDevice(
          tailscaleId: 'n6',
          hostname: 'Old-ThinkPad',
          dnsName: 'old-thinkpad.hanlink.ts.net',
          ipv4: '100.64.0.66',
          ipv6: '',
          os: 'windows',
          online: false,
          active: false,
          curAddr: '',
          relay: '',
          lastSeen: now.subtract(const Duration(hours: 5)),
        ),
      ],
      fetchedAt: now,
    );
  }

  int _simulatedMs(String host) {
    if (host.contains('.11')) return 11 + (_tick % 3);
    if (host.contains('.22')) return 19 + (_tick % 4);
    if (host.contains('.33')) return 26 + (_tick % 5);
    if (host.contains('.44')) return 24 + (_tick % 3);
    if (host.contains('.55')) return 34 + (_tick % 6);
    return 128;
  }

  @override
  Future<PortCheckResult> checkTcpPort(String host, int port) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    if (host.endsWith('.66')) {
      return PortCheckResult(
        reachable: false,
        elapsedMs: 4000,
        message: '连接 $port 超时：设备当前离线',
      );
    }
    final ms = _simulatedMs(host);
    return PortCheckResult(
      reachable: true,
      elapsedMs: ms,
      message: '端口 $port 可达（$ms ms）',
    );
  }

  @override
  Future<TailscalePingResult> tailscalePing(String address) async {
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final ms = _simulatedMs(address);
    return TailscalePingResult(
      success: true,
      reachedDirect: true,
      reachedRelay: false,
      latencyMs: ms.toDouble(),
      summary: 'P2P 点对点直连已打通（约 $ms ms）',
      rawOutput:
          'pong from $address ($address) via DERP(hkg) in 86ms\npong from peer ($address) via 183.136.21.8:41641 in ${ms}ms',
    );
  }
}

class DemoRustDeskService extends RustDeskService {
  @override
  Future<RustDeskLaunchResult> connect({
    required String address,
    required int port,
    String password = '',
    String rustdeskCustomPath = '',
    bool autoCopyPasswordOnAndroid = true,
  }) async {
    await Future<void>.delayed(const Duration(milliseconds: 650));
    return RustDeskLaunchResult(
      success: true,
      message: '正在打开远程桌面：$address（预览模式模拟启动）',
    );
  }

  @override
  Future<bool> openRustDeskMainApp({String customPath = ''}) async => true;
}

/// 预览模式下的预置备注与历史连接，让界面一打开就是整理好设备后的真实样貌。
Future<void> seedDemoStoreIfNeeded(DeviceStore store) async {
  final now = DateTime.now();
  final metas = <String, DeviceMeta>{
    'ts_100.64.0.11': const DeviceMeta(
      alias: '家里台式机',
      group: '家里',
      favorite: true,
      port: 21118,
      wallpaperIndex: 0,
      note: '书房 Windows 11，已开启固定密码',
    ),
    'ts_100.64.0.22': const DeviceMeta(
      alias: '公司 MacBook',
      group: '公司',
      favorite: true,
      port: 21118,
      wallpaperIndex: 1,
      note: 'M 系列芯片，16G 内存',
    ),
    'ts_100.64.0.33': const DeviceMeta(
      alias: '我的 iQOO',
      group: '手机平板',
      favorite: false,
      port: 21118,
      wallpaperIndex: 2,
      note: 'OriginOS，需保持后台运行',
    ),
    'ts_100.64.0.44': const DeviceMeta(
      alias: '客厅 iPad',
      group: '手机平板',
      favorite: false,
      port: 21118,
      wallpaperIndex: 3,
    ),
    'ts_100.64.0.55': const DeviceMeta(
      alias: '办公室主机',
      group: '公司',
      favorite: false,
      port: 21118,
      wallpaperIndex: 4,
    ),
    'ts_100.64.0.66': const DeviceMeta(
      alias: '旧笔记本',
      group: '家里',
      favorite: false,
      port: 21118,
      wallpaperIndex: 5,
    ),
  };

  final logs = <ConnectionLogEntry>[
    ConnectionLogEntry(
      time: now.subtract(const Duration(minutes: 12)),
      address: '100.64.0.11',
      name: '家里台式机',
      success: true,
    ),
    ConnectionLogEntry(
      time: now.subtract(const Duration(hours: 2, minutes: 20)),
      address: '100.64.0.22',
      name: '公司 MacBook',
      success: true,
    ),
    ConnectionLogEntry(
      time: now.subtract(const Duration(hours: 6)),
      address: '100.64.0.55',
      name: '办公室主机',
      success: true,
    ),
    ConnectionLogEntry(
      time: now.subtract(const Duration(days: 1, hours: 3)),
      address: '100.64.0.33',
      name: '我的 iQOO',
      success: true,
    ),
  ];

  await store.seedDemoData(demoMetas: metas, demoLogs: logs);
}
