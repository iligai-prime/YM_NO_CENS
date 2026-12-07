import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

Future<String> saveOverrideAudio({
  required String safeTrackId,
  required String extension,
  String? sourcePath,
  required Future<Uint8List> Function() readBytes,
}) async {
  final docsDir = await getApplicationDocumentsDirectory();
  final overridesDir = Directory('${docsDir.path}/overrides');
  if (!await overridesDir.exists()) {
    await overridesDir.create(recursive: true);
  }

  final destPath = '${overridesDir.path}/$safeTrackId.$extension';
  if (sourcePath != null && sourcePath.isNotEmpty) {
    await File(sourcePath).copy(destPath);
  } else {
    final bytes = await readBytes();
    await File(destPath).writeAsBytes(bytes, flush: true);
  }
  return destPath;
}

Future<({String? filePath, Uri? webUri})> resolveLocalOverrideLocation(
  String storedValue,
) async {
  final file = File(storedValue);
  if (await file.exists()) {
    return (filePath: storedValue, webUri: null);
  }
  return (filePath: null, webUri: null);
}

Future<void> deleteLocalOverride(String storedValue) async {
  try {
    final file = File(storedValue);
    if (await file.exists()) {
      await file.delete();
    }
  } catch (_) {
    // Ignore cleanup errors.
  }
}

/// Ensures remote audio URLs without file extensions (e.g. raw GitHub files
/// served as `application/octet-stream`) are cached locally with the proper
/// audio extension so iOS `AVPlayer` plays them reliably.
Future<({String? filePath, Uri? webUri})> prepareRemoteAudioForPlayback({
  required String trackId,
  required Uri uri,
}) async {
  final lowerPath = uri.path.toLowerCase();
  const knownExts = ['.mp3', '.m4a', '.aac', '.wav', '.flac'];
  if (knownExts.any(lowerPath.endsWith)) {
    return (filePath: null, webUri: uri);
  }

  final tempDir = await getTemporaryDirectory();
  final cacheDir = Directory('${tempDir.path}/remote_overrides');
  if (!await cacheDir.exists()) {
    await cacheDir.create(recursive: true);
  }

  final safeId = trackId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  for (final ext in const ['mp3', 'm4a', 'flac', 'wav']) {
    final candidate = File('${cacheDir.path}/$safeId.$ext');
    if (await candidate.exists() && await candidate.length() > 0) {
      return (filePath: candidate.path, webUri: null);
    }
  }

  final response = await http.get(uri).timeout(const Duration(seconds: 30));
  if (response.statusCode < 200 || response.statusCode >= 300) {
    throw HttpException(
      'Не удалось загрузить аудио (${response.statusCode})',
      uri: uri,
    );
  }

  final bytes = response.bodyBytes;
  final ext = _sniffAudioExtension(bytes);
  final destFile = File('${cacheDir.path}/$safeId.$ext');
  await destFile.writeAsBytes(bytes, flush: true);
  return (filePath: destFile.path, webUri: null);
}

/// Saves a downloaded audio file permanently in Documents/downloads/.
Future<String> savePermanentDownloadAudio({
  required String trackId,
  required Uint8List bytes,
}) async {
  final docsDir = await getApplicationDocumentsDirectory();
  final dlDir = Directory('${docsDir.path}/downloads');
  if (!await dlDir.exists()) {
    await dlDir.create(recursive: true);
  }
  final safeId = trackId.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
  final ext = _sniffAudioExtension(bytes);
  final destFile = File('${dlDir.path}/$safeId.$ext');
  await destFile.writeAsBytes(bytes, flush: true);
  return destFile.path;
}

/// Checks if a permanently downloaded audio file still exists on disk.
Future<({String? filePath, Uri? webUri})> resolveDownloadedAudioLocation(
  String storedValue,
) async {
  final file = File(storedValue);
  if (await file.exists() && await file.length() > 0) {
    return (filePath: storedValue, webUri: null);
  }
  return (filePath: null, webUri: null);
}

Future<void> deleteDownloadedAudioFile(String storedValue) async {
  await deleteLocalOverride(storedValue);
}

Future<Uint8List> readLocalFileBytes(String path) => File(path).readAsBytes();

String _sniffAudioExtension(Uint8List bytes) {
  if (bytes.length >= 8 &&
      bytes[4] == 0x66 &&
      bytes[5] == 0x74 &&
      bytes[6] == 0x79 &&
      bytes[7] == 0x70) {
    return 'm4a'; // MP4/M4A ftyp
  }
  if (bytes.length >= 4) {
    if (bytes[0] == 0x66 &&
        bytes[1] == 0x4C &&
        bytes[2] == 0x61 &&
        bytes[3] == 0x43) {
      return 'flac'; // fLaC
    }
    if (bytes[0] == 0x52 &&
        bytes[1] == 0x49 &&
        bytes[2] == 0x46 &&
        bytes[3] == 0x46) {
      return 'wav'; // RIFF
    }
  }
  return 'mp3';
}
