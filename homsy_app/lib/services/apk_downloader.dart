import 'apk_downloader_stub.dart'
    if (dart.library.io) 'apk_downloader_io.dart';

Future<String> downloadApkToCache(
  String url,
  void Function(double progress, int receivedBytes, int totalBytes) onProgress,
) {
  return downloadApkToCacheImpl(url, onProgress);
}
