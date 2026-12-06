import 'package:flutter/foundation.dart';

const String kLocalProxyOrigin = 'http://127.0.0.1:8787';

Uri maybeProxyUri(Uri target) {
  if (!kIsWeb) return target;
  return Uri.parse(
    '$kLocalProxyOrigin/proxy?url=${Uri.encodeComponent(target.toString())}',
  );
}

String? maybeProxyImageUrl(String? url) {
  if (url == null || url.isEmpty) return url;
  if (!kIsWeb) return url;
  return '$kLocalProxyOrigin/proxy?url=${Uri.encodeComponent(url)}';
}
