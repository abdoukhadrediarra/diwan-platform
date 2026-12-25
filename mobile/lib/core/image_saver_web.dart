import 'dart:typed_data';

import 'package:share_plus/share_plus.dart';

/// Web fallback: shares the bayt text directly without touching `dart:io`.
Future<void> shareImageBytes({
  required Uint8List bytes,
  required String filename,
  required String subject,
  required String fallbackText,
}) async {
  await Share.share(fallbackText, subject: subject);
}
