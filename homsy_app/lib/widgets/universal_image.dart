import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../utils/bundled_catalogue_assets.dart';

class UniversalImage extends StatelessWidget {
  static final Map<String, Uint8List> _decodedCache = {};

  static Uint8List? _decodeCached(String raw) {
    final cacheKey = '${raw.length}:${raw.hashCode}:${raw.substring(raw.length > 24 ? raw.length - 24 : 0)}';
    final cached = _decodedCache[cacheKey];
    if (cached != null) return cached;

    try {
      final b64 = (raw.contains(',') ? raw.split(',').last : raw).replaceAll(RegExp(r'\s+'), '');
      final bytes = base64Decode(b64);
      if (_decodedCache.length >= 160) {
        _decodedCache.remove(_decodedCache.keys.first);
      }
      _decodedCache[cacheKey] = bytes;
      return bytes;
    } catch (_) {
      return null;
    }
  }

  final String? imagePath;
  final double? width;
  final double? height;
  final BoxFit fit;
  final BorderRadius? borderRadius;
  final Widget? placeholder;
  final Widget? errorWidget;

  const UniversalImage({
    super.key,
    required this.imagePath,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.borderRadius,
    this.placeholder,
    this.errorWidget,
  });

  @override
  Widget build(BuildContext context) {
    final raw = imagePath?.trim();
    if (raw == null || raw.isEmpty) {
      return placeholder ?? const SizedBox.shrink();
    }

    Widget content;

    // 1. Base64 Data URI (e.g. "data:image/png;base64,iVBORw0KGgoAAAANSU...")
    if (raw.startsWith('data:image') || (raw.length > 80 && !raw.contains('/') && !raw.contains('\\'))) {
      final bytes = _decodeCached(raw);
      if (bytes != null) {
        content = Image.memory(
          bytes,
          width: width,
          height: height,
          fit: fit,
          gaplessPlayback: true,
          errorBuilder: (_, __, ___) => errorWidget ?? placeholder ?? const SizedBox.shrink(),
        );
      } else {
        content = errorWidget ?? placeholder ?? const SizedBox.shrink();
      }
    }
    // 2. Cloud Image Reference -> Render bundled offline asset immediately if available & up-to-date!
    else if (raw.startsWith('cloud_img:')) {
      final bundledAsset = BundledCatalogueAssets.resolveBundledAsset(raw);
      if (bundledAsset != null) {
        content = Image.asset(
          bundledAsset,
          width: width,
          height: height,
          fit: fit,
          errorBuilder: (_, __, ___) => errorWidget ?? placeholder ?? const SizedBox.shrink(),
        );
      } else {
        content = placeholder ?? const SizedBox.shrink();
      }
    }
    // 3. Web Network URL or Blob URL (e.g. "blob:http...", "https://...")
    else if (raw.startsWith('http://') || raw.startsWith('https://') || raw.startsWith('blob:')) {
      content = Image.network(
        raw,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => errorWidget ?? placeholder ?? const SizedBox.shrink(),
      );
    }
    // 3. Local Flutter Asset (e.g. "assets/catalogue/apple.png")
    else if (raw.startsWith('assets/')) {
      content = Image.asset(
        raw,
        width: width,
        height: height,
        fit: fit,
        errorBuilder: (_, __, ___) => errorWidget ?? placeholder ?? const SizedBox.shrink(),
      );
    }
    // 4. Local File System (Mobile / Desktop - Strictly guarded so Web never crashes)
    else if (!kIsWeb) {
      try {
        final file = io.File(raw);
        if (file.existsSync()) {
          content = Image.file(
            file,
            width: width,
            height: height,
            fit: fit,
            errorBuilder: (_, __, ___) => errorWidget ?? placeholder ?? const SizedBox.shrink(),
          );
        } else {
          content = errorWidget ?? placeholder ?? const SizedBox.shrink();
        }
      } catch (_) {
        content = errorWidget ?? placeholder ?? const SizedBox.shrink();
      }
    } else {
      content = errorWidget ?? placeholder ?? const SizedBox.shrink();
    }

    if (borderRadius != null) {
      return ClipRRect(
        borderRadius: borderRadius!,
        child: content,
      );
    }
    return content;
  }
}
