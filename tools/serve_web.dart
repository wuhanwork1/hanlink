// ignore_for_file: avoid_print

import 'dart:async';
import 'dart:io';

/// 本地静态服务器（用于预览 build/web 界面并截图）。
/// 运行：dart tools/serve_web.dart [port]
Future<void> main(List<String> args) async {
  final port = args.isNotEmpty ? (int.tryParse(args.first) ?? 8899) : 8899;
  final root = Directory('build/web').absolute.path;
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, port);
  stdout.writeln('Serving $root at http://127.0.0.1:$port');

  server.listen((HttpRequest req) async {
    try {
      var rel = Uri.decodeComponent(req.uri.path);
      if (rel == '/' || rel.isEmpty) rel = '/index.html';
      var file = File('$root$rel');
      if (!await file.exists()) {
        // 资源找不到时回退 index.html（用于路由）
        if (!rel.contains('.')) {
          file = File('$root/index.html');
        } else {
          req.response.statusCode = HttpStatus.notFound;
          await req.response.close();
          return;
        }
      }
      req.response.headers.contentType = _mime(file.path);
      req.response.headers.set('Cache-Control', 'no-store');
      await req.response.addStream(file.openRead());
      await req.response.close();
    } catch (e) {
      req.response.statusCode = HttpStatus.internalServerError;
      await req.response.close();
    }
  });
}

ContentType _mime(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.html')) return ContentType.html;
  if (lower.endsWith('.js') || lower.endsWith('.mjs')) return ContentType('application', 'javascript', charset: 'utf-8');
  if (lower.endsWith('.css')) return ContentType('text', 'css', charset: 'utf-8');
  if (lower.endsWith('.json') || lower.endsWith('.manifest')) return ContentType.json;
  if (lower.endsWith('.png')) return ContentType('image', 'png');
  if (lower.endsWith('.jpg') || lower.endsWith('.jpeg')) return ContentType('image', 'jpeg');
  if (lower.endsWith('.ico')) return ContentType('image', 'x-icon');
  if (lower.endsWith('.ttf') || lower.endsWith('.otf')) return ContentType('font', 'ttf');
  if (lower.endsWith('.woff2')) return ContentType('font', 'woff2');
  if (lower.endsWith('.wasm')) return ContentType('application', 'wasm');
  if (lower.endsWith('.svg')) return ContentType('image', 'svg+xml');
  return ContentType.binary;
}
