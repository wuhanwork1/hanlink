import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:hanlink/stream/protocol.dart';

void main() {
  group('HLK1 protocol codec', () {
    test('single frame encode/decode roundtrip preserves bytes and dimensions',
        () {
      final raw = Uint8List.fromList(List<int>.generate(5000, (i) => i % 251));
      final msg = HlMessage.frame(1920, 1080, raw);
      final encoded = HlStreamEncoder.encode(msg);

      expect(encoded.length, HlStreamProtocol.headerLength + raw.length);
      final decoder = HlStreamDecoder();
      final decoded = decoder.addChunk(encoded);
      expect(decoded.length, 1);
      expect(decoded.first.type, StreamMsgType.frame);
      expect(decoded.first.width, 1920);
      expect(decoded.first.height, 1080);
      expect(decoded.first.payload, raw);
      expect(decoder.bufferedBytes, 0);
    });

    test(
        'fragmented delivery with 1-byte and random chunks handles split & coalesce',
        () {
      final rng = math.Random(42);
      final payloads = <Uint8List>[
        Uint8List.fromList(List<int>.generate(1, (_) => 7)),
        Uint8List.fromList(List<int>.generate(170000, (i) => (i * 7) % 256)),
        Uint8List(0),
        Uint8List.fromList(List<int>.generate(4096, (i) => (255 - i) % 256)),
      ];
      final types = <int>[
        StreamMsgType.frame,
        StreamMsgType.control,
        StreamMsgType.pong,
        StreamMsgType.helloAck
      ];
      final streamBuilder = BytesBuilder();
      for (var i = 0; i < payloads.length; i++) {
        streamBuilder.add(
          HlStreamEncoder.encode(
            HlMessage(
                type: types[i],
                payload: payloads[i],
                width: 100 + i,
                height: 200 + i),
          ),
        );
      }
      final streamBytes = streamBuilder.toBytes();

      final decoder = HlStreamDecoder();
      final got = <HlMessage>[];
      var offset = 0;
      while (offset < streamBytes.length) {
        final step =
            [1, 2, 13, 255, 4097, rng.nextInt(500) + 1][rng.nextInt(6)];
        final end = math.min(offset + step, streamBytes.length);
        got.addAll(decoder.addChunk(streamBytes.sublist(offset, end)));
        offset = end;
      }

      expect(got.length, payloads.length);
      for (var i = 0; i < payloads.length; i++) {
        expect(got[i].type, types[i]);
        expect(got[i].width, 100 + i);
        expect(got[i].height, 200 + i);
        expect(got[i].payload, payloads[i]);
      }
      expect(decoder.bufferedBytes, 0);
    });

    test('JSON helper roundtrips unicode content', () {
      final msg = HlMessage.json(StreamMsgType.control,
          <String, dynamic>{'t': 'text', 'text': '你好 HanLink ✨'});
      final decoded = HlStreamDecoder().addChunk(HlStreamEncoder.encode(msg));
      expect(decoded.first.decodeJson()['text'], '你好 HanLink ✨');
    });

    test(
        'corrupt magic, version and oversized payload length throw FormatException',
        () {
      final good = HlStreamEncoder.encode(HlMessage.json(
          StreamMsgType.hello, <String, dynamic>{'pin': '123456'}));
      final badMagic = Uint8List.fromList(good)..[0] = 0x00;
      expect(() => HlStreamDecoder().addChunk(badMagic), throwsFormatException);

      final badVer = Uint8List.fromList(good)..[4] = 99;
      expect(() => HlStreamDecoder().addChunk(badVer), throwsFormatException);

      final tooBig = Uint8List.fromList(good);
      ByteData.view(tooBig.buffer)
          .setUint32(12, HlStreamProtocol.maxPayloadBytes + 1, Endian.big);
      expect(() => HlStreamDecoder().addChunk(tooBig), throwsFormatException);
    });

    test('decoder survives incremental 1-byte chunks on magic boundary', () {
      final msg = HlMessage.json(
          StreamMsgType.hello, <String, dynamic>{'pin': '654321'});
      final bytes = HlStreamEncoder.encode(msg);
      final decoder = HlStreamDecoder();
      HlMessage? result;
      for (final b in bytes) {
        final out = decoder.addChunk(<int>[b]);
        if (out.isNotEmpty) result = out.single;
      }
      expect(result, isNotNull);
      expect(result!.decodeJson()['pin'], '654321');
    });
  });
}
