class AppReleaseConfig {
  /// Semantic version matching pubspec.yaml (keep both in sync on each release).
  static const String currentVersionName = '1.0.5';

  /// Integer build/versionCode matching the `+N` suffix in pubspec.yaml.
  static const int currentBuildNumber = 3;

  /// Optional baked-in fallback GitHub repository (`owner/repo`).
  /// Leave blank or set your repo here once created; can also be set at runtime
  /// in Settings -> App Updates & APK Download (synced live via Firebase).
  static const String defaultGithubRepo = '';

  static String get displayVersion => 'Version $currentVersionName+$currentBuildNumber';

  /// Normalizes inputs like `https://github.com/user/repo` or `user/repo/` -> `user/repo`.
  static String normalizeRepoSlug(String raw) {
    var v = raw.trim();
    if (v.isEmpty) return '';
    v = v.replaceFirst(RegExp(r'^https?://(www\.)?github\.com/'), '');
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    if (v.endsWith('.git')) {
      v = v.substring(0, v.length - 4);
    }
    while (v.endsWith('/')) {
      v = v.substring(0, v.length - 1);
    }
    final parts = v.split('/').where((p) => p.isNotEmpty).toList();
    if (parts.length >= 2) {
      return '${parts[0]}/${parts[1]}';
    }
    return '';
  }

  /// Resolves the effective GitHub `owner/repo` slug from synced settings or default.
  static String resolveRepoSlug(String settingsRepo) {
    final normalized = normalizeRepoSlug(settingsRepo);
    if (normalized.isNotEmpty) return normalized;
    return normalizeRepoSlug(defaultGithubRepo);
  }
}
