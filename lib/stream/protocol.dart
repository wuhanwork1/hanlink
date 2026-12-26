import 'dart:convert';
import 'dart:typed_data';

/// HanLink 自研直连流协议常量与编解码器（HLK1）。
///
/// 不依赖任何第三方远控软件或协议；帧头固定 16 字节（大端）：
/// - 0..3: Magic `0x48 0x4C 0x4B 0x31` ("HLK1")
/// - 4: 协议版本（当前 1）
/// - 5: 消息类型（见 [StreamMsgType]）
/// - 6..7: 标志位 flags（预留，0 表示普通帧）
/// - 8..9: 图像宽度 width（非画面消息为 0）
/// - 10..11: 图像高度 height（非画面消息为 0）
/// - 12..15: payload 字节数（0 ~ 64MB）
/// 紧随其后的 `payloadLength` 字节为负载内容。
class StreamMsgType {
  static const int hello = 1;
  static const int helloAck = 2;
  static const int frame = 3;
  static const int control = 4;
  static const int pong = 5;
  static const int bye = 6;
}

class HlStreamProtocol {
  static const int magic = 0x484C4B31; // "HLK1"
  static const int version = 1;
  static const int headerLength = 16;
  static const int maxPayloadBytes = 64 * 1024 * 1024; // 64 MB safety cap
  static const int defaultPort = 45900;
}

/// 一条完整解码后的流消息。
class HlMessage {
  final int type;
  final int width;
  final int height;
  final Uint8List payload;

  const HlMessage({
    required this.type,
    required this.payload,
    this.width = 0,
    this.height = 0,
  });

  factory HlMessage.json(int type, Map<String, dynamic> data) {
    final bytes = Uint8List.fromList(utf8.encode(jsonEncode(data)));
    return HlMessage(type: type, payload: bytes);
  }

  factory HlMessage.frame(int width, int height, Uint8List encodedImage) {
    return HlMessage(
      type: StreamMsgType.frame,
      width: width,
      height: height,
      payload: encodedImage,
    );
  }

  Map<String, dynamic> decodeJson() {
    final decoded = jsonDecode(utf8.decode(payload));
    if (decoded is Map<String, dynamic>) return decoded;
    if (decoded is Map) return Map<String, dynamic>.from(decoded);
    throw const FormatException('Expected JSON object payload');
  }

  @override
  String toString() =>
      'HlMessage(type=$type, w=$width, h=$height, bytes=${payload.length})';
}

/// 将 [HlMessage] 编码为带 16 字节头的完整字节包。
class HlStreamEncoder {
  static Uint8List encode(HlMessage message) {
    if (message.payload.length > HlStreamProtocol.maxPayloadBytes) {
      throw ArgumentError('Payload exceeds max size');
    }
    if (message.width < 0 ||
        message.width > 65535 ||
        message.height < 0 ||
        message.height > 65535) {
      throw ArgumentError('Width/height out of range');
    }
    final out =
        Uint8List(HlStreamProtocol.headerLength + message.payload.length);
    final view = ByteData.view(out.buffer);
    view.setUint32(0, HlStreamProtocol.magic, Endian.big);
    view.setUint8(4, HlStreamProtocol.version);
    view.setUint8(5, message.type);
    view.setUint16(6, 0, Endian.big); // flags reserved
    view.setUint16(8, message.width, Endian.big);
    view.setUint16(10, message.height, Endian.big);
    view.setUint32(12, message.payload.length, Endian.big);
    out.setRange(
      HlStreamProtocol.headerLength,
      out.length,
      message.payload,
    );
    return out;
  }
}

/// 增量式 TCP 字节流解码器：正确处理任意拆包（半包）、粘包与随机字节块大小。
class HlStreamDecoder {
  Uint8List _storage = Uint8List(64 * 1024);
  int _start = 0;
  int _end = 0;

  int get bufferedBytes => _end - _start;

  /// 喂入一段新收到的字节，返回本次解析出的所有完整消息。
  /// 遇到非法魔数、版本号或超长负载时抛出 [FormatException]。
  List<HlMessage> addChunk(List<int> chunk) {
    if (chunk.isEmpty) return const <HlMessage>[];
    _ensureCapacity(chunk.length);
    _storage.setRange(_end, _end + chunk.length, chunk);
    _end += chunk.length;

    final messages = <HlMessage>[];
    while (_end - _start >= HlStreamProtocol.headerLength) {
      final view = ByteData.sublistView(_storage, _start, _end);
      final magic = view.getUint32(0, Endian.big);
      if (magic != HlStreamProtocol.magic) {
        throw FormatException(
            'Invalid stream magic: 0x${magic.toRadixString(16)}');
      }
      final ver = view.getUint8(4);
      if (ver != HlStreamProtocol.version) {
        throw FormatException('Unsupported protocol version: $ver');
      }
      final type = view.getUint8(5);
      final width = view.getUint16(8, Endian.big);
      final height = view.getUint16(10, Endian.big);
      final len = view.getUint32(12, Endian.big);
      if (len > HlStreamProtocol.maxPayloadBytes) {
        throw FormatException('Payload length $len exceeds limit');
      }
      final total = HlStreamProtocol.headerLength + len;
      if (_end - _start < total) {
        break; // 半包：等待后续字节
      }
      final payloadStart = _start + HlStreamProtocol.headerLength;
      final payload =
          Uint8List.sublistView(_storage, payloadStart, payloadStart + len);
      // 拷贝一份独立内存，避免 storage 压缩/复用时引用失效。
      final payloadCopy = Uint8List.fromList(payload);
      messages.add(
        HlMessage(
          type: type,
          width: width,
          height: height,
          payload: payloadCopy,
        ),
      );
      _start += total;
    }

    if (_start >= _storage.length / 2) {
      _compact();
    }
    return messages;
  }

  void _ensureCapacity(int additional) {
    if (_end + additional <= _storage.length) return;
    _compact();
    if (_end + additional <= _storage.length) return;
    var newCap = _storage.length * 2;
    final targetNeed = _end + additional;
    while (newCap < targetNeed) {
      newCap *= 2;
    }
    final next = Uint8List(newCap);
    next.setRange(0, _end, _storage, 0);
    _storage = next;
  }

  void _compact() {
    final len = _end - _start;
    if (_start == 0) return;
    _storage.setRange(0, len, _storage, _start);
    _start = 0;
    _end = len;
  }
}
