import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;

import '../core/app_config.dart';
import '../mock/demo_backend.dart';
import '../models/connection_log.dart';
import '../models/device_item.dart';
import '../models/device_meta.dart';
import '../models/tail_device.dart';
import '../services/device_store.dart';
import '../services/rustdesk_service.dart';
import '../services/tailscale_service.dart';
import '../stream/capture_backend.dart';
import '../stream/host_server.dart';

/// HanLink 全局状态：负责 Tailscale 快照、连接流程编排、内网巡检、导航与搜索筛选。
class AppState extends ChangeNotifier {
  final DeviceStore store;
  final TailscaleService tailscaleService;
  final RustDeskService rustdeskService;

  AppState({
    DeviceStore? store,
    TailscaleService? tailscaleService,
    RustDeskService? rustdeskService,
    HanLinkHostServer? hostServer,
  })  : store = store ?? DeviceStore(),
        hostServer = hostServer ??
            HanLinkHostServer(
              backend: PlatformEnv.useMockBackend
                  ? DemoCaptureBackend()
                  : MethodChannelCaptureBackend(),
            ),
        tailscaleService = tailscaleService ??
            (PlatformEnv.useMockBackend
                ? DemoTailscaleService()
                : TailscaleService()),
        rustdeskService = rustdeskService ??
            (PlatformEnv.useMockBackend
                ? DemoRustDeskService()
                : RustDeskService()) {
    this.store.addListener(_onStoreChanged);
    _lastRefreshSeconds = this.store.autoRefreshSeconds;
  }

  TailscaleStatus _status = TailscaleStatus(
    backendState: 'Unknown',
    reachable: false,
    source: 'none',
    fetchedAt: DateTime.now(),
  );

  bool _isRefreshing = false;
  bool _initialized = false;
  bool _isInspecting = false;
  int _lastRefreshSeconds = 10;
  Timer? _refreshTimer;

  String _currentSection = 'devices';
  String _searchQuery = '';
  String _osFilter = '全部';
  bool? _localPortListening;

  final Map<String, PortCheckResult> portResults = <String, PortCheckResult>{};
  final Set<String> checkingPortKeys = <String>{};
  final Set<String> connectingKeys = <String>{};
  final Map<String, String> connectingStage = <String, String>{};
  final HanLinkHostServer hostServer;

  TailscaleStatus get status => _status;
  bool get isRefreshing => _isRefreshing;
  bool get initialized => _initialized;
  bool get isInspecting => _isInspecting;
  String get currentSection => _currentSection;
  String get searchQuery => _searchQuery;
  String get osFilter => _osFilter;
  bool? get localPortListening => _localPortListening;

  Future<void> init() async {
    if (_initialized) return;
    await store.load();
    if (PlatformEnv.useMockBackend) {
      await seedDemoStoreIfNeeded(store);
      final p = PlatformEnv.queryParam('page');
      const allowed = <String>[
        'devices',
        'assist',
        'favorites',
        'history',
        'tools',
        'settings',
      ];
      if (p != null && allowed.contains(p)) _currentSection = p;
    }
    _initialized = true;
    _lastRefreshSeconds = store.autoRefreshSeconds;
    _startTimer();
    notifyListeners();

    await refresh(silent: true);
    await refreshLocalDirectStatus();
  }

  void _onStoreChanged() {
    if (store.autoRefreshSeconds != _lastRefreshSeconds) {
      _lastRefreshSeconds = store.autoRefreshSeconds;
      _startTimer();
    }
    notifyListeners();
  }

  void _startTimer() {
    _refreshTimer?.cancel();
    _refreshTimer = null;
    final sec = store.autoRefreshSeconds;
    if (sec > 0) {
      _refreshTimer = Timer.periodic(
        Duration(seconds: sec),
        (_) => refresh(silent: true),
      );
    }
  }

  void selectSection(String section) {
    if (_currentSection == section) return;
    _currentSection = section;
    notifyListeners();
  }

  void setSearchQuery(String value) {
    if (_searchQuery == value) return;
    _searchQuery = value;
    notifyListeners();
  }

  void setOsFilter(String value) {
    if (_osFilter == value) return;
    _osFilter = value;
    notifyListeners();
  }

  ThemeMode get themeMode {
    switch (store.themeMode) {
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.light;
    }
  }

  Future<void> refresh({bool silent = false}) async {
    if (_isRefreshing) return;
    _isRefreshing = true;
    if (!silent) notifyListeners();
    try {
      _status = await tailscaleService.fetchStatus();
    } catch (e) {
      _status = TailscaleStatus.unreachable(<String>['刷新状态异常：$e']);
    } finally {
      _isRefreshing = false;
      notifyListeners();
    }
  }

  /// 检测本机 HanLink 自研直连端口（默认 45900）是否在监听。
  Future<void> refreshLocalDirectStatus() async {
    if (hostServer.isRunning) {
      _localPortListening = true;
      notifyListeners();
      return;
    }
    if (PlatformEnv.useMockBackend) {
      _localPortListening = false;
      notifyListeners();
      return;
    }
    final res = await tailscaleService.checkTcpPort(
      '127.0.0.1',
      store.streamPort,
    );
    _localPortListening = res.reachable;
    notifyListeners();
  }

  List<DeviceItem> get allDevices {
    final items = <DeviceItem>[];
    final seen = <String>{};

    for (final peer in _status.peers) {
      if (peer.isSelf) continue;
      final key = keyForTailDevice(peer);
      final meta = store.metaOf(key);
      if (meta.hidden) continue;
      seen.add(key);
      items.add(DeviceItem(key: key, meta: meta, tail: peer));
    }

    store.metas.forEach((key, meta) {
      if (!meta.isCustom || seen.contains(key)) return;
      items.add(DeviceItem(key: key, meta: meta));
    });

    items.sort((a, b) {
      if (a.meta.favorite != b.meta.favorite) return a.meta.favorite ? -1 : 1;
      final ao = a.online == true ? 1 : 0;
      final bo = b.online == true ? 1 : 0;
      if (ao != bo) return bo.compareTo(ao);
      return a.displayName.toLowerCase().compareTo(b.displayName.toLowerCase());
    });
    return items;
  }

  List<DeviceItem> get hiddenDevices {
    final list = <DeviceItem>[];
    for (final peer in _status.peers) {
      final key = keyForTailDevice(peer);
      final meta = store.metaOf(key);
      if (meta.hidden) list.add(DeviceItem(key: key, meta: meta, tail: peer));
    }
    return list;
  }

  int get onlineCount => allDevices.where((d) => d.online == true).length;

  List<DeviceItem> filteredDevices({bool favoritesOnly = false}) {
    return allDevices.where((item) {
      if (favoritesOnly && !item.meta.favorite) return false;
      if (_osFilter != '全部') {
        final label = PlatformEnv.osLabel(item.os);
        if (_osFilter == '电脑') {
          if (label != 'Windows' && label != 'macOS' && label != 'Linux') {
            return false;
          }
        } else if (_osFilter == '手机平板') {
          if (label != 'Android' && label != 'iOS') {
            return false;
          }
        } else if (label != _osFilter) {
          return false;
        }
      }
      return item.matchesQuery(_searchQuery);
    }).toList();
  }

  /// 最近连接过的设备（去重，按时间倒序，返回对应 DeviceItem 或临时构造项）。
  List<DeviceItem> get recentDevices {
    final result = <DeviceItem>[];
    final seenAddresses = <String>{};
    final all = allDevices;
    for (final log in store.logs) {
      if (seenAddresses.contains(log.address)) continue;
      seenAddresses.add(log.address);
      DeviceItem? found;
      for (final item in all) {
        if (item.connectAddress == log.address) {
          found = item;
          break;
        }
      }
      result.add(
        found ??
            DeviceItem(
              key: 'recent_${log.address}',
              meta: DeviceMeta(
                isCustom: true,
                alias: log.name,
                customAddress: log.address,
              ),
            ),
      );
      if (result.length >= 4) break;
    }
    return result;
  }

  List<ConnectionLogEntry> get connectionLogs => store.logs;

  Future<PortCheckResult> testDevicePort(DeviceItem item) async {
    checkingPortKeys.add(item.key);
    notifyListeners();
    try {
      final res = await tailscaleService.checkTcpPort(
        item.connectAddress,
        item.meta.port,
      );
      portResults[item.key] = res;
      return res;
    } finally {
      checkingPortKeys.remove(item.key);
      notifyListeners();
    }
  }

  Future<void> runNetworkInspection() async {
    if (_isInspecting) return;
    _isInspecting = true;
    notifyListeners();
    try {
      final targets = allDevices.where((d) => d.online == true).toList();
      await Future.wait(targets.map(testDevicePort));
    } finally {
      _isInspecting = false;
      notifyListeners();
    }
  }

  Future<TailscalePingResult> pingDeviceTailscale(String address) {
    return tailscaleService.tailscalePing(address);
  }

  /// 一键连接流程编排：检测内网 -> 测试端口 -> 调起 RustDesk 远程桌面。
  Future<RustDeskLaunchResult> connectDevice(DeviceItem item) async {
    if (connectingKeys.contains(item.key)) {
      return const RustDeskLaunchResult(
        success: false,
        message: '该设备正在连接中，请稍候',
      );
    }
    connectingKeys.add(item.key);
    connectingStage[item.key] = '检测内网…';
    notifyListeners();

    RustDeskLaunchResult result;
    try {
      // 对 Tailscale 内网设备先做一次端口预检，帮助发现未开直连的设备（但不阻断连接尝试）。
      if (item.connectAddress.isNotEmpty && !PlatformEnv.useMockBackend) {
        connectingStage[item.key] = '测试直连端口…';
        notifyListeners();
        await tailscaleService.checkTcpPort(
          item.connectAddress,
          item.meta.port,
        );
      } else {
        await Future<void>.delayed(const Duration(milliseconds: 200));
      }

      connectingStage[item.key] = '正在打开桌面…';
      notifyListeners();
      result = await rustdeskService.connect(
        address: item.connectAddress,
        port: item.meta.port,
        password: item.meta.password,
        rustdeskCustomPath: store.rustdeskPath,
        autoCopyPasswordOnAndroid: store.autoCopyPasswordOnAndroid,
      );
    } catch (e) {
      result = RustDeskLaunchResult(success: false, message: '连接异常：$e');
    } finally {
      connectingKeys.remove(item.key);
      connectingStage.remove(item.key);
    }

    await store.addConnectionLog(
      address: item.connectAddress,
      name: item.displayName,
      success: result.success,
      message: result.message,
    );
    notifyListeners();
    return result;
  }

  /// 远程协助页输入地址直接连接：若匹配已有设备则复用其密码/端口配置。
  Future<RustDeskLaunchResult> connectRawAddress(String rawInput) async {
    final input = rawInput.trim();
    if (input.isEmpty) {
      return const RustDeskLaunchResult(
        success: false,
        message: '请先输入对方的内网 IP 或设备名称',
      );
    }
    for (final item in allDevices) {
      if (item.connectAddress == input ||
          item.displayName.toLowerCase() == input.toLowerCase() ||
          (item.tail != null &&
              item.tail!.hostname.toLowerCase() == input.toLowerCase())) {
        return connectDevice(item);
      }
    }
    final adhoc = DeviceItem(
      key: 'adhoc_$input',
      meta: DeviceMeta(isCustom: true, customAddress: input),
    );
    return connectDevice(adhoc);
  }

  Future<bool> openTailscale() => tailscaleService.openTailscaleApp();

  /// 开启 HanLink 自研本机被控服务：先请求屏幕录制权限，再启动 TCP 推流服务。
  /// 成功返回 null，失败返回中文错误原因。
  Future<String?> startHostService() async {
    try {
      final perm = await hostServer.backend.requestScreenPermission();
      if (perm['granted'] != true) {
        final msg = (perm['message'] as String?) ?? '';
        if (msg.isNotEmpty && msg != 'ok') return msg;
        return '未获得屏幕录制权限，请在系统设置允许 HanLink 屏幕录制后重试';
      }
      await hostServer.start(
        pin: store.hostPin,
        port: store.streamPort,
      );
      await refreshLocalDirectStatus();
      notifyListeners();
      return null;
    } catch (e) {
      await refreshLocalDirectStatus();
      return e.toString().replaceFirst('Bad state: ', '');
    }
  }

  Future<void> stopHostService() async {
    await hostServer.stop();
    await refreshLocalDirectStatus();
    notifyListeners();
  }

  Future<void> updateHostSettings({int? streamPort, String? hostPin}) async {
    final wasRunning = hostServer.isRunning;
    await store.updateSettings(streamPort: streamPort, hostPin: hostPin);
    if (wasRunning) {
      await hostServer.start(pin: store.hostPin, port: store.streamPort);
    }
    await refreshLocalDirectStatus();
    notifyListeners();
  }

  Future<void> regenerateHostPin() async {
    await updateHostSettings(hostPin: DeviceStore.generatePinCode());
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    store.removeListener(_onStoreChanged);
    hostServer.dispose();
    super.dispose();
  }
}
