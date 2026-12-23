import 'dart:typed_data';

import 'package:url_launcher/url_launcher.dart';

/// On web, opens the Django PDF URL directly in the browser.
Future<void> saveAndSharePdfBytes({
  required Uint8List bytes,
  required String filename,
  required String subject,
  required Uri fallbackUri,
}) async {
  await launchUrl(fallbackUri, mode: LaunchMode.externalApplication);
}
