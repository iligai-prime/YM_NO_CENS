import 'dart:async';
import 'dart:io';

/// Local server on 127.0.0.1:8787 that:
/// 1) Serves the compiled `build/web` Wave Music player UI for instant PC/Mac use
/// 2) Proxies `/proxy?url=...` requests to Yandex Music API, CDN, and raw
///    uncensored audio overrides (with Range seeking and Content-Type sniffing).
Future<void> main() async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 8787);
  final client = HttpClient()..autoUncompress = true;
  stdout.writeln('Wave Music local server running at http://127.0.0.1:8787');

  await for (final HttpRequest req in server) {
    unawaited(_handleRequest(req, client));
  }
}

Future<void> _handleRequest(HttpRequest req, HttpClient client) async {
  try {
    _setCorsHeaders(req.response);

    if (req.method == 'OPTIONS') {
      req.response.statusCode = HttpStatus.noContent;
      await req.response.close();
      return;
    }

    if (req.uri.path == '/proxy') {
      await _handleProxy(req, client);
      return;
    }

    await _serveStaticWebFile(req);
  } catch (_) {
    try {
      await req.response.close();
    } catch (_) {
      // Client disconnected mid-stream.
    }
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

  var headersSent = false;
  try {
    final upstreamReq = await client.openUrl(req.method, targetUri);
    upstreamReq.followRedirects = true;

    final ymToken = req.headers.value('x-ym-token');
    if (ymToken != null && ymToken.isNotEmpty) {
      upstreamReq.headers.set('Authorization', 'OAuth $ymToken');
    }

    final rangeHeader = req.headers.value(HttpHeaders.rangeHeader);
    if (rangeHeader != null && rangeHeader.isNotEmpty) {
      upstreamReq.headers.set(HttpHeaders.rangeHeader, rangeHeader);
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

    for (final headerName in const [
      HttpHeaders.acceptRangesHeader,
      HttpHeaders.contentRangeHeader,
    ]) {
      final headerVal = upstreamResp.headers.value(headerName);
      if (headerVal != null && headerVal.isNotEmpty) {
        req.response.headers.set(headerName, headerVal);
      }
    }

    // Only forward Content-Length if upstream was not gzip-decompressed by HttpClient,
    // otherwise the compressed byte count truncates decompressed JSON like list_v2.json.
    if (upstreamResp.compressionState ==
        HttpClientResponseCompressionState.notCompressed) {
      final contentLength =
          upstreamResp.headers.value(HttpHeaders.contentLengthHeader);
      if (contentLength != null && contentLength.isNotEmpty) {
        req.response.headers.set(
          HttpHeaders.contentLengthHeader,
          contentLength,
        );
      }
    }

    final respContentType =
        upstreamResp.headers.value(HttpHeaders.contentTypeHeader);
    final needsSniff = respContentType == null ||
        respContentType.isEmpty ||
        respContentType.startsWith('application/octet-stream');

    if (!needsSniff) {
      req.response.headers.set(
        HttpHeaders.contentTypeHeader,
        respContentType,
      );
      headersSent = true;
      await req.response.addStream(upstreamResp);
      await req.response.close();
      return;
    }

    final iterator = StreamIterator<List<int>>(upstreamResp);
    try {
      if (await iterator.moveNext()) {
        final firstChunk = iterator.current;
        final sniffed = _sniffAudioMime(
          firstChunk,
          targetPath: targetUri.path,
        );
        req.response.headers.set(
          HttpHeaders.contentTypeHeader,
          sniffed ?? respContentType ?? 'application/octet-stream',
        );
        headersSent = true;
        req.response.add(firstChunk);
        while (await iterator.moveNext()) {
          req.response.add(iterator.current);
        }
      } else if (respContentType != null && respContentType.isNotEmpty) {
        req.response.headers.set(
          HttpHeaders.contentTypeHeader,
          respContentType,
        );
      }
    } finally {
      await iterator.cancel();
    }

    await req.response.close();
  } catch (e) {
    if (!headersSent) {
      try {
        req.response.statusCode = HttpStatus.badGateway;
        req.response.write('Proxy error: $e');
      } catch (_) {
        // Ignore if headers were already committed.
      }
    }
    try {
      await req.response.close();
    } catch (_) {
      // Ignore client abort on Range/audio scrub.
    }
  }
}

String? _sniffAudioMime(List<int> bytes, {required String targetPath}) {
  if (bytes.length >= 8 &&
      bytes[4] == 0x66 &&
      bytes[5] == 0x74 &&
      bytes[6] == 0x79 &&
      bytes[7] == 0x70) {
    return 'audio/mp4';
  }
  if (bytes.length >= 4) {
    if (bytes[0] == 0x66 &&
        bytes[1] == 0x4C &&
        bytes[2] == 0x61 &&
        bytes[3] == 0x43) {
      return 'audio/flac';
    }
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46) {
      return 'audio/wav';
    }
    if (bytes[0] == 0x49 && bytes[1] == 0x44 && bytes[2] == 0x33) {
      return 'audio/mpeg'; // ID3
    }
  }
  if (bytes.length >= 2 && bytes[0] == 0xFF && (bytes[1] & 0xE0) == 0xE0) {
    return 'audio/mpeg';
  }
  if (targetPath.contains('/tracks/')) {
    return 'audio/mpeg';
  }
  return null;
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
    'Origin, Content-Type, Accept, Authorization, Range, X-YM-Token, X-Yandex-Music-Client',
  );
  response.headers.set(
    'Access-Control-Expose-Headers',
    'Accept-Ranges, Content-Range, Content-Length, Content-Type',
  );
}
