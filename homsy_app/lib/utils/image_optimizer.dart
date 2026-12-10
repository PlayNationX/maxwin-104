import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

class ImageOptimizer {
  /// Fast deterministic fingerprint for an image data URI so devices can tell
  /// whether an image changed without re-downloading its payload.
  static String computeImageHash(String dataUri) {
    int hash = 0x811c9dc5;
    final step = dataUri.length > 4096 ? (dataUri.length ~/ 2048) : 1;
    for (int i = 0; i < dataUri.length; i += step) {
      hash ^= dataUri.codeUnitAt(i);
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return '${dataUri.length}_${hash.toRadixString(16)}';
  }

  /// Compresses image bytes to a transparent PNG (preserving alpha) scaled
  /// proportionally so its longest side is at most [maxDim] pixels.
  /// Returns a `data:image/png;base64,...` URI.
  static Future<String> compressBytesToDataUri(
    Uint8List bytes, {
    int maxDim = 160,
  }) async {
    try {
      final probeCodec = await ui.instantiateImageCodec(bytes);
      final probeFrame = await probeCodec.getNextFrame();
      final origW = probeFrame.image.width;
      final origH = probeFrame.image.height;
      probeFrame.image.dispose();
      probeCodec.dispose();

      if (origW <= maxDim && origH <= maxDim) {
        // Re-encode only if raw size is bloated (> 80 KB)
        if (bytes.lengthInBytes <= 80 * 1024) {
          return 'data:image/png;base64,${base64Encode(bytes)}';
        }
      }

      int? targetW;
      int? targetH;
      if (origW >= origH) {
        targetW = origW > maxDim ? maxDim : origW;
      } else {
        targetH = origH > maxDim ? maxDim : origH;
      }

      final resizedCodec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: targetW,
        targetHeight: targetH,
      );
      final resizedFrame = await resizedCodec.getNextFrame();
      final byteData = await resizedFrame.image.toByteData(format: ui.ImageByteFormat.png);
      resizedFrame.image.dispose();
      resizedCodec.dispose();

      if (byteData != null) {
        final outBytes = byteData.buffer.asUint8List();
        return 'data:image/png;base64,${base64Encode(outBytes)}';
      }
    } catch (_) {
      // Fallback to original bytes if codec fails (e.g. headless tests)
    }
    return 'data:image/png;base64,${base64Encode(bytes)}';
  }

  /// Compresses an existing `data:image/...;base64,...` string if its length
  /// exceeds [maxBase64Chars]. Returns `null` if no compression was needed or possible.
  static Future<String?> compressDataUriIfOversized(
    String? dataUri, {
    int maxBase64Chars = 90000,
    int maxDim = 160,
  }) async {
    if (dataUri == null || !dataUri.startsWith('data:image')) return null;
    if (dataUri.length <= maxBase64Chars) return null;

    try {
      final b64 = (dataUri.contains(',') ? dataUri.split(',').last : dataUri)
          .replaceAll(RegExp(r'\s+'), '');
      final rawBytes = base64Decode(b64);
      final compressed = await compressBytesToDataUri(rawBytes, maxDim: maxDim);
      if (compressed.length < dataUri.length * 0.85) {
        return compressed;
      }
    } catch (_) {}
    return null;
  }
}
