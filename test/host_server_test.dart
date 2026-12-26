import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hanlink/stream/capture_backend.dart';
import 'package:hanlink/stream/host_server.dart';
import 'package:hanlink/stream/protocol.dart';
import 'package:hanlink/stream/stream_client.dart';

// 1x1 red PNG（标准固定字节，无需 Canvas，回环测试零开销解码）
final Uint8List _tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO7Z0ioAAAAASUVORK5CYII=',
);

class _FakeCaptureBackend implements HanLinkCaptureBackend {
  bool started = false;
  final List<List<double>> moves = <List<double>>[];
  final List<String> texts = <String>[];
  final List<Map<String, dynamic>> buttons = <Map<String, dynamic>>[];
  int qualitySeen = -1;

  @override
  Future<bool> startCapture() async {
    started = true;
    return true;
  }

  @override
  Future<bool> stopCapture() async {
    started = false;
    return true;
  }

  @override
  Future<CapturedFrame?> captureFrame(int quality) async {
    qualitySeen = quality;
    return CapturedFrame(width: 1, height: 1, bytes: _tinyPng);
  }

  @override
  Future<bool> mouseMove(double nx, double ny) async {
    moves.add(<double>[nx, ny]);
    return true;
  }

  @override
  Future<bool> textInput(String text) async {
    texts.add(text);
    return true;
  }

  @override
  Future<bool> mouseButton(int button, bool down) async {
    buttons.add(<String, dynamic>{'button': button, 'down': down});
    return true;
  }

  @override
  Future<bool> isCaptureSupported() async => true;

  @override
  Future<Map<String, dynamic>> requestScreenPermission() async =>
      <String, dynamic>{'granted': true};

  @override
  Future<bool> keyEvent(String key, bool down,
          {bool ctrl = false,
          bool alt = false,
          bool shift = false,
          bool meta = false}) async =>
      true;

  @override
  Future<bool> mouseScroll(double dx, double dy) async => true;

  @override
  Future<bool> openAccessibilitySettings() async => true;

  @override
  Future<bool> openScreenSettings() async => true;

  @override
  Future<bool> isAccessibilityEnabled() async => true;
}

Future<void> _waitUntil(bool Function() cond,
    {Duration timeout = const Duration(seconds: 5)}) async {
  final deadline = DateTime.now().add(timeout);
  while (!cond()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Condition not met within $timeout');
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
  }
}

void main() {
  group('HanLink real TCP loopback (host server <-> stream client)', () {
    test(
        'PIN auth rejects wrong pin, accepts right pin, streams frames & dispatches inputs',
        () async {
      final backend = _FakeCaptureBackend();
      final host = HanLinkHostServer(backend: backend);
      addTearDown(() async {
        await host.stop();
        host.dispose();
      });

      await host.start(
          pin: '654321', port: 0, initialQuality: 55, initialFps: 30);
      expect(host.isRunning, isTrue);
      expect(host.boundPort, greaterThan(0));

      // 1. Wrong PIN rejected
      final badClient = StreamClient();
      await expectLater(
        badClient.connect(
            host: '127.0.0.1',
            port: host.boundPort,
            pin: '000000',
            timeout: const Duration(seconds: 4)),
        throwsA(isA<StreamClientException>()),
      );
      await _waitUntil(() => host.activeClients == 0);

      // 2. Right PIN accepted
      final client = StreamClient();
      addTearDown(() => client.close());
      final receivedFrames = <HlMessage>[];
      final sub = client.messages.listen((m) {
        if (m.type == StreamMsgType.frame) receivedFrames.add(m);
      });
      addTearDown(() => sub.cancel());

      await client.connect(
          host: '127.0.0.1',
          port: host.boundPort,
          pin: '654321',
          timeout: const Duration(seconds: 4));
      await _waitUntil(() => host.activeClients == 1);
      expect(backend.started, isTrue);

      // 3. Frames flow over real TCP
      await _waitUntil(() => receivedFrames.isNotEmpty);
      expect(receivedFrames.first.payload, _tinyPng);

      // 4. Input events reach host backend
      client
          .sendControl(<String, dynamic>{'t': 'move', 'nx': 0.25, 'ny': 0.75});
      client.sendControl(<String, dynamic>{'t': 'text', 'text': '你好HanLink'});
      client.sendControl(
          <String, dynamic>{'t': 'btn', 'button': 0, 'down': false});
      await _waitUntil(() =>
          backend.moves.isNotEmpty &&
          backend.texts.isNotEmpty &&
          backend.buttons.isNotEmpty);
      expect(backend.moves.last, <double>[0.25, 0.75]);
      expect(backend.texts.last, '你好HanLink');

      // 5. Ping / RTT measurement
      client.sendPing();
      await _waitUntil(() => client.rttMs >= 0);

      // 6. Dynamic quality change
      client.sendControl(
          <String, dynamic>{'t': 'quality', 'quality': 82, 'fps': 20});
      await _waitUntil(() => host.quality == 82 && host.targetFps == 20);

      // 7. Clean disconnect releases client slot
      await client.close();
      await _waitUntil(() => host.activeClients == 0);

      await host.stop();
      expect(host.isRunning, isFalse);
      expect(backend.started, isFalse);
    });
  });
}
