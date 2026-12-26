import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../core/app_config.dart';
import 'capture_backend.dart';
import 'protocol.dart';

/// HanLink 自研被控端服务器：
/// - 监听 TCP 端口（默认 45900），校验 PIN 验证码；
/// - 只在有已认证客户端在线时才抓屏，降低空闲 CPU 占用；
/// - 每个客户端采用「最新帧信箱」+ TCP flush 背压策略：慢链路自动丢中间帧而不堆积延迟；
/// - 接收主控端鼠标/键盘/画质/心跳指令并下发到本地抓屏后端执行。
class HanLinkHostServer extends ChangeNotifier {
  final HanLinkCaptureBackend backend;

  ServerSocket? _server;
  StreamSubscription<Socket>? _serverSub;
  final List<_HostClient> _clients = <_HostClient>[];

  Timer? _captureTimer;
  Timer? _fpsTimer;
  bool _running = false;
  bool _simulated = false;
  bool _capturing = false;

  int _configuredPort = HlStreamProtocol.defaultPort;
  int _boundPort = 0;
  String _pin = '';

  int quality = 60;
  int targetFps = 15;
  int currentFps = 0;
  int _fpsFrames = 0;
  int totalFramesSent = 0;
  int totalInputEvents = 0;

  String statusMessage = '未开启';
  String? lastError;

  HanLinkHostServer({HanLinkCaptureBackend? backend})
      : backend = backend ?? MethodChannelCaptureBackend();

  bool get isRunning => _running;
  bool get simulated => _simulated;
  int get configuredPort => _configuredPort;
  int get boundPort =>
      _running ? (_simulated ? _configuredPort : _boundPort) : 0;
  String get pin => _pin;

  int get activeClients =>
      _clients.where((c) => c.authenticated && !c.closed).length;

  Future<void> start({
    required String pin,
    int port = HlStreamProtocol.defaultPort,
    int initialQuality = 60,
    int initialFps = 15,
  }) async {
    if (_running) await stop();
    final cleanPin = pin.trim();
    if (cleanPin.isEmpty) {
      throw ArgumentError('本机连接验证码不能为空');
    }

    _pin = cleanPin;
    _configuredPort = port;
    quality = initialQuality.clamp(10, 98);
    targetFps = initialFps.clamp(1, 60);
    lastError = null;
    totalFramesSent = 0;
    currentFps = 0;

    if (PlatformEnv.isWeb) {
      _simulated = true;
      _running = true;
      statusMessage = '预览模式：模拟被控服务运行中';
      notifyListeners();
      return;
    }

    statusMessage = '正在启动抓屏…';
    notifyListeners();

    final captureOk = await backend.startCapture();
    if (!captureOk) {
      lastError = '抓屏初始化失败，请确认屏幕录制权限已开启';
      statusMessage = lastError!;
      notifyListeners();
      throw StateError(lastError!);
    }

    try {
      _server = await ServerSocket.bind(InternetAddress.anyIPv4, port);
    } catch (e) {
      await backend.stopCapture();
      lastError = '端口 $port 绑定失败：$e';
      statusMessage = lastError!;
      notifyListeners();
      throw StateError(lastError!);
    }

    _boundPort = _server!.port;
    _running = true;
    _simulated = false;
    statusMessage = 'HanLink 被控服务监听中';
    _serverSub = _server!.listen(
      _onClient,
      onError: (Object e) {
        lastError = '监听异常：$e';
        notifyListeners();
      },
    );

    _startCaptureTimer();
    _fpsTimer?.cancel();
    _fpsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      currentFps = _fpsFrames;
      _fpsFrames = 0;
      if (_running) notifyListeners();
    });
    notifyListeners();
  }

  void _startCaptureTimer() {
    _captureTimer?.cancel();
    final intervalMs = (1000 / targetFps.clamp(1, 60)).round();
    _captureTimer = Timer.periodic(
      Duration(milliseconds: intervalMs),
      (_) => _captureTick(),
    );
  }

  Future<void> _captureTick() async {
    if (!_running || _capturing || _simulated) return;
    final targets =
        _clients.where((c) => c.authenticated && !c.closed).toList();
    if (targets.isEmpty) return;

    _capturing = true;
    try {
      final frame = await backend.captureFrame(quality);
      if (frame == null || !_running) return;
      final encoded = HlStreamEncoder.encode(
        HlMessage.frame(frame.width, frame.height, frame.bytes),
      );
      for (final client in targets) {
        client.offerFrame(encoded);
      }
      totalFramesSent += targets.length;
      _fpsFrames++;
    } catch (e) {
      lastError = '$e';
    } finally {
      _capturing = false;
    }
  }

  void _onClient(Socket socket) {
    if (!_running) {
      socket.destroy();
      return;
    }
    try {
      socket.setOption(SocketOption.tcpNoDelay, true);
    } catch (_) {}
    final client = _HostClient(
      socket: socket,
      pinProvider: () => _pin,
      onAuthChanged: () {
        if (hasListeners) notifyListeners();
      },
      onControl: (map) => _handleControl(map),
      onClosed: (c) {
        _clients.remove(c);
        if (hasListeners) notifyListeners();
      },
    );
    _clients.add(client);
    if (hasListeners) notifyListeners();
  }

  void _handleControl(Map<String, dynamic> data) {
    final t = data['t'] as String?;
    totalInputEvents++;
    switch (t) {
      case 'move':
        backend.mouseMove(_numD(data['nx']), _numD(data['ny']));
        break;
      case 'btn':
        backend.mouseButton(_numI(data['button'], 0), data['down'] == true);
        break;
      case 'scroll':
        backend.mouseScroll(_numD(data['dx']), _numD(data['dy']));
        break;
      case 'key':
        backend.keyEvent(
          (data['key'] as String?) ?? '',
          data['down'] != false,
          ctrl: data['ctrl'] == true,
          alt: data['alt'] == true,
          shift: data['shift'] == true,
          meta: data['meta'] == true,
        );
        break;
      case 'text':
        backend.textInput((data['text'] as String?) ?? '');
        break;
      case 'quality':
        quality = _numI(data['quality'], quality).clamp(10, 95);
        if (data['fps'] != null) {
          targetFps = _numI(data['fps'], targetFps).clamp(1, 60);
          if (_running) _startCaptureTimer();
        }
        statusMessage = '画质已切换（q=$quality, fps=$targetFps）';
        if (hasListeners) notifyListeners();
        break;
      case 'ping':
        // ping 由 _HostClient 直接响应（见 _handleControlWithClient）
        break;
      default:
        break;
    }
  }

  Future<void> stop() async {
    _captureTimer?.cancel();
    _captureTimer = null;
    _fpsTimer?.cancel();
    _fpsTimer = null;
    _running = false;

    try {
      await _serverSub?.cancel();
    } catch (_) {}
    _serverSub = null;
    try {
      await _server?.close();
    } catch (_) {}
    _server = null;

    final snapshot = List<_HostClient>.from(_clients);
    _clients.clear();
    for (final c in snapshot) {
      await c.close();
    }

    if (!_simulated) {
      try {
        await backend.stopCapture();
      } catch (_) {}
    }
    _simulated = false;
    _boundPort = 0;
    currentFps = 0;
    statusMessage = '未开启';
    if (hasListeners) notifyListeners();
  }

  @override
  void dispose() {
    unawaited(stop());
    super.dispose();
  }

  static double _numD(dynamic v) => v is num ? v.toDouble() : 0.0;
  static int _numI(dynamic v, int def) => v is num ? v.toInt() : def;
}

class _HostClient {
  final Socket socket;
  final String Function() pinProvider;
  final void Function(Map<String, dynamic>) onControl;
  final void Function() onAuthChanged;
  final void Function(_HostClient) onClosed;

  final HlStreamDecoder _decoder = HlStreamDecoder();
  StreamSubscription<List<int>>? _sub;
  Timer? _authTimer;

  bool authenticated = false;
  bool closed = false;
  bool _writing = false;
  Uint8List? _pendingFrame;

  _HostClient({
    required this.socket,
    required this.pinProvider,
    required this.onControl,
    required this.onAuthChanged,
    required this.onClosed,
  }) {
    _authTimer = Timer(const Duration(seconds: 10), () {
      if (!authenticated) close();
    });
    _sub = socket.listen(
      _onData,
      onError: (_) => close(),
      onDone: () => close(),
      cancelOnError: false,
    );
  }

  void _onData(List<int> bytes) {
    List<HlMessage> msgs;
    try {
      msgs = _decoder.addChunk(bytes);
    } on FormatException {
      close();
      return;
    }
    for (final m in msgs) {
      _handleMessage(m);
      if (closed) return;
    }
  }

  void _handleMessage(HlMessage msg) {
    if (!authenticated) {
      if (msg.type != StreamMsgType.hello) return;
      Map<String, dynamic> data = <String, dynamic>{};
      try {
        data = msg.decodeJson();
      } catch (_) {
        close();
        return;
      }
      final pin = ((data['pin'] as String?) ?? '').trim();
      if (pin == pinProvider()) {
        authenticated = true;
        _authTimer?.cancel();
        sendRaw(
          HlStreamEncoder.encode(
            HlMessage.json(StreamMsgType.helloAck, <String, dynamic>{
              'ok': true,
              'message': 'connected',
            }),
          ),
        );
        onAuthChanged();
      } else {
        sendRaw(
          HlStreamEncoder.encode(
            HlMessage.json(StreamMsgType.helloAck, <String, dynamic>{
              'ok': false,
              'message': '连接验证码（PIN）不正确',
            }),
          ),
        );
        Timer(const Duration(milliseconds: 300), close);
      }
      return;
    }

    if (msg.type == StreamMsgType.bye) {
      close();
      return;
    }
    if (msg.type == StreamMsgType.control) {
      try {
        final data = msg.decodeJson();
        if (data['t'] == 'ping') {
          sendRaw(
            HlStreamEncoder.encode(
              HlMessage.json(StreamMsgType.pong, <String, dynamic>{
                'ts': data['ts'],
              }),
            ),
          );
          return;
        }
        onControl(data);
      } catch (_) {}
    }
  }

  void sendRaw(Uint8List bytes) {
    if (closed) return;
    try {
      socket.add(bytes);
    } catch (_) {
      close();
    }
  }

  /// 最新帧信箱：若上一帧仍在发送，直接替换为最新帧，避免旧帧排队造成画面越播越卡。
  void offerFrame(Uint8List encoded) {
    if (closed || !authenticated) return;
    _pendingFrame = encoded;
    if (!_writing) {
      unawaited(_drainFrames());
    }
  }

  Future<void> _drainFrames() async {
    if (_writing) return;
    _writing = true;
    try {
      while (_pendingFrame != null && !closed) {
        final next = _pendingFrame!;
        _pendingFrame = null;
        try {
          socket.add(next);
          await socket.flush();
        } catch (_) {
          close();
          break;
        }
      }
    } finally {
      _writing = false;
    }
  }

  Future<void> close() async {
    if (closed) return;
    closed = true;
    authenticated = false;
    _authTimer?.cancel();
    _pendingFrame = null;
    try {
      await _sub?.cancel();
    } catch (_) {}
    try {
      socket.destroy();
    } catch (_) {}
    onClosed(this);
    onAuthChanged();
  }
}
