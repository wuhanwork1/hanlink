import 'dart:async';
import 'dart:io';

import 'protocol.dart';

class StreamClientException implements Exception {
  final String message;
  const StreamClientException(this.message);

  @override
  String toString() => message;
}

/// HanLink 自研直连主控客户端：连接被控端、完成 PIN 握手、接收画面帧并发送控制指令。
class StreamClient {
  final StreamController<HlMessage> _incoming =
      StreamController<HlMessage>.broadcast();

  final HlStreamDecoder _decoder = HlStreamDecoder();
  Socket? _socket;
  StreamSubscription<List<int>>? _sub;
  Completer<void>? _handshakeCompleter;
  bool _closed = true;

  String _host = '';
  int _port = 0;
  int rttMs = -1;
  int frameCount = 0;

  String get host => _host;
  int get port => _port;
  bool get isClosed => _closed;
  Stream<HlMessage> get messages => _incoming.stream;

  Future<void> connect({
    required String host,
    required int port,
    required String pin,
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (Platform.isAndroid ||
        Platform.isWindows ||
        Platform.isLinux ||
        Platform.isMacOS) {
      // 支持原生 TCP；若平台不支持会由上方 Socket.connect 抛错被捕获。
    }
    await close();
    _closed = false;
    _host = host;
    _port = port;

    final completer = Completer<void>();
    _handshakeCompleter = completer;

    try {
      final socket = await Socket.connect(host, port, timeout: timeout);
      if (_closed) {
        socket.destroy();
        throw const StreamClientException('连接已取消');
      }
      _socket = socket;
      try {
        socket.setOption(SocketOption.tcpNoDelay, true);
      } catch (_) {}

      _sub = socket.listen(
        _onData,
        onError: (Object e) {
          _failHandshake('连接中断：$e');
          unawaited(close());
        },
        onDone: () {
          _failHandshake('连接已被对方关闭');
          unawaited(close());
        },
        cancelOnError: false,
      );

      _sendRaw(
        HlMessage.json(StreamMsgType.hello, <String, dynamic>{
          'pin': pin,
          'version': HlStreamProtocol.version,
          'client': 'hanlink',
        }),
      );

      await completer.future.timeout(
        timeout,
        onTimeout: () =>
            throw const StreamClientException('连接超时：请确认对方已开启 HanLink 本机被控服务'),
      );
    } catch (e) {
      await close();
      if (e is StreamClientException) rethrow;
      final msg = e.toString();
      if (msg.contains('Connection refused') || msg.contains('10061')) {
        throw const StreamClientException(
            '对方直连端口未开启：请让对方在「远程协助」开启 HanLink 本机被控');
      }
      throw StreamClientException('无法连接到 $host:$port（$e）');
    }
  }

  void _failHandshake(String message) {
    final c = _handshakeCompleter;
    if (c != null && !c.isCompleted) {
      c.completeError(StreamClientException(message));
    }
  }

  void _onData(List<int> bytes) {
    List<HlMessage> msgs;
    try {
      msgs = _decoder.addChunk(bytes);
    } on FormatException catch (e) {
      _failHandshake('协议解析异常：${e.message}');
      unawaited(close());
      return;
    }

    for (final msg in msgs) {
      final handshake = _handshakeCompleter;
      if (handshake != null && !handshake.isCompleted) {
        if (msg.type == StreamMsgType.helloAck) {
          Map<String, dynamic> data = <String, dynamic>{};
          try {
            data = msg.decodeJson();
          } catch (_) {}
          if (data['ok'] == true) {
            handshake.complete();
          } else {
            final m = (data['message'] as String?) ?? '连接被拒绝';
            handshake.completeError(StreamClientException(m));
            unawaited(close());
            return;
          }
        }
        continue;
      }

      if (msg.type == StreamMsgType.pong) {
        try {
          final ts = (msg.decodeJson()['ts'] as num).toInt();
          rttMs = DateTime.now().millisecondsSinceEpoch - ts;
        } catch (_) {}
        continue;
      }
      if (msg.type == StreamMsgType.frame) {
        frameCount++;
        if (!_incoming.isClosed) _incoming.add(msg);
      } else if (msg.type == StreamMsgType.bye) {
        unawaited(close());
        return;
      } else {
        if (!_incoming.isClosed) _incoming.add(msg);
      }
    }
  }

  void _sendRaw(HlMessage message) {
    final socket = _socket;
    if (socket == null || _closed) return;
    try {
      socket.add(HlStreamEncoder.encode(message));
    } catch (_) {
      unawaited(close());
    }
  }

  void sendControl(Map<String, dynamic> data) {
    _sendRaw(HlMessage.json(StreamMsgType.control, data));
  }

  void sendPing() {
    sendControl(<String, dynamic>{
      't': 'ping',
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
  }

  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final socket = _socket;
    _socket = null;
    try {
      if (socket != null) {
        socket.add(HlStreamEncoder.encode(HlMessage.json(
            StreamMsgType.bye, <String, dynamic>{'reason': 'bye'})));
      }
    } catch (_) {}
    try {
      await socket?.flush().timeout(const Duration(milliseconds: 200));
    } catch (_) {}
    try {
      await _sub?.cancel();
    } catch (_) {}
    _sub = null;
    try {
      socket?.destroy();
    } catch (_) {}
    if (!_incoming.isClosed) {
      await _incoming.close();
    }
  }
}
