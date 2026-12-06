import 'dart:io';

/// Local server on 127.0.0.1:8787 that:
/// 1) Serves the compiled `build/web` Wave Music player UI for instant 60fps PC use
/// 2) Proxies `/proxy?url=...` requests to Yandex Music API & cover CDN without CORS issues
Future<void> main() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8787);
  final client = HttpClient()..autoUncompress = true;
  stdout.writeln('Wave Music PC server running at http://127.0.0.1:8787');

  await for (final HttpRequest req in server) {
    _setCorsHeaders(req.response);

    if (req.method == 'OPTIONS') {
      req.response.statusCode = HttpStatus.noContent;
      await req.response.close();
      continue;
    }

    if (req.uri.path == '/proxy') {
      await _handleProxy(req, client);
      continue;
    }

    await _serveStaticWebFile(req);
  }
}

Future<void> _handleProxy(HttpRequest req, HttpClient client) async {
  final targetRaw = req.uri.queryParameters['url'];
  final targetUri = targetRaw != null ? Uri.tryParse(targetRaw) : null;
  if (targetUri == null ||
      (targetUri.scheme != 'https' && targetUri.scheme != 'http')) {
    req.response.statusCode = HttpStatus.badRequest;
    req.response.write('Invalid url parameter');
    await req.response.close();
    return;
  }

  try {
    final upstreamReq = await client.openUrl(req.method, targetUri);
    upstreamReq.followRedirects = true;

    final ymToken = req.headers.value('x-ym-token');
    if (ymToken != null && ymToken.isNotEmpty) {
      upstreamReq.headers.set('Authorization', 'OAuth $ymToken');
    }
    upstreamReq.headers.set(
      'X-Yandex-Music-Client',
      'YandexMusicAndroid/24023621',
    );
    upstreamReq.headers.set('Accept-Language', 'ru');
    upstreamReq.headers.set('User-Agent', 'Yandex-Music-API');

    final contentType = req.headers.value(HttpHeaders.contentTypeHeader);
    if (contentType != null && contentType.isNotEmpty) {
      upstreamReq.headers.set(HttpHeaders.contentTypeHeader, contentType);
    }

    await upstreamReq.addStream(req);
    final upstreamResp = await upstreamReq.close();

    req.response.statusCode = upstreamResp.statusCode;
    final respContentType =
        upstreamResp.headers.value(HttpHeaders.contentTypeHeader);
    if (respContentType != null) {
      req.response.headers.set(
        HttpHeaders.contentTypeHeader,
        respContentType,
      );
    }

    await req.response.addStream(upstreamResp);
    await req.response.close();
  } catch (e) {
    req.response.statusCode = HttpStatus.badGateway;
    req.response.write('Proxy error: $e');
    await req.response.close();
  }
}

Future<void> _serveStaticWebFile(HttpRequest req) async {
  var relPath = req.uri.path;
  if (relPath == '/' || relPath.isEmpty) {
    relPath = '/index.html';
  }
  if (relPath.contains('..')) {
    req.response.statusCode = HttpStatus.forbidden;
    await req.response.close();
    return;
  }

  final file = File('build/web$relPath');
  if (!await file.exists()) {
    final fallback = File('build/web/index.html');
    if (await fallback.exists()) {
      req.response.headers.contentType = ContentType.html;
      await req.response.addStream(fallback.openRead());
      await req.response.close();
      return;
    }
    req.response.statusCode = HttpStatus.notFound;
    req.response.write('Web build not found. Run flutter build web first.');
    await req.response.close();
    return;
  }

  req.response.headers.set(
    HttpHeaders.contentTypeHeader,
    _mimeTypeForPath(relPath),
  );
  await req.response.addStream(file.openRead());
  await req.response.close();
}

String _mimeTypeForPath(String path) {
  final lower = path.toLowerCase();
  if (lower.endsWith('.html')) return 'text/html; charset=utf-8';
  if (lower.endsWith('.js') || lower.endsWith('.mjs')) {
    return 'application/javascript; charset=utf-8';
  }
  if (lower.endsWith('.wasm')) return 'application/wasm';
  if (lower.endsWith('.json')) return 'application/json; charset=utf-8';
  if (lower.endsWith('.css')) return 'text/css; charset=utf-8';
  if (lower.endsWith('.png')) return 'image/png';
  if (lower.endsWith('.svg')) return 'image/svg+xml';
  if (lower.endsWith('.ico')) return 'image/x-icon';
  if (lower.endsWith('.otf')) return 'font/otf';
  if (lower.endsWith('.ttf')) return 'font/ttf';
  if (lower.endsWith('.woff2')) return 'font/woff2';
  return 'application/octet-stream';
}

void _setCorsHeaders(HttpResponse response) {
  response.headers.set('Access-Control-Allow-Origin', '*');
  response.headers.set(
    'Access-Control-Allow-Methods',
    'GET, POST, HEAD, OPTIONS',
  );
  response.headers.set(
    'Access-Control-Allow-Headers',
    'Origin, Content-Type, Accept, Authorization, X-YM-Token, X-Yandex-Music-Client',
  );
}
