import 'dart:async';
import 'dart:convert';
import 'dart:io';

Future<void> main() async {
  final projectDir = Directory.current.absolute.path;
  final workspace = Directory(projectDir).parent.path;
  final webRoot = '$projectDir${Platform.pathSeparator}build${Platform.pathSeparator}web';
  final shotDir = '$workspace${Platform.pathSeparator}previews';
  Directory(shotDir).createSync(recursive: true);

  // 1. 内嵌静态服务器
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8899);
  server.listen((HttpRequest req) async {
    try {
      var rel = Uri.decodeComponent(req.uri.path);
      if (rel == '/' || rel.isEmpty) rel = '/index.html';
      var file = File('$webRoot$rel');
      if (!await file.exists()) {
        if (!rel.contains('.')) {
          file = File('$webRoot/index.html');
        } else {
          req.response.statusCode = 404;
          await req.response.close();
          return;
        }
      }
      req.response.headers.contentType = _mime(file.path);
      req.response.headers.set('Cache-Control', 'no-store, no-cache, must-revalidate');
      await req.response.addStream(file.openRead());
      await req.response.close();
    } catch (_) {
      try {
        req.response.statusCode = 500;
        await req.response.close();
      } catch (_) {}
    }
  });
  stdout.writeln('HTTP server listening on 127.0.0.1:8899');

  // 2. 启动带远程调试端口的 Chrome
  var chromePath = r'C:\Program Files\Google\Chrome\Application\chrome.exe';
  if (!File(chromePath).existsSync()) {
    chromePath = r'C:\Program Files (x86)\Microsoft\Edge\Application\msedge.exe';
  }
  final profileDir = Directory.systemTemp
      .createTempSync('hanlink_cdp_prof_')
      .absolute
      .path;

  final chrome = await Process.start(
    chromePath,
    <String>[
      '--headless=new',
      '--disable-gpu',
      '--no-sandbox',
      '--no-first-run',
      '--no-default-browser-check',
      '--hide-scrollbars',
      '--remote-debugging-port=9333',
      '--user-data-dir=$profileDir',
      'about:blank',
    ],
  );
  chrome.stdout.listen((_) {});
  chrome.stderr.listen((_) {});

  HttpClient? httpClient;
  WebSocket? ws;
  StreamSubscription<dynamic>? wsSub;
  var msgId = 0;
  final pending = <int, Completer<Map<String, dynamic>>>{};

  try {
    // 等待 DevTools JSON 接口就绪
    httpClient = HttpClient()..connectionTimeout = const Duration(seconds: 2);
    String? wsUrl;
    for (var i = 0; i < 50; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      try {
        final req = await httpClient.getUrl(Uri.parse('http://127.0.0.1:9333/json/list'));
        final resp = await req.close();
        final body = await utf8.decoder.bind(resp).join();
        final list = json.decode(body) as List<dynamic>;
        for (final item in list) {
          if (item is Map && item['type'] == 'page') {
            wsUrl = item['webSocketDebuggerUrl'] as String?;
            if (wsUrl != null) break;
          }
        }
        if (wsUrl != null) break;
      } catch (_) {}
    }
    if (wsUrl == null) throw StateError('DevTools endpoint not ready');

    ws = await WebSocket.connect(wsUrl);
    final loadCompleters = <Completer<void>>[];

    wsSub = ws.listen((dynamic event) {
      final map = json.decode(event as String) as Map<String, dynamic>;
      final id = map['id'] as int?;
      if (id != null) {
        final c = pending.remove(id);
        if (c != null && !c.isCompleted) c.complete(map);
        return;
      }
      final method = map['method'] as String?;
      if (method == 'Page.loadEventFired') {
        for (final c in loadCompleters) {
          if (!c.isCompleted) c.complete();
        }
      } else if (method == 'Runtime.exceptionThrown') {
        stdout.writeln('JS_EXCEPTION: ${json.encode(map['params']).substring(0, 260)}');
      } else if (method == 'Runtime.consoleAPICalled') {
        final params = map['params'] as Map<String, dynamic>;
        final type = params['type'];
        if (type == 'error' || type == 'warning') {
          final args = (params['args'] as List<dynamic>? ?? <dynamic>[])
              .map((e) => (e as Map)['value'] ?? (e as Map)['description'] ?? '')
              .join(' ');
          stdout.writeln('CONSOLE_$type: $args');
        }
      } else if (method == 'Network.responseReceived') {
        final params = map['params'] as Map<String, dynamic>;
        final response = params['response'] as Map<String, dynamic>;
        final url = response['url'] as String? ?? '';
        final status = response['status'];
        if (url.contains('font') || url.contains('gstatic') || url.contains('.otf') || url.contains('.ttf')) {
          stdout.writeln('FONT_RES: HTTP $status -> $url');
        }
      }
    });

    Future<Map<String, dynamic>> send(String method, [Map<String, dynamic>? params]) {
      final id = ++msgId;
      final c = Completer<Map<String, dynamic>>();
      pending[id] = c;
      ws!.add(json.encode(<String, dynamic>{
        'id': id,
        'method': method,
        if (params != null) 'params': params,
      }));
      return c.future.timeout(const Duration(seconds: 30));
    }

    await send('Page.enable');
    await send('Runtime.enable');
    await send('Network.enable');

    final shots = <Map<String, dynamic>>[
      {'name': 'preview-pc-devices.png', 'w': 1440, 'h': 900, 'mobile': false, 'url': 'http://127.0.0.1:8899/?page=devices&v=1'},
      {'name': 'preview-pc-assist.png', 'w': 1440, 'h': 900, 'mobile': false, 'url': 'http://127.0.0.1:8899/?page=assist&v=1'},
      {'name': 'preview-mobile-devices.png', 'w': 412, 'h': 915, 'mobile': true, 'url': 'http://127.0.0.1:8899/?page=devices&v=2'},
      {'name': 'preview-pc-dark.png', 'w': 1440, 'h': 900, 'mobile': false, 'url': 'http://127.0.0.1:8899/?page=devices&theme=dark&v=1'},
    ];

    for (final s in shots) {
      final loadC = Completer<void>();
      loadCompleters.add(loadC);

      await send('Emulation.setDeviceMetricsOverride', <String, dynamic>{
        'width': s['w'],
        'height': s['h'],
        'deviceScaleFactor': 1,
        'mobile': s['mobile'],
      });

      await send('Page.navigate', <String, dynamic>{'url': s['url']});
      try {
        await loadC.future.timeout(const Duration(seconds: 20));
      } catch (_) {
        stdout.writeln('loadEvent timeout, continuing...');
      }

      // 真实墙钟等待：CanvasKit 初始化 + CJK 字体下载与二次绘制
      await Future<void>.delayed(const Duration(seconds: 6));

      // 再等一次浏览器 document.fonts.ready
      try {
        final eval = await send('Runtime.evaluate', <String, dynamic>{
          'expression': '(async () => { await document.fonts.ready; return JSON.stringify({fonts: document.fonts.status, w: window.innerWidth, h: window.innerHeight}); })()',
          'awaitPromise': true,
          'returnByValue': true,
        });
        final result = (eval['result'] as Map<String, dynamic>)['result'] as Map<String, dynamic>;
        stdout.writeln('PAGE_STATE ${s['name']}: ${result['value']}');
      } catch (e) {
        stdout.writeln('EVAL error: $e');
      }

      // 额外留 1.5 秒让文字重绘上屏
      await Future<void>.delayed(const Duration(milliseconds: 1500));

      final cap = await send('Page.captureScreenshot', <String, dynamic>{
        'format': 'png',
        'captureBeyondViewport': false,
      });
      final data = ((cap['result'] as Map<String, dynamic>)['data'] as String);
      final bytes = base64.decode(data);
      File('$shotDir/${s['name']}').writeAsBytesSync(bytes);
      stdout.writeln('SAVED ${s['name']} (${bytes.length} bytes)');
    }
  } finally {
    try {
      await wsSub?.cancel();
      await ws?.close();
    } catch (_) {}
    httpClient?.close(force: true);
    await server.close(force: true);
    try {
      await Process.run('taskkill', <String>['/PID', '${chrome.pid}', '/T', '/F']);
    } catch (_) {}
    try {
      await chrome.exitCode.timeout(const Duration(seconds: 3));
    } catch (_) {
      chrome.kill(ProcessSignal.sigkill);
    }
  }

  await stdout.flush();
  exit(0);
}

ContentType _mime(String path) {
  final l = path.toLowerCase();
  if (l.endsWith('.html')) return ContentType.html;
  if (l.endsWith('.js')) return ContentType('application', 'javascript', charset: 'utf-8');
  if (l.endsWith('.json') || l.endsWith('.manifest')) return ContentType.json;
  if (l.endsWith('.png')) return ContentType('image', 'png');
  if (l.endsWith('.ico')) return ContentType('image', 'x-icon');
  if (l.endsWith('.ttf') || l.endsWith('.otf')) return ContentType('font', 'ttf');
  if (l.endsWith('.woff2')) return ContentType('font', 'woff2');
  if (l.endsWith('.wasm')) return ContentType('application', 'wasm');
  if (l.endsWith('.css')) return ContentType('text', 'css', charset: 'utf-8');
  return ContentType.binary;
}
