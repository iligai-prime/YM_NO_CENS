import 'dart:typed_data';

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

String _mimeForExtension(String ext) {
  return switch (ext.toLowerCase()) {
    'm4a' || 'aac' => 'audio/mp4',
    'wav' => 'audio/wav',
    'flac' => 'audio/flac',
    _ => 'audio/mpeg',
  };
}
