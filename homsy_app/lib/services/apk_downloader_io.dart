import 'dart:io';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

Future<String> downloadApkToCacheImpl(
  String url,
  void Function(double progress, int receivedBytes, int totalBytes) onProgress,
) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/maxwin_update.apk');
  if (await file.exists()) {
    await file.delete();
  }

  final client = http.Client();
  IOSink? sink;
  try {
    final request = http.Request('GET', Uri.parse(url));
    request.headers['User-Agent'] = 'MAXWIN-104-Updater';
    final response = await client.send(request).timeout(const Duration(minutes: 5));
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw HttpException('Download failed with HTTP ${response.statusCode}');
    }

    final total = response.contentLength ?? 0;
    int received = 0;
    sink = file.openWrite();

    await for (final chunk in response.stream) {
      sink.add(chunk);
      received += chunk.length;
      final progress = total > 0 ? (received / total).clamp(0.0, 1.0) : 0.0;
      onProgress(progress, received, total);
    }
    await sink.flush();
    await sink.close();
    sink = null;
    return file.path;
  } catch (e) {
    try {
      await sink?.close();
    } catch (_) {}
    if (await file.exists()) {
      try {
        await file.delete();
      } catch (_) {}
    }
    rethrow;
  } finally {
    client.close();
  }
}
