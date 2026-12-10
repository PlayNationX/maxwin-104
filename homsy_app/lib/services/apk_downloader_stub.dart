Future<String> downloadApkToCacheImpl(
  String url,
  void Function(double progress, int receivedBytes, int totalBytes) onProgress,
) {
  throw UnsupportedError('Direct APK file download is only supported on Android.');
}
