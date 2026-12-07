import 'dart:typed_data';

import 'web_proxy_helper.dart';

final Map<String, Uri> _sessionAudioCache = {};

Future<String> saveOverrideAudio({
  required String safeTrackId,
  required String extension,
  String? sourcePath,
  required Future<Uint8List> Function() readBytes,
}) async {
  final bytes = await readBytes();
  final key = 'webmem:$safeTrackId.$extension';
  _sessionAudioCache[key] = Uri.dataFromBytes(
    bytes,
    mimeType: _mimeForExtension(extension),
  );
  return key;
}

Future<({String? filePath, Uri? webUri})> resolveLocalOverrideLocation(
  String storedValue,
) async {
  final uri = _sessionAudioCache[storedValue];
  return (filePath: null, webUri: uri);
}

Future<void> deleteLocalOverride(String storedValue) async {
  _sessionAudioCache.remove(storedValue);
}

Future<({String? filePath, Uri? webUri})> prepareRemoteAudioForPlayback({
  required String trackId,
  required Uri uri,
}) async {
  final lowerPath = uri.path.toLowerCase();
  const knownExts = ['.mp3', '.m4a', '.aac', '.wav', '.flac'];
  if (knownExts.any(lowerPath.endsWith)) {
    return (filePath: null, webUri: uri);
  }
  // Route extensionless raw audio files through local_proxy.dart so Chrome gets
  // an explicit audio Content-Type and Range seeking support.
  return (filePath: null, webUri: maybeProxyUri(uri));
}

final Map<String, Uri> _sessionDownloadsCache = {};

Future<String> savePermanentDownloadAudio({
  required String trackId,
  required Uint8List bytes,
}) async {
  final key = 'webdl:$trackId';
  _sessionDownloadsCache[key] = Uri.dataFromBytes(
    bytes,
    mimeType: 'audio/mpeg',
  );
  return key;
}

Future<({String? filePath, Uri? webUri})> resolveDownloadedAudioLocation(
  String storedValue,
) async {
  return (filePath: null, webUri: _sessionDownloadsCache[storedValue]);
}

Future<void> deleteDownloadedAudioFile(String storedValue) async {
  _sessionDownloadsCache.remove(storedValue);
}

Future<Uint8List> readLocalFileBytes(String path) async => Uint8List(0);

String _mimeForExtension(String ext) {
  return switch (ext.toLowerCase()) {
    'm4a' || 'aac' => 'audio/mp4',
    'wav' => 'audio/wav',
    'flac' => 'audio/flac',
    _ => 'audio/mpeg',
  };
}
