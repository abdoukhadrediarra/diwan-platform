import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Writes PNG image bytes to a temporary file and opens the native share sheet.
Future<void> shareImageBytes({
  required Uint8List bytes,
  required String filename,
  required String subject,
  required String fallbackText,
}) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}${Platform.pathSeparator}$filename');
  await file.writeAsBytes(bytes, flush: true);
  await Share.shareXFiles(
    [XFile(file.path, mimeType: 'image/png')],
    text: fallbackText,
    subject: subject,
  );
}
