import 'dart:typed_data';
import 'package:url_launcher/url_launcher.dart';

/// Opens generated PDF bytes in a new browser tab so users can print or save it on Web.
Future<String> saveOrOpenPdfBytes(Uint8List bytes, String fileName) async {
  final uri = Uri.dataFromBytes(bytes, mimeType: 'application/pdf');
  await launchUrl(uri, mode: LaunchMode.externalApplication);
  return fileName;
}
