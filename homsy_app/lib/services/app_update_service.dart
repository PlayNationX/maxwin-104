import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import '../constants/app_release_config.dart';
import 'apk_downloader.dart';

class ParsedReleaseVersion {
  final int major;
  final int minor;
  final int patch;
  final int? buildNumber;

  const ParsedReleaseVersion({
    required this.major,
    required this.minor,
    required this.patch,
    this.buildNumber,
  });

  static ParsedReleaseVersion? parse(String raw) {
    var cleaned = raw.trim();
    if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
      cleaned = cleaned.substring(1);
    }
    int? buildNum;
    final plusIdx = cleaned.indexOf('+');
    if (plusIdx != -1) {
      buildNum = int.tryParse(cleaned.substring(plusIdx + 1).replaceAll(RegExp(r'[^0-9]'), ''));
      cleaned = cleaned.substring(0, plusIdx);
    }
    // Strip prerelease labels like -beta.1
    final dashIdx = cleaned.indexOf('-');
    if (dashIdx != -1) {
      cleaned = cleaned.substring(0, dashIdx);
    }
    final parts = cleaned.split('.');
    if (parts.isEmpty) return null;
    final maj = int.tryParse(parts[0]);
    if (maj == null) return null;
    final min = parts.length > 1 ? (int.tryParse(parts[1]) ?? 0) : 0;
    final pat = parts.length > 2 ? (int.tryParse(parts[2]) ?? 0) : 0;
    return ParsedReleaseVersion(
      major: maj,
      minor: min,
      patch: pat,
      buildNumber: buildNum,
    );
  }

  bool isNewerThan(String currentVersionName, int currentBuildNumber) {
    final cur = parse(currentVersionName) ?? const ParsedReleaseVersion(major: 1, minor: 0, patch: 0);
    if (major != cur.major) return major > cur.major;
    if (minor != cur.minor) return minor > cur.minor;
    if (patch != cur.patch) return patch > cur.patch;
    if (buildNumber != null) {
      return buildNumber! > currentBuildNumber;
    }
    return false;
  }
}

class GithubReleaseInfo {
  final String tagName;
  final String releaseName;
  final String releaseNotes;
  final String? apkUrl;
  final String? apkName;
  final int apkSizeBytes;
  final String htmlUrl;
  final String? publishedAt;

  const GithubReleaseInfo({
    required this.tagName,
    required this.releaseName,
    required this.releaseNotes,
    this.apkUrl,
    this.apkName,
    this.apkSizeBytes = 0,
    required this.htmlUrl,
    this.publishedAt,
  });

  String get formattedSize {
    if (apkSizeBytes <= 0) return 'Unknown size';
    final mb = apkSizeBytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1)} MB';
  }

  static GithubReleaseInfo fromGithubJson(Map<String, dynamic> json, String repoSlug) {
    final assetsRaw = (json['assets'] is List) ? (json['assets'] as List) : const [];
    Map<String, dynamic>? chosenApk;
    for (final a in assetsRaw) {
      if (a is! Map) continue;
      final map = Map<String, dynamic>.from(a);
      final name = (map['name']?.toString() ?? '').toLowerCase();
      if (!name.endsWith('.apk')) continue;
      chosenApk ??= map;
      // Prefer release/universal/maxwin APK when multiple APKs exist in a release
      if (name.contains('release') || name.contains('maxwin')) {
        chosenApk = map;
        if (name.contains('maxwin') && name.contains('release')) break;
      }
    }

    final tag = json['tag_name']?.toString() ?? '';
    final rName = json['name']?.toString() ?? tag;
    return GithubReleaseInfo(
      tagName: tag,
      releaseName: rName.isNotEmpty ? rName : tag,
      releaseNotes: (json['body']?.toString() ?? '').trim(),
      apkUrl: chosenApk?['browser_download_url']?.toString(),
      apkName: chosenApk?['name']?.toString(),
      apkSizeBytes: (chosenApk?['size'] as num?)?.toInt() ?? 0,
      htmlUrl: json['html_url']?.toString() ?? 'https://github.com/$repoSlug/releases/latest',
      publishedAt: json['published_at']?.toString(),
    );
  }
}

enum UpdateCheckStatus {
  notConfigured,
  updateAvailable,
  upToDate,
  noReleasesYet,
  error,
}

class UpdateCheckResult {
  final UpdateCheckStatus status;
  final GithubReleaseInfo? release;
  final String? errorMessage;

  const UpdateCheckResult({
    required this.status,
    this.release,
    this.errorMessage,
  });
}

class AppUpdateService {
  static const MethodChannel _channel = MethodChannel('com.homsy.home.homsy_app/updater');
  static final ValueNotifier<UpdateCheckResult?> latestUpdateNotifier = ValueNotifier<UpdateCheckResult?>(null);
  static String? _promptedTagThisSession;
  static DateTime? _lastCheckedAt;

  static bool get isAndroidPlatform => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  static void setPendingUpdateForTest(GithubReleaseInfo release) {
    latestUpdateNotifier.value = UpdateCheckResult(
      status: UpdateCheckStatus.updateAvailable,
      release: release,
    );
  }

  static void clearCachedUpdate() {
    latestUpdateNotifier.value = null;
    _lastCheckedAt = null;
    _promptedTagThisSession = null;
  }

  static Future<void> checkQuietlyIfStale(
    String repoSlug, {
    Duration cooldown = const Duration(minutes: 5),
  }) async {
    if (!isAndroidPlatform) return;
    if (_lastCheckedAt != null && DateTime.now().difference(_lastCheckedAt!) < cooldown) {
      return;
    }
    await checkForUpdate(repoSlug: repoSlug);
  }

  static Future<UpdateCheckResult> checkForUpdate({
    required String repoSlug,
    http.Client? client,
    bool updateCache = true,
  }) async {
    final normalized = AppReleaseConfig.resolveRepoSlug(repoSlug);
    if (normalized.isEmpty) {
      return const UpdateCheckResult(
        status: UpdateCheckStatus.notConfigured,
        errorMessage: 'GitHub repository is not configured yet.',
      );
    }

    final ownedClient = client == null;
    final c = client ?? http.Client();
    try {
      final uri = Uri.parse('https://api.github.com/repos/$normalized/releases/latest');
      final res = await c.get(uri, headers: {
        'Accept': 'application/vnd.github+json',
        'User-Agent': 'MAXWIN-104-Updater',
      }).timeout(const Duration(seconds: 15));

      if (res.statusCode == 404) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.noReleasesYet,
          release: GithubReleaseInfo(
            tagName: '',
            releaseName: '',
            releaseNotes: '',
            htmlUrl: 'https://github.com/$normalized/releases',
          ),
          errorMessage: 'No GitHub Releases published yet for $normalized.',
        );
      }

      if (res.statusCode < 200 || res.statusCode >= 300) {
        return UpdateCheckResult(
          status: UpdateCheckStatus.error,
          errorMessage: 'GitHub check failed (HTTP ${res.statusCode}).',
        );
      }

      final jsonMap = Map<String, dynamic>.from(jsonDecode(res.body) as Map);
      final info = GithubReleaseInfo.fromGithubJson(jsonMap, normalized);
      final parsed = ParsedReleaseVersion.parse(info.tagName);
      final hasUpdate = parsed != null &&
          parsed.isNewerThan(
            AppReleaseConfig.currentVersionName,
            AppReleaseConfig.currentBuildNumber,
          );

      final result = UpdateCheckResult(
        status: hasUpdate ? UpdateCheckStatus.updateAvailable : UpdateCheckStatus.upToDate,
        release: info,
      );
      _lastCheckedAt = DateTime.now();
      if (updateCache) {
        latestUpdateNotifier.value = result;
      }
      return result;
    } catch (e) {
      return UpdateCheckResult(
        status: UpdateCheckStatus.error,
        errorMessage: 'Could not reach GitHub: $e',
      );
    } finally {
      if (ownedClient) c.close();
    }
  }

  static Future<String> downloadApk(
    String url,
    void Function(double progress, int receivedBytes, int totalBytes) onProgress,
  ) {
    return downloadApkToCache(url, onProgress);
  }

  /// Launches Android's native package installer for [filePath].
  /// Returns `'LAUNCHED'`, `'PERMISSION_REQUIRED'`, or throws on failure.
  static Future<String> installApk(String filePath) async {
    if (!isAndroidPlatform) {
      throw UnsupportedError('APK installation is only supported on Android devices.');
    }
    final res = await _channel.invokeMethod<String>('installApk', {'filePath': filePath});
    return res ?? 'LAUNCHED';
  }

  static bool shouldAutoPromptRelease(GithubReleaseInfo release) {
    if (!isAndroidPlatform) return false;
    if (release.apkUrl == null || release.apkUrl!.isEmpty) return false;
    if (_promptedTagThisSession == release.tagName) return false;
    _promptedTagThisSession = release.tagName;
    return true;
  }
}
