import 'dart:io';
import 'dart:typed_data';
import 'package:path_provider/path_provider.dart';

/// Saves [bytes] to the user's Downloads folder when writable, falling back to
/// the app documents directory (safe under Android scoped storage).
Future<String> saveOrOpenPdfBytes(Uint8List bytes, String fileName) async {
  final downloadDir = Directory('/storage/emulated/0/Download');
  try {
    if (!await downloadDir.exists()) {
      await downloadDir.create(recursive: true);
    }
    final file = File('${downloadDir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    return file.path;
  } catch (_) {
    final docDir = await getApplicationDocumentsDirectory();
    final fallbackFile = File('${docDir.path}/$fileName');
    await fallbackFile.writeAsBytes(bytes, flush: true);
    return fallbackFile.path;
  }
}
