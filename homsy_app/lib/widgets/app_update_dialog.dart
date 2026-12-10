import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_release_config.dart';
import '../services/app_update_service.dart';
import '../theme/app_theme.dart';

/// Shows an in-app update dialog on Android (download with live progress + native install)
/// or an APK download dialog on Web.
Future<void> showAppUpdateDialog(
  BuildContext context, {
  required GithubReleaseInfo release,
  required bool updateAvailable,
  required String repoSlug,
}) async {
  String? downloadedPath;
  bool isDownloading = false;
  bool needsInstallPermission = false;
  double progress = 0.0;
  int receivedBytes = 0;
  int totalBytes = release.apkSizeBytes;
  String? errorMsg;

  await showDialog(
    context: context,
    barrierDismissible: !isDownloading,
    builder: (ctx) => StatefulBuilder(
      builder: (context, setDlgState) {
        final isDark = AppTheme.isDark(context);
        final isAndroid = AppUpdateService.isAndroidPlatform;
        final hasApk = release.apkUrl != null && release.apkUrl!.isNotEmpty;

        Future<void> startAndroidDownloadAndInstall() async {
          if (!hasApk) return;
          setDlgState(() {
            isDownloading = true;
            errorMsg = null;
            needsInstallPermission = false;
            progress = 0.0;
            receivedBytes = 0;
          });
          try {
            final path = await AppUpdateService.downloadApk(
              release.apkUrl!,
              (p, rec, tot) {
                if (ctx.mounted) {
                  setDlgState(() {
                    progress = p;
                    receivedBytes = rec;
                    if (tot > 0) totalBytes = tot;
                  });
                }
              },
            );
            downloadedPath = path;
            final installRes = await AppUpdateService.installApk(path);
            if (!ctx.mounted) return;
            if (installRes == 'PERMISSION_REQUIRED') {
              setDlgState(() {
                isDownloading = false;
                needsInstallPermission = true;
              });
            } else {
              Navigator.pop(ctx);
            }
          } catch (e) {
            if (ctx.mounted) {
              setDlgState(() {
                isDownloading = false;
                errorMsg = e.toString();
              });
            }
          }
        }

        final recMb = (receivedBytes / (1024 * 1024)).toStringAsFixed(1);
        final totMb = (totalBytes > 0 ? totalBytes / (1024 * 1024) : 0.0).toStringAsFixed(1);

        return AlertDialog(
          backgroundColor: AppTheme.surfaceColor(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: (updateAvailable ? AppTheme.brightGreen : AppTheme.brightCyan).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  updateAvailable ? Icons.system_update_rounded : Icons.verified_rounded,
                  color: updateAvailable ? AppTheme.brightGreen : AppTheme.brightCyan,
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  updateAvailable ? 'Update Available!' : 'App Version Status',
                  style: const TextStyle(fontFamily: 'Poppins', fontSize: 16, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.borderColor(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Installed: ${AppReleaseConfig.currentVersionName}+${AppReleaseConfig.currentBuildNumber}',
                        style: const TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Latest on GitHub: ${release.tagName.isNotEmpty ? release.tagName : "Latest"} (${release.formattedSize})',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: updateAvailable ? AppTheme.brightGreen : AppTheme.brightCyan,
                        ),
                      ),
                      if (release.apkName != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          release.apkName!,
                          style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                        ),
                      ],
                    ],
                  ),
                ),
                if (release.releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  const Text('What’s New:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF15141C) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      release.releaseNotes,
                      style: const TextStyle(fontSize: 11.5, height: 1.4),
                    ),
                  ),
                ],
                if (isDownloading) ...[
                  const SizedBox(height: 14),
                  LinearProgressIndicator(
                    value: progress > 0 ? progress : null,
                    backgroundColor: AppTheme.mutedSlate.withOpacity(0.2),
                    valueColor: const AlwaysStoppedAnimation(AppTheme.brightGreen),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    totalBytes > 0
                        ? 'Downloading APK: ${(progress * 100).toStringAsFixed(0)}% ($recMb / $totMb MB)'
                        : 'Downloading APK: $recMb MB...',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.brightGreen),
                  ),
                ],
                if (needsInstallPermission) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.brightOrange.withOpacity(0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.brightOrange.withOpacity(0.4)),
                    ),
                    child: const Text(
                      'Enable "Allow from this source" in Android Settings, return here, and tap "Install Now".',
                      style: TextStyle(fontSize: 11.5, color: AppTheme.brightOrange, fontWeight: FontWeight.w600),
                    ),
                  ),
                ],
                if (errorMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    errorMsg!,
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.brightRed),
                  ),
                ],
                if (!hasApk) ...[
                  const SizedBox(height: 10),
                  Text(
                    'No .apk file found in release ${release.tagName}. Upload your APK asset to GitHub Release (${AppReleaseConfig.resolveRepoSlug(repoSlug)}).',
                    style: const TextStyle(fontSize: 11.5, color: AppTheme.brightOrange),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (!isDownloading)
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(updateAvailable ? 'Later' : 'Close'),
              ),
            if (needsInstallPermission && downloadedPath != null)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightOrange),
                icon: const Icon(Icons.install_mobile_rounded, size: 17, color: Colors.white),
                label: const Text('Install Now', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                onPressed: () async {
                  final res = await AppUpdateService.installApk(downloadedPath!);
                  if (res == 'LAUNCHED' && ctx.mounted) Navigator.pop(ctx);
                },
              )
            else if (hasApk && isAndroid && !isDownloading)
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: updateAvailable ? AppTheme.brightGreen : AppTheme.brightCyan,
                ),
                icon: const Icon(Icons.download_for_offline_rounded, size: 18, color: Colors.black),
                label: Text(
                  updateAvailable ? 'Download & Install' : 'Re-download APK',
                  style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                ),
                onPressed: startAndroidDownloadAndInstall,
              )
            else if (!isAndroid && (hasApk || release.htmlUrl.isNotEmpty))
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightGreen),
                icon: const Icon(Icons.android_rounded, size: 18, color: Colors.black),
                label: const Text(
                  'Download APK',
                  style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold),
                ),
                onPressed: () async {
                  final target = hasApk ? release.apkUrl! : release.htmlUrl;
                  await launchUrl(Uri.parse(target), mode: LaunchMode.externalApplication);
                  if (ctx.mounted) Navigator.pop(ctx);
                },
              ),
          ],
        );
      },
    ),
  );
}
