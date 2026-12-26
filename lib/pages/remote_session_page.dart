import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/app_config.dart';
import '../core/hanlink_window.dart';
import '../core/theme.dart';
import '../stream/capture_backend.dart';
import '../stream/fit_math.dart';
import '../stream/key_mapping.dart';
import '../stream/protocol.dart';
import '../stream/stream_client.dart';

/// HanLink 自研内嵌远程桌面会话页。
///
/// 画面完全在 HanLink 自己的窗口里通过 Flutter 引擎解码并用自绘 Canvas 显示，
/// 不调用、不弹出任何第三方远控窗口。默认缩放模式为「适应窗口」（等比居中完整显示）。
class RemoteSessionPage extends StatefulWidget {
  final String host;
  final int port;
  final String pin;
  final String title;

  /// 可注入演示后端（测试/预览），不传则在演示模式自动创建。
  final HanLinkCaptureBackend? demoBackend;
  final StreamClient? client;
  final void Function({
    required bool success,
    required String message,
    required String pin,
  })? onAttemptResult;

  const RemoteSessionPage({
    super.key,
    required this.host,
    required this.port,
    required this.pin,
    required this.title,
    this.demoBackend,
    this.client,
    this.onAttemptResult,
  });

  @override
  State<RemoteSessionPage> createState() => _RemoteSessionPageState();
}

class _RemoteSessionPageState extends State<RemoteSessionPage> {
  StreamClient? _client;
  StreamSubscription<HlMessage>? _clientSub;
  HanLinkCaptureBackend? _demoBackend;
  Timer? _demoTimer;
  bool _demoBusy = false;

  final FocusNode _focusNode = FocusNode(debugLabel: 'RemoteSessionFocus');
  final Set<String> _downWireKeys = <String>{};
  final Map<int, int> _activePointers = <int, int>{};
  int _lastMoveSentMs = 0;

  bool _connecting = true;
  bool _connected = false;
  String _stageText = '准备连接…';
  String? _errorMessage;

  ui.Image? _image;
  Uint8List? _queuedBytes;
  bool _decoding = false;
  double _maxDecodeWidth = 1920;

  RemoteFitMode _fitMode = RemoteFitMode.fit;
  Offset _panOffset = Offset.zero;
  int _quality = 65;
  int _targetFps = 15;

  int _decodedFramesWindow = 0;
  int _fps = 0;
  int _rttMs = -1;
  Timer? _metricsTimer;
  late final TextEditingController _retryPinCtrl;
  bool _showPinField = false;
  bool _loggedSuccessForSession = false;

  @override
  void initState() {
    super.initState();
    _retryPinCtrl = TextEditingController(text: widget.pin);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _connect(pinOverride: widget.pin);
    });
  }

  @override
  void dispose() {
    _metricsTimer?.cancel();
    _demoTimer?.cancel();
    _clientSub?.cancel();
    _client?.close();
    _focusNode.dispose();
    _retryPinCtrl.dispose();
    final img = _image;
    _image = null;
    img?.dispose();
    super.dispose();
  }

  Future<void> _connect({required String pinOverride}) async {
    _metricsTimer?.cancel();
    _demoTimer?.cancel();
    _demoTimer = null;
    await _clientSub?.cancel();
    _clientSub = null;
    final oldClient = _client;
    _client = null;
    await oldClient?.close();

    final oldImg = _image;
    _image = null;
    _queuedBytes = null;
    oldImg?.dispose();

    setState(() {
      _connecting = true;
      _connected = false;
      _errorMessage = null;
      _stageText = '正在连接 ${widget.host}:${widget.port}…';
    });

    if (PlatformEnv.useMockBackend) {
      // 演示/测试环境：用自研演示桌面源跑完全相同的渲染与输入管线。
      await Future<void>.delayed(
        Duration(milliseconds: PlatformEnv.isFlutterTest ? 30 : 350),
      );
      if (!mounted) return;
      _demoBackend = widget.demoBackend ??
          DemoCaptureBackend(
            demoSize: PlatformEnv.isFlutterTest
                ? const Size(480, 270)
                : const Size(960, 540),
          );
      setState(() {
        _connecting = false;
        _connected = true;
        _stageText = '自研内嵌画面已连接';
        _rttMs = 1;
      });
      _loggedSuccessForSession = true;
      widget.onAttemptResult?.call(
        success: true,
        message: '已连接自研内嵌桌面（预览演示）',
        pin: pinOverride,
      );
      if (!PlatformEnv.isFlutterTest) {
        _demoTimer = Timer.periodic(const Duration(milliseconds: 66), (_) {
          _tickDemo();
        });
        _startMetricsTimer();
        _tickDemo();
      }
      return;
    }

    final client = widget.client ?? StreamClient();
    _client = client;
    _clientSub = client.messages.listen(
      (msg) {
        if (!mounted) return;
        if (msg.type == StreamMsgType.frame) {
          _enqueueFrame(msg.payload);
        }
      },
      onError: (_) {},
    );

    try {
      await client.connect(
        host: widget.host,
        port: widget.port,
        pin: pinOverride,
        timeout: const Duration(seconds: 8),
      );
      if (!mounted) return;
      setState(() {
        _connecting = false;
        _stageText = '已握手成功，正在接收画面…';
        _showPinField = false;
      });
      if (!_loggedSuccessForSession) {
        _loggedSuccessForSession = true;
        widget.onAttemptResult?.call(
          success: true,
          message: '已连接 HanLink 自研内嵌桌面',
          pin: pinOverride,
        );
      }
      _startMetricsTimer();
    } catch (e) {
      if (!mounted) return;
      widget.onAttemptResult?.call(
        success: false,
        message: e.toString(),
        pin: pinOverride,
      );
      setState(() {
        _connecting = false;
        _connected = false;
        _errorMessage = e.toString();
        _showPinField = _errorMessage!.contains('验证码');
      });
    }
  }

  Future<void> _tickDemo() async {
    final backend = _demoBackend;
    if (backend == null || _demoBusy || !mounted) return;
    _demoBusy = true;
    try {
      final frame = await backend.captureFrame(_quality);
      if (frame != null && mounted) {
        _enqueueFrame(frame.bytes);
      }
    } catch (_) {
    } finally {
      _demoBusy = false;
    }
  }

  void _startMetricsTimer() {
    _metricsTimer?.cancel();
    _metricsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      if (_client != null) {
        _client!.sendPing();
        _rttMs = _client!.rttMs;
      }
      setState(() {
        _fps = _decodedFramesWindow;
        _decodedFramesWindow = 0;
      });
    });
  }

  void _enqueueFrame(Uint8List bytes) {
    _queuedBytes = bytes;
    if (!_decoding) {
      unawaited(_pumpDecode());
    }
  }

  Future<void> _pumpDecode() async {
    if (_decoding) return;
    _decoding = true;
    try {
      while (_queuedBytes != null && mounted) {
        final bytes = _queuedBytes!;
        _queuedBytes = null;
        final targetW = _maxDecodeWidth.round().clamp(160, 7680);
        final codec = await ui.instantiateImageCodec(
          bytes,
          targetWidth: targetW > 320 ? targetW : null,
        );
        final frame = await codec.getNextFrame();
        codec.dispose();
        final next = frame.image;
        if (!mounted) {
          next.dispose();
          break;
        }
        final prev = _image;
        setState(() {
          _image = next;
          _connected = true;
          _connecting = false;
          _decodedFramesWindow++;
        });
        if (prev != null) {
          // 延迟回收旧纹理，确保 GPU 上一帧光栅化已完成。
          Future<void>.delayed(const Duration(milliseconds: 200), prev.dispose);
        }
      }
    } catch (_) {
    } finally {
      _decoding = false;
    }
  }

  // ---------------- 输入转发 ----------------

  void _sendControlOrDemo(
    Map<String, dynamic> data, {
    required Future<void> Function(HanLinkCaptureBackend backend) demoRun,
  }) {
    if (!mounted || !_connected) return;
    final client = _client;
    if (client != null && !PlatformEnv.useMockBackend) {
      client.sendControl(data);
    } else {
      final backend = _demoBackend;
      if (backend != null) {
        unawaited(demoRun(backend));
        if (PlatformEnv.isFlutterTest) {
          unawaited(Future<void>.delayed(Duration.zero, _tickDemo));
        }
      }
    }
  }

  void _sendMove(Offset local, Size viewport) {
    final src = _sourceSize;
    if (src == Size.zero) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastMoveSentMs < 16) return;
    _lastMoveSentMs = now;
    final norm = RemoteFitMath.toNormalized(
      local,
      src,
      viewport,
      mode: _fitMode,
      panOffset: _panOffset,
    );
    if (norm == null) return;
    final nx = norm.dx, ny = norm.dy;
    _sendControlOrDemo(
      <String, dynamic>{'t': 'move', 'nx': nx, 'ny': ny},
      demoRun: (b) async => b.mouseMove(nx, ny),
    );
  }

  void _sendButton(int button, bool down, {Offset? local, Size? viewport}) {
    if (local != null && viewport != null) {
      final src = _sourceSize;
      if (src != Size.zero) {
        final norm = RemoteFitMath.toNormalized(
          local,
          src,
          viewport,
          mode: _fitMode,
          panOffset: _panOffset,
        );
        if (norm == null) return;
        final nx = norm.dx, ny = norm.dy;
        _sendControlOrDemo(
          <String, dynamic>{'t': 'move', 'nx': nx, 'ny': ny},
          demoRun: (b) async => b.mouseMove(nx, ny),
        );
      }
    }
    _sendControlOrDemo(
      <String, dynamic>{'t': 'btn', 'button': button, 'down': down},
      demoRun: (b) async => b.mouseButton(button, down),
    );
  }

  void _sendScroll(double dx, double dy) {
    final ddx = dx / 120.0;
    final ddy = dy / 120.0;
    _sendControlOrDemo(
      <String, dynamic>{'t': 'scroll', 'dx': ddx, 'dy': ddy},
      demoRun: (b) async => b.mouseScroll(ddx, ddy),
    );
  }

  KeyEventResult _onKeyEvent(FocusNode node, KeyEvent event) {
    if (!_connected) return KeyEventResult.ignored;
    final isDown = event is KeyDownEvent || event is KeyRepeatEvent;
    final isUp = event is KeyUpEvent;
    final key = event.logicalKey;
    final wire = StreamKeyMapper.toWireKey(key);
    if (wire == null) return KeyEventResult.ignored;

    final ctrl = HardwareKeyboard.instance.isControlPressed;
    final alt = HardwareKeyboard.instance.isAltPressed;
    final meta = HardwareKeyboard.instance.isMetaPressed;

    // 普通字符且无修饰键：走 Unicode 文本输入（支持中文输入法与多语言）
    final ch = event.character;
    if (isDown &&
        event is! KeyRepeatEvent &&
        ch != null &&
        ch.isNotEmpty &&
        !ctrl &&
        !meta &&
        !alt) {
      if (wire != 'Backspace' &&
          wire != 'Enter' &&
          wire != 'Tab' &&
          wire != 'Escape') {
        _sendControlOrDemo(
          <String, dynamic>{'t': 'text', 'text': ch},
          demoRun: (b) async => b.textInput(ch),
        );
        return KeyEventResult.handled;
      }
    }

    if (isUp) {
      if (_downWireKeys.remove(wire)) {
        _sendControlOrDemo(
          <String, dynamic>{
            't': 'key',
            'key': wire,
            'down': false,
            'ctrl': ctrl,
            'alt': alt,
            'shift': false,
            'meta': meta,
          },
          demoRun: (b) async => b.keyEvent(wire, false),
        );
        return KeyEventResult.handled;
      }
      return KeyEventResult.handled;
    }

    if (isDown) {
      if (event is KeyDownEvent) _downWireKeys.add(wire);
      _sendControlOrDemo(
        <String, dynamic>{
          't': 'key',
          'key': wire,
          'down': true,
          'ctrl': ctrl,
          'alt': alt,
          'shift': false,
          'meta': meta,
        },
        demoRun: (b) async =>
            b.keyEvent(wire, true, ctrl: ctrl, alt: alt, meta: meta),
      );
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _sendSpecialKey(String key) {
    _sendControlOrDemo(
      <String, dynamic>{'t': 'key', 'key': key, 'down': true},
      demoRun: (b) async => b.keyEvent(key, true),
    );
    Future<void>.delayed(const Duration(milliseconds: 50), () {
      if (!mounted) return;
      _sendControlOrDemo(
        <String, dynamic>{'t': 'key', 'key': key, 'down': false},
        demoRun: (b) async => b.keyEvent(key, false),
      );
    });
  }

  Future<void> _openTextInputDialog() async {
    final ctrl = TextEditingController();
    final text = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('发送文本到远端'),
        content: SizedBox(
          width: 420,
          child: TextField(
            controller: ctrl,
            autofocus: true,
            maxLines: 4,
            decoration: const InputDecoration(
              hintText: '输入中文、英文或命令文本，将直接输入到远端当前输入框…',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(ctrl.text),
            child: const Text('发送'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    final t = text?.trim() ?? '';
    if (t.isEmpty || !mounted) return;
    _sendControlOrDemo(
      <String, dynamic>{'t': 'text', 'text': t},
      demoRun: (b) async => b.textInput(t),
    );
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('文本已通过 HanLink 通道发送到远端')),
    );
  }

  void _changeQuality(String preset) {
    setState(() {
      switch (preset) {
        case 'fast':
          _quality = 40;
          _targetFps = 22;
          break;
        case 'hd':
          _quality = 85;
          _targetFps = 12;
          break;
        default:
          _quality = 65;
          _targetFps = 15;
      }
    });
    _sendControlOrDemo(
      <String, dynamic>{'t': 'quality', 'quality': _quality, 'fps': _targetFps},
      demoRun: (b) async => true,
    );
  }

  String get _qualityLabel {
    if (_quality <= 45) return '流畅';
    if (_quality >= 80) return '高清';
    return '均衡';
  }

  Size get _sourceSize => _image == null
      ? Size.zero
      : Size(_image!.width.toDouble(), _image!.height.toDouble());

  @override
  Widget build(BuildContext context) {
    final p = AppPalette.of(context);

    return Scaffold(
      backgroundColor: const Color(0xFF0B1220),
      body: Column(
        children: <Widget>[
          _buildTopBar(context, p),
          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final viewport =
                    Size(constraints.maxWidth, constraints.maxHeight);
                final dpr = MediaQuery.devicePixelRatioOf(context);
                _maxDecodeWidth = (viewport.width * dpr).clamp(400, 3840);
                final image = _image;
                return Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerHover: (e) => _sendMove(e.localPosition, viewport),
                  onPointerMove: (e) => _sendMove(e.localPosition, viewport),
                  onPointerDown: (e) {
                    _focusNode.requestFocus();
                    if (e.kind == PointerDeviceKind.touch) {
                      _sendButton(0, true,
                          local: e.localPosition, viewport: viewport);
                      _activePointers[e.pointer] = 0;
                    } else {
                      final btn = (e.buttons & kSecondaryButton) != 0
                          ? 1
                          : ((e.buttons & kTertiaryButton) != 0 ? 2 : 0);
                      _activePointers[e.pointer] = btn;
                      _sendButton(btn, true,
                          local: e.localPosition, viewport: viewport);
                    }
                  },
                  onPointerUp: (e) {
                    final btn = _activePointers.remove(e.pointer) ?? 0;
                    _sendButton(btn, false,
                        local: e.localPosition, viewport: viewport);
                  },
                  onPointerSignal: (e) {
                    if (e is PointerScrollEvent) {
                      _sendScroll(e.scrollDelta.dx, e.scrollDelta.dy);
                    }
                  },
                  child: Focus(
                    focusNode: _focusNode,
                    autofocus: true,
                    onKeyEvent: _onKeyEvent,
                    child: Stack(
                      fit: StackFit.expand,
                      children: <Widget>[
                        if (image != null)
                          CustomPaint(
                            painter: _RemoteFramePainter(
                              image: image,
                              mode: _fitMode,
                              panOffset: _panOffset,
                            ),
                            isComplex: true,
                            willChange: true,
                          )
                        else if (PlatformEnv.isFlutterTest &&
                            _connected &&
                            _errorMessage == null)
                          CustomPaint(
                            painter: const _TestFramePainter(),
                            isComplex: false,
                            willChange: false,
                          ),
                        if (_connecting ||
                            (image == null &&
                                !_connected &&
                                _errorMessage == null))
                          Center(child: _buildConnectingCard(p)),
                        if (_errorMessage != null)
                          Center(child: _buildErrorCard(context, p)),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          _buildBottomStatusBar(p),
        ],
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, AppPalette p) {
    final surface = p.surface;
    return Material(
      color: surface,
      child: Container(
        height: 54,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: p.border)),
        ),
        child: LayoutBuilder(
          builder: (context, box) {
            final compact = box.maxWidth < 760;
            return Row(
              children: <Widget>[
                IconButton(
                  tooltip: '退出远控',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: Icon(Icons.arrow_back_rounded, color: p.textMain),
                ),
                Flexible(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        widget.title.isEmpty ? widget.host : widget.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: p.textMain,
                        ),
                      ),
                      if (!compact)
                        Text(
                          '${widget.host}:${widget.port} · HanLink 自研直连',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 10.5, color: p.textSub),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                if (box.maxWidth >= 440) _buildStatusChip(p, compact),
                const Spacer(),
                _buildZoomMenu(p, compact),
                _buildQualityMenu(p, compact),
                IconButton(
                  tooltip: '发送文本到远端',
                  onPressed: _connected ? _openTextInputDialog : null,
                  icon: Icon(Icons.keyboard_alt_outlined,
                      size: 20, color: p.textMain),
                ),
                if (!compact) ...<Widget>[
                  TextButton(
                    onPressed:
                        _connected ? () => _sendSpecialKey('Escape') : null,
                    child: const Text('Esc', style: TextStyle(fontSize: 12)),
                  ),
                  IconButton(
                    tooltip: '全屏切换',
                    onPressed: () => HanLinkWindow.toggleFullScreen(),
                    icon: Icon(Icons.fullscreen_rounded,
                        size: 22, color: p.textMain),
                  ),
                ] else
                  PopupMenuButton<String>(
                    tooltip: '更多快捷键',
                    icon: Icon(Icons.more_horiz, color: p.textMain),
                    onSelected: _sendSpecialKey,
                    itemBuilder: (_) => const <PopupMenuEntry<String>>[
                      PopupMenuItem(value: 'Escape', child: Text('发送 Esc')),
                      PopupMenuItem(value: 'Enter', child: Text('发送回车')),
                      PopupMenuItem(value: 'Backspace', child: Text('发送退格')),
                      PopupMenuItem(value: 'Tab', child: Text('发送 Tab')),
                    ],
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildStatusChip(AppPalette p, bool compact) {
    final active = _connected && _errorMessage == null;
    final text = _connecting
        ? '连接中'
        : (active
            ? (_rttMs >= 0 ? '${_fps}fps · ${_rttMs}ms' : '${_fps}fps')
            : '未连接');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: active ? p.greenSoft : p.primarySoft,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Icon(
            Icons.bolt_rounded,
            size: 13,
            color: active ? AppColors.green : p.primary,
          ),
          const SizedBox(width: 3),
          Text(
            text,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: active ? AppColors.green : p.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildZoomMenu(AppPalette p, bool compact) {
    return PopupMenuButton<RemoteFitMode>(
      tooltip: '缩放模式：${_fitMode.label}',
      onSelected: (mode) {
        setState(() {
          _fitMode = mode;
          _panOffset = Offset.zero;
        });
      },
      itemBuilder: (_) => <PopupMenuEntry<RemoteFitMode>>[
        for (final m in RemoteFitMode.values)
          PopupMenuItem<RemoteFitMode>(
            value: m,
            child: Row(
              children: <Widget>[
                Icon(
                  m == _fitMode
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                  size: 17,
                  color: m == _fitMode ? p.primary : p.textMuted,
                ),
                const SizedBox(width: 8),
                Text(m.label),
              ],
            ),
          ),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.fit_screen_rounded, size: 20, color: p.primary),
            if (!compact) ...<Widget>[
              const SizedBox(width: 4),
              Text(
                _fitMode.label,
                style: TextStyle(
                    fontSize: 12.5,
                    color: p.primary,
                    fontWeight: FontWeight.w600),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildQualityMenu(AppPalette p, bool compact) {
    return PopupMenuButton<String>(
      tooltip: '画质：$_qualityLabel',
      onSelected: _changeQuality,
      itemBuilder: (_) => const <PopupMenuEntry<String>>[
        PopupMenuItem(value: 'fast', child: Text('流畅（低占用高帧率）')),
        PopupMenuItem(value: 'balanced', child: Text('均衡（推荐）')),
        PopupMenuItem(value: 'hd', child: Text('高清（清晰文字优先）')),
      ],
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.high_quality_rounded, size: 20, color: p.textMain),
            if (!compact) ...<Widget>[
              const SizedBox(width: 4),
              Text(
                _qualityLabel,
                style: TextStyle(fontSize: 12.5, color: p.textMain),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildConnectingCard(AppPalette p) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xE6162236),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF263655)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          if (PlatformEnv.isFlutterTest)
            const Icon(Icons.sync_rounded, color: Color(0xFF60A5FA), size: 32)
          else
            const SizedBox(
              width: 32,
              height: 32,
              child: CircularProgressIndicator(
                  strokeWidth: 3, color: Color(0xFF60A5FA)),
            ),
          const SizedBox(height: 16),
          Text(
            _stageText,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white, fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 6),
          const Text(
            'HanLink 自研直连通道（内嵌渲染，不经第三方窗口）',
            style: TextStyle(color: Color(0xFF94A3B8), fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorCard(BuildContext context, AppPalette p) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Container(
        constraints: const BoxConstraints(maxWidth: 480),
        padding: const EdgeInsets.all(22),
        decoration: BoxDecoration(
          color: p.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: p.border),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                const Icon(Icons.error_outline_rounded,
                    color: AppColors.amber, size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '连接未成功',
                    style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: p.textMain),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              _errorMessage ?? '',
              style: TextStyle(fontSize: 13, color: p.textSub, height: 1.45),
            ),
            const SizedBox(height: 10),
            Text(
              '提示：请确认对方设备已安装并打开 HanLink，在「远程协助」页开启本机被控服务，并核对端口与验证码。',
              style: TextStyle(fontSize: 11.5, color: p.textMuted, height: 1.4),
            ),
            if (_showPinField) ...<Widget>[
              const SizedBox(height: 12),
              TextField(
                controller: _retryPinCtrl,
                decoration: const InputDecoration(
                  labelText: '对方本机连接验证码（PIN）',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
            ],
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.icon(
                  onPressed: () =>
                      _connect(pinOverride: _retryPinCtrl.text.trim()),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: const Text('重新连接'),
                ),
                OutlinedButton(
                  onPressed: () => Navigator.of(context).maybePop(),
                  child: const Text('返回'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBottomStatusBar(AppPalette p) {
    final image = _image;
    final resText = image != null ? '${image.width}×${image.height}' : '—';
    return Container(
      height: 26,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      color: const Color(0xFF111A2B),
      child: Row(
        children: <Widget>[
          Expanded(
            child: Text(
              'HanLink 自研内嵌引擎 · 分辨率 $resText · ${_fitMode.label} · 画质 $_qualityLabel',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
            ),
          ),
          Text(
            '端口 ${widget.port}',
            style: const TextStyle(fontSize: 11, color: Color(0xFF64748B)),
          ),
        ],
      ),
    );
  }
}

class _RemoteFramePainter extends CustomPainter {
  final ui.Image image;
  final RemoteFitMode mode;
  final Offset panOffset;

  _RemoteFramePainter({
    required this.image,
    required this.mode,
    required this.panOffset,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final src = Size(image.width.toDouble(), image.height.toDouble());
    final dst =
        RemoteFitMath.contentRect(src, size, mode: mode, panOffset: panOffset);
    if (dst.width <= 0 || dst.height <= 0) return;
    final paint = Paint()
      ..filterQuality = FilterQuality.medium
      ..isAntiAlias = true;
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, src.width, src.height),
      dst,
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _RemoteFramePainter oldDelegate) {
    return oldDelegate.image != image ||
        oldDelegate.mode != mode ||
        oldDelegate.panOffset != panOffset;
  }
}

class _TestFramePainter extends CustomPainter {
  const _TestFramePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..shader = ui.Gradient.linear(
        Offset.zero,
        Offset(size.width, size.height),
        const <Color>[Color(0xFF1E3A8A), Color(0xFF2563EB)],
      );
    canvas.drawRect(Offset.zero & size, paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(size.width / 2, size.height / 2),
          width: size.width * 0.6,
          height: size.height * 0.55,
        ),
        const Radius.circular(14),
      ),
      Paint()..color = const Color(0xFFF8FAFC),
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
