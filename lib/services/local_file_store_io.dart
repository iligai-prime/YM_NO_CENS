import 'dart:io';
import 'dart:typed_data';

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
