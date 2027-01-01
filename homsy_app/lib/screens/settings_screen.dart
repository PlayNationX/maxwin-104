import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_release_config.dart';
import '../models/company_settings.dart';
import '../models/member.dart';
import '../services/storage_service.dart';
import '../services/audio_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/rotation_service.dart';
import '../services/settlement_service.dart';
import '../services/app_update_service.dart';
import '../theme/app_theme.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/fridge_qr_poster_dialog.dart';
import '../widgets/member_avatar.dart';
import '../widgets/member_photo_editor.dart';
import '../widgets/member_vacation_dialog.dart';
import '../widgets/settings_animated_widgets.dart';
import '../main.dart';
import 'members_screen.dart';
import 'app_opening_screen.dart';

class SettingsScreen extends StatefulWidget {
  final StorageService storage;

  const SettingsScreen({super.key, required this.storage});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late CompanySettings _settings;
  late List<Member> _members;
  late Member? _currentMember;

  final CloudSyncService _cloudSync = CloudSyncService();
  final GlobalKey<RubberBandCardState> _rubberBandKey = GlobalKey<RubberBandCardState>();

  // Direct sharing vs copy mode toggle
  bool _directWhatsAppMode = true;

  // Selected duty tab in Duties Rotation Sequences (0: Kitchen, 1: Laundry, 2: Bathrooms)
  int _selectedRotationTab = 0;

  // Local snapshot backup states
  String? _localBackupTime;
  bool _hasLocalBackup = false;
  bool _isCheckingUpdate = false;

  // Accordion expansion states (Image 6 Glitch permanently fixed with width: double.infinity + AnimatedSize)
  final Map<String, bool> _expandedSections = {
    'sync': false,
    'backup': false,
    'privacy': false,
    'rotation': false,
    'contacts': false,
    'theme': false,
    'sound': false,
    'gas': false,
    'vacation': false,
    'reminder': false,
    'company': false,
    'updates': false,
    'danger': false,
  };

  @override
  void initState() {
    super.initState();
    _load();
    widget.storage.addListener(_load);
    _cloudSync.addListener(_onCloudSyncChange);
  }

  @override
  void dispose() {
    widget.storage.removeListener(_load);
    _cloudSync.removeListener(_onCloudSyncChange);
    super.dispose();
  }

  void _onCloudSyncChange() {
    if (mounted) setState(() {});
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _settings = widget.storage.getSettings();
      _members = widget.storage.getMembers();
      _currentMember = widget.storage.getLoggedInMember();
      _localBackupTime = widget.storage.getLocalSnapshotTime();
      _hasLocalBackup = widget.storage.hasLocalSnapshot();
    });
  }

  bool get _isAdmin => _currentMember?.isAdmin == true;

  void _toggleSection(String key) {
    AppTheme.triggerHaptic(_settings.hapticIntensity);
    setState(() {
      _expandedSections[key] = !(_expandedSections[key] ?? false);
    });
  }

  void _switchUser() {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (context) => AppOpeningScreen(
          storage: widget.storage,
          initialPhase: OpeningPhase.auth,
        ),
      ),
    );
  }


  Future<void> _configureGithubRepoDialog() async {
    if (!_isAdmin) return;
    final ctrl = TextEditingController(
      text: AppReleaseConfig.resolveRepoSlug(_settings.githubReleaseRepo),
    );
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceColor(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'GitHub Releases Repository',
          style: TextStyle(fontFamily: 'Poppins', fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Enter your public GitHub repository (owner/repo or URL) used to host APK updates and Web APK downloads. This syncs to all devices automatically.',
              style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              decoration: InputDecoration(
                labelText: 'GitHub Repository (e.g. sabith/maxwin-104)',
                hintText: 'username/maxwin-104',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightGreen),
            onPressed: () async {
              final normalized = AppReleaseConfig.normalizeRepoSlug(ctrl.text);
              if (ctrl.text.trim().isNotEmpty && normalized.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter a valid owner/repo (example: sabith/maxwin-104).'),
                    backgroundColor: AppTheme.brightRed,
                  ),
                );
                return;
              }
              final updated = _settings.copyWith(githubReleaseRepo: normalized);
              await widget.storage.saveSettings(updated);
              CloudSyncService().syncNow(widget.storage, pushFirst: true);
              _load();
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      normalized.isEmpty
                          ? 'GitHub Release repository cleared.'
                          : 'Saved GitHub repo "$normalized" and synced to all devices.',
                    ),
                    backgroundColor: AppTheme.brightGreen,
                  ),
                );
              }
            },
            child: const Text('Save & Sync', style: TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  Future<void> _handleCheckForUpdates({required bool isWebMode}) async {
    final repo = AppReleaseConfig.resolveRepoSlug(_settings.githubReleaseRepo);
    if (repo.isEmpty) {
      if (_isAdmin) {
        await _configureGithubRepoDialog();
      } else if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Ask your Admin to set the GitHub repository in App Updates settings.'),
            backgroundColor: AppTheme.brightOrange,
          ),
        );
      }
      return;
    }

    setState(() => _isCheckingUpdate = true);
    final res = await AppUpdateService.checkForUpdate(repoSlug: repo);
    if (!mounted) return;
    setState(() => _isCheckingUpdate = false);

    if (res.status == UpdateCheckStatus.updateAvailable && res.release != null) {
      await showAppUpdateDialog(
        context,
        release: res.release!,
        updateAvailable: true,
        repoSlug: repo,
      );
      return;
    }

    if (res.status == UpdateCheckStatus.upToDate && res.release != null) {
      if (isWebMode) {
        // On Web, always open download dialog so users can grab the APK file!
        await showAppUpdateDialog(
          context,
          release: res.release!,
          updateAvailable: false,
          repoSlug: repo,
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('You are on the latest version (${AppReleaseConfig.currentVersionName}+${AppReleaseConfig.currentBuildNumber}).'),
            backgroundColor: AppTheme.brightGreen,
            action: (res.release!.apkUrl != null)
                ? SnackBarAction(
                    label: 'Details',
                    textColor: Colors.white,
                    onPressed: () => showAppUpdateDialog(
                      context,
                      release: res.release!,
                      updateAvailable: false,
                      repoSlug: repo,
                    ),
                  )
                : null,
          ),
        );
      }
      return;
    }

    if (res.status == UpdateCheckStatus.noReleasesYet) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(res.errorMessage ?? 'No releases published yet on GitHub.'),
          backgroundColor: AppTheme.brightOrange,
        ),
      );
      return;
    }

    // Network/API fallback: offer to open GitHub Releases page directly in browser
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(res.errorMessage ?? 'Could not check GitHub Releases.'),
        backgroundColor: AppTheme.brightRed,
        action: SnackBarAction(
          label: 'Open Releases',
          textColor: Colors.white,
          onPressed: () => launchUrl(
            Uri.parse('https://github.com/$repo/releases/latest'),
            mode: LaunchMode.externalApplication,
          ),
        ),
      ),
    );
  }

  void _toggleTheme() {
    final isDark = themeNotifier.value == ThemeMode.dark;
    final newMode = isDark ? ThemeMode.light : ThemeMode.dark;
    themeNotifier.value = newMode;
    widget.storage.saveThemeModeString(newMode == ThemeMode.dark ? 'dark' : 'light');
    setState(() {});
  }

  // --- Requirement 1: Manual Cloud Sync Trigger ---
  Future<void> _triggerCloudSync() async {
    AppTheme.triggerHaptic(_settings.hapticIntensity);
    final success = await _cloudSync.syncNow(widget.storage);
    if (!mounted) return;

    AudioService().playDoneSound();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(success ? Icons.cloud_done_rounded : Icons.cloud_off_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(child: Text(success ? '☁️ Cloud Sync Complete! All flatmates synchronized.' : '⚠️ Sync offline. Staged for retry.')),
          ],
        ),
        backgroundColor: success ? AppTheme.brightGreen : AppTheme.brightRed,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // --- Offline Local Snapshot Backup & Recovery Vault ---
  Future<void> _createLocalBackup() async {
    AppTheme.triggerHaptic(_settings.hapticIntensity);
    final success = await widget.storage.createLocalSnapshotBackup();
    if (!mounted) return;
    _load();
    if (success) {
      AudioService().playDoneSound();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.save_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(
                child: Text('💾 Local snapshot created! All 24 data modules backed up safely on this device.'),
              ),
            ],
          ),
          backgroundColor: AppTheme.brightGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _restoreLocalBackup() async {
    if (!(widget.storage.getLoggedInMember()?.isAdmin ?? false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can restore from backup snapshots!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final verified = await _verifyPrivacyShield('Admin Authentication to Restore Local Snapshot');
    if (!verified || !mounted) return;

    final backupTime = _localBackupTime ?? 'Saved Snapshot';
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.brightOrange),
            SizedBox(width: 8),
            Text('Restore Snapshot?'),
          ],
        ),
        content: Text(
          'This will overwrite current data on this device with the offline snapshot created on:\n\n'
          '🕒 $backupTime\n\n'
          'All flatmates, catalogue items, financial records, and chore logs will be restored to that snapshot, and pushed across all connected devices.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightGreen),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore Everything', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    final success = await widget.storage.restoreLocalSnapshotBackup();
    if (!mounted) return;

    if (success) {
      await _cloudSync.syncNow(widget.storage, pushFirst: true);
      _load();
      AudioService().playDoneSound();
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.restore_rounded, color: Colors.white, size: 20),
              SizedBox(width: 10),
              Expanded(child: Text('✅ Data restored successfully from snapshot and synced across all devices!')),
            ],
          ),
          backgroundColor: AppTheme.brightGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ No valid local backup found to restore.'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _exportBackupToClipboard() {
    final jsonStr = widget.storage.exportAccommodationJson();
    Clipboard.setData(ClipboardData(text: jsonStr));
    AudioService().playDoneSound();
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.copy_rounded, color: Colors.white, size: 20),
            SizedBox(width: 10),
            Expanded(
              child: Text('📋 Full Accommodation JSON backup copied to clipboard! Save it to your notes or file.'),
            ),
          ],
        ),
        backgroundColor: AppTheme.electricPurple,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showImportJsonDialog() async {
    if (!(widget.storage.getLoggedInMember()?.isAdmin ?? false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can import backup files!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final verified = await _verifyPrivacyShield('Admin Authentication to Import Backup');
    if (!verified || !mounted) return;

    final controller = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import Backup JSON'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Paste a previously copied JSON backup below to restore Flat 104 data:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              maxLines: 7,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
              decoration: InputDecoration(
                hintText: '{"members": [...], "catalogue": [...]}',
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                filled: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.electricPurple),
            onPressed: () async {
              final raw = controller.text.trim();
              if (raw.isEmpty) return;
                            Navigator.pop(ctx);
              final success = await widget.storage.importAccommodationJson(raw, isAuthoritative: true);
              if (!mounted) return;
              if (success) {
                await _cloudSync.syncNow(widget.storage, pushFirst: true);
                _load();
                AudioService().playDoneSound();
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('✅ Successfully restored accommodation from JSON!'),
                    backgroundColor: AppTheme.brightGreen,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('❌ Invalid JSON format or missing required keys.'),
                    backgroundColor: AppTheme.brightRed,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
            },
            child: const Text('Restore Data', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }


  // --- Requirement 2: Privacy Shield Verification ---
  Future<bool> _verifyPrivacyShield(String reason) async {
    if (!_settings.privacyShieldEnabled) return true;
    return await PrivacyShieldDialog.verify(
      context,
      expectedPin: _settings.privacyPin,
      reason: reason,
    );
  }


  // --- Requirement 8: One-Tap Direct WhatsApp or Copy ---
  Future<void> _sendWhatsAppMessage(String phone, String message) async {
    if (_directWhatsAppMode && phone.trim().isNotEmpty) {
      await WhatsAppHelper.openChat(phone: phone, message: message, context: context);
      return;
    }
    await Clipboard.setData(ClipboardData(text: message));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('📋 Copied formatted message for $phone to clipboard!'),
          backgroundColor: AppTheme.brightGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _makeDirectPhoneCall(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$clean');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    }
  }

  // --- Requirement 8 & 19: WhatsApp Roster Broadcast ---
  Future<void> _broadcastWhatsAppRoster() async {
    final now = DateTime.now();
    final duties = RotationService.getDutiesForDate(now, _members);
    final kName = duties.kitchenMember?.name ?? 'Unassigned';
    final lNames = duties.laundryMembers.map((m) => m.name).join(' & ');
    final b1Name = (duties.bathroom1Member ?? RotationService.getWeeklyBathroomCleaner(1, now, _members))?.name;
    final b2Name = (duties.bathroom2Member ?? RotationService.getWeeklyBathroomCleaner(2, now, _members))?.name;
    final r1Name = (duties.room1Member ?? RotationService.getWeeklyRoomCleaner(1, now, _members))?.name;
    final r2Name = (duties.room2Member ?? RotationService.getWeeklyRoomCleaner(2, now, _members))?.name;
    final r3Name = (duties.room3Member ?? RotationService.getWeeklyRoomCleaner(3, now, _members))?.name;

    final buffer = StringBuffer();
    buffer.writeln('🏠 *MAXWIN 104 - Daily Duty Roster*');
    buffer.writeln('📅 *Date:* ${now.day}/${now.month}/${now.year}');
    buffer.writeln('');
    buffer.writeln('🍳 *Kitchen Duty:* $kName');
    buffer.writeln('🧺 *Laundry Turn:* $lNames');
    if (b1Name != null) buffer.writeln('🚿 *Bathroom 1 (This Week):* $b1Name');
    if (b2Name != null) buffer.writeln('🚿 *Bathroom 2 (This Week):* $b2Name');
    if (r1Name != null) buffer.writeln('🛏️ *Room 1 (This Week):* $r1Name');
    if (r2Name != null) buffer.writeln('🛏️ *Room 2 (This Week):* $r2Name');
    if (r3Name != null) buffer.writeln('🛏️ *Room 3 (This Week):* $r3Name');
    buffer.writeln('');
    buffer.writeln('Thanks in Advance! Please clean responsibly.');

    await WhatsAppHelper.openChat(message: buffer.toString(), context: context);
  }

  void _testDutyReminder() {
    AudioService().playDoneSound();
    AppTheme.triggerHaptic('heavy');
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Row(
          children: [
            Icon(Icons.alarm_on_rounded, color: Colors.white, size: 22),
            SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('⏰ MAXWIN 104 Duty Alert', style: TextStyle(fontWeight: FontWeight.bold)),
                  Text('Hi! Friendly reminder: Today is your cleaning turn. Please check the roster.', style: TextStyle(fontSize: 11.5)),
                ],
              ),
            ),
          ],
        ),
        backgroundColor: AppTheme.brightCyan,
        duration: Duration(seconds: 4),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }


  void _testSoundAndHaptic() {
    AppTheme.triggerHaptic(_settings.hapticIntensity);
    final isMuted = _settings.soundChimeTone == 'Mute';
    AudioService().setSoundEnabled(!isMuted);
    if (!isMuted) {
      AudioService().playDoneSound();
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          isMuted
              ? '🔇 Sound FX is muted (${_settings.hapticIntensity} haptic triggered).'
              : '🔊 Played ${_settings.soundChimeTone} with ${_settings.hapticIntensity} haptic feedback!',
        ),
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppTheme.brightCyan,
      ),
    );
  }


  // --- Cloud Sync Guide Dialog ---
  void _showCloudSyncGuideDialog() {
    final isDark = AppTheme.isDark(context);
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceColor(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Row(
          children: [
            const Icon(Icons.menu_book_rounded, color: AppTheme.brightCyan, size: 22),
            const SizedBox(width: 8),
            Text(
              'Live Cloud Sync Guide',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
              ),
            ),
          ],
        ),
        content: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'How to connect all staff phones to sync in real time:',
                style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              _buildGuideStep(
                step: '1',
                title: 'Option A: Free Firebase (Recommended & Easiest)',
                description:
                    '1. Go to console.firebase.google.com and create a project (e.g. maxwin104-sync).\n'
                    '2. Click "Realtime Database" -> Create Database -> Start in test mode.\n'
                    '3. Copy the URL and add "/maxwin104.json" at the end:\n'
                    'https://<your-project>-default-rtdb.firebaseio.com/maxwin104.json\n'
                    '4. Paste it in "Configure Cloud URL" in this app and tap Test & Save.',
              ),
              const SizedBox(height: 10),
              _buildGuideStep(
                step: '2',
                title: 'Option B: Supabase / Custom REST / JSONBin',
                description:
                    'You can use any free JSON endpoint (such as Supabase REST table or JSONBin.io). Enter the URL and it will push & pull live data automatically.',
              ),
              const SizedBox(height: 10),
              _buildGuideStep(
                step: '3',
                title: 'Share with All Flatmates',
                description:
                    'Once saved, share the exact same Endpoint URL with all staff members. As soon as they enter it in their Settings, every phone syncs instantly whenever someone ticks chores, records expenses, or updates rotations!',
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got It', style: TextStyle(fontWeight: FontWeight.bold, color: AppTheme.brightCyan)),
          ),
        ],
      ),
    );
  }


  Widget _buildGuideStep({required String step, required String title, required String description}) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppTheme.brightCyan.withOpacity(0.08),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.brightCyan.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 10,
                backgroundColor: AppTheme.brightCyan,
                child: Text(step, style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: Colors.black)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.brightCyan)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(description, style: const TextStyle(fontSize: 11, height: 1.35)),
        ],
      ),
    );
  }


  // --- Configure Cloud Sync Dialog ---
  void _showCloudSyncConfigDialog() async {
    if (!_isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can configure the Cloud Sync Endpoint!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final verified = await _verifyPrivacyShield('Admin Authentication to configure Cloud Sync');
    if (!verified || !mounted) return;

        final isDark = AppTheme.isDark(context);
    final endpointCtrl = TextEditingController(text: _settings.cloudSyncEndpoint);
    final codeCtrl = TextEditingController(text: _cloudSync.cloudRoomCode);
    bool isTesting = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surfaceColor(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Row(
            children: [
              const Icon(Icons.settings_ethernet_rounded, color: AppTheme.brightCyan, size: 22),
              const SizedBox(width: 8),
              Text(
                'Configure Live Cloud Sync',
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Connect Firebase Realtime DB, Supabase, or REST endpoint to sync across all flatmate devices:',
                  style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Accommodation Sync Code',
                    hintText: 'MAXWIN-104',
                    prefixIcon: Icon(Icons.tag_rounded, size: 18),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: endpointCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Cloud Endpoint URL (REST / Firebase / Supabase)',
                    hintText: 'https://<project>.firebaseio.com/sync.json',
                    prefixIcon: Icon(Icons.link_rounded, size: 18),
                  ),
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.brightCyan,
                      side: BorderSide(color: AppTheme.brightCyan.withOpacity(0.5)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                    ),
                    onPressed: isTesting
                        ? null
                        : () async {
                            setDialogState(() => isTesting = true);
                            var testUrl = endpointCtrl.text.trim();
                            if (testUrl.isEmpty) {
                              setDialogState(() => isTesting = false);
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('⚠️ Please enter an endpoint URL first')),
                              );
                              return;
                            }
                            if ((testUrl.contains('firebasedatabase.app') || testUrl.contains('firebaseio.com')) &&
                                !testUrl.endsWith('.json')) {
                              while (testUrl.endsWith('/')) {
                                testUrl = testUrl.substring(0, testUrl.length - 1);
                              }
                              testUrl = '$testUrl/maxwin104.json';
                              endpointCtrl.text = testUrl;
                            }
                            _cloudSync.configure(roomCode: codeCtrl.text.trim(), endpoint: testUrl);
                            final success = await _cloudSync.syncNow(widget.storage);
                            setDialogState(() => isTesting = false);
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(success ? '✅ Cloud Sync test succeeded! Connected.' : '⚠️ Connection failed. Please check the URL.'),
                                  backgroundColor: success ? AppTheme.brightGreen : AppTheme.brightRed,
                                ),
                              );
                            }
                          },
                    icon: isTesting
                        ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.brightCyan))
                        : const Icon(Icons.speed_rounded, size: 16),
                    label: Text(isTesting ? 'Testing connection...' : 'Test Connection Now'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel', style: TextStyle(color: AppTheme.mutedSlate)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.brightCyan,
                foregroundColor: Colors.black,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
              ),
              onPressed: () async {
                final newCode = codeCtrl.text.trim().isEmpty ? 'MAXWIN-104' : codeCtrl.text.trim();
                var newEndpoint = endpointCtrl.text.trim();
                if ((newEndpoint.contains('firebasedatabase.app') || newEndpoint.contains('firebaseio.com')) &&
                    !newEndpoint.endsWith('.json')) {
                  while (newEndpoint.endsWith('/')) {
                    newEndpoint = newEndpoint.substring(0, newEndpoint.length - 1);
                  }
                  newEndpoint = '$newEndpoint/maxwin104.json';
                }
                _cloudSync.configure(roomCode: newCode, endpoint: newEndpoint);

                final updated = _settings.copyWith(
                  cloudAccommodationCode: newCode,
                  cloudSyncEndpoint: newEndpoint,
                  cloudSyncStatus: 'Live Synchronized (Code: $newCode)',
                );
                await widget.storage.saveSettings(updated);
                await _cloudSync.syncNow(widget.storage);
                _load();
                if (ctx.mounted) Navigator.pop(ctx);
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('✅ Cloud Sync configuration saved!')),
                );
              },
              child: const Text('Save & Sync', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }


  ({List<Member> active, List<Member> vacation}) _splitActiveFromOffset(
    List<Member> sortedMembers,
    int offset,
  ) {
    var active = sortedMembers.where((m) => !m.isOnVacation).toList();
    var vacation = sortedMembers.where((m) => m.isOnVacation).toList();
    if (active.isEmpty && sortedMembers.isNotEmpty) {
      active = List<Member>.from(sortedMembers);
      vacation = [];
    }
    if (active.isNotEmpty) {
      final start = offset % active.length;
      active = [...active.sublist(start), ...active.sublist(0, start)];
    }
    return (active: active, vacation: vacation);
  }

  List<Member> _assignOrderPreservingVacation({
    required List<Member> orderedActive,
    required List<Member> vacationMembers,
    required int offset,
    required int Function(Member) getIndex,
    required Member Function(Member, int) withIndex,
  }) {
    final total = orderedActive.length + vacationMembers.length;
    if (total == 0) return const [];
    final occupied = <int>{};
    final result = <Member>[];

    // Hold existing slots for vacationing staff so they return to the same spot
    final sortedVac = List<Member>.from(vacationMembers)
      ..sort((a, b) => getIndex(a).compareTo(getIndex(b)));
    for (final v in sortedVac) {
      int slot = getIndex(v).clamp(0, total - 1);
      while (occupied.contains(slot)) {
        slot = (slot + 1) % total;
      }
      occupied.add(slot);
      result.add(withIndex(v, slot));
    }

    final freeSlots = <int>[
      for (int i = 0; i < total; i++)
        if (!occupied.contains(i)) i,
    ];
    final effectiveOffset = freeSlots.isEmpty ? 0 : offset % freeSlots.length;
    for (int v = 0; v < orderedActive.length; v++) {
      final slot = freeSlots[(effectiveOffset + v) % freeSlots.length];
      result.add(withIndex(orderedActive[v], slot));
    }
    return result;
  }

  // --- Edit Duty Rotations Dialog ---
  void _openRotationEditorDialog() async {
    if (!_isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can edit the duty rotation sequences!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final verified = await _verifyPrivacyShield('Admin Authentication to edit Duty Rotations');
    if (!verified || !mounted) return;

    final isDark = AppTheme.isDark(context);
    const cyanAccent = AppTheme.brightCyan;
    final now = DateTime.now();
    final todayDate = DateTime(now.year, now.month, now.day);
    final dayIdx = RotationService.getDayIndex(todayDate);
    final weekIdx = RotationService.getWeekIndex(todayDate);

    final dutyMembers = _members.where((m) => !m.isViewer).toList();
    // Kitchen: split active (rotated so Today = index 0) + vacation preserved
    final sortedKitchenAll = List<Member>.from(dutyMembers)
      ..sort((a, b) => a.kitchenOrderIndex.compareTo(b.kitchenOrderIndex));
    final kitchenSplit = _splitActiveFromOffset(sortedKitchenAll, dayIdx);
    final List<Member> editKitchenActive = kitchenSplit.active;
    final List<Member> editKitchenVacation = kitchenSplit.vacation;

    // Laundry: 7 fixed weekdays (Mon=1 .. Sun=7), supporting 14+ members manually
    final sortedLaundryAll = List<Member>.from(dutyMembers)
      ..sort((a, b) => a.laundryOrderIndex.compareTo(b.laundryOrderIndex));
    final Map<int, List<Member>> editLaundryByDay = {
      for (int d = 1; d <= 7; d++) d: <Member>[],
    };
    for (final m in sortedLaundryAll) {
      final day = RotationService.effectiveLaundryDay(m);
      editLaundryByDay[day]!.add(m);
    }
    const weekdayFullNames = {
      1: 'Monday',
      2: 'Tuesday',
      3: 'Wednesday',
      4: 'Thursday',
      5: 'Friday',
      6: 'Saturday',
      7: 'Sunday',
    };
    const weekdayShort = {
      1: 'Mon',
      2: 'Tue',
      3: 'Wed',
      4: 'Thu',
      5: 'Fri',
      6: 'Sat',
      7: 'Sun',
    };

    // Bathrooms: B1 (offset 0) & B2 (offset 3) rotated so index 0 = THIS WEEK
    final sortedB1All = dutyMembers.where((m) => m.bathroomGroup == 1).toList()
      ..sort((a, b) => a.bathroomOrderIndex.compareTo(b.bathroomOrderIndex));
    final b1Split = _splitActiveFromOffset(sortedB1All, weekIdx);
    List<Member> editBath1Active = b1Split.active;
    List<Member> editBath1Vacation = b1Split.vacation;

    final sortedB2All = dutyMembers.where((m) => m.bathroomGroup == 2).toList()
      ..sort((a, b) => a.bathroomOrderIndex.compareTo(b.bathroomOrderIndex));
    final b2Split = _splitActiveFromOffset(sortedB2All, weekIdx + 3);
    List<Member> editBath2Active = b2Split.active;
    List<Member> editBath2Vacation = b2Split.vacation;

    // Rooms: R1, R2, R3 rotated so index 0 = THIS WEEK
    final roomSplits = {
      for (final r in [1, 2, 3])
        r: _splitActiveFromOffset(
          dutyMembers.where((m) => m.roomNumber == r).toList()
            ..sort((a, b) => a.roomOrderIndex.compareTo(b.roomOrderIndex)),
          weekIdx,
        ),
    };
    final Map<int, List<Member>> editRoomActive = {
      for (final r in [1, 2, 3]) r: roomSplits[r]!.active,
    };
    final Map<int, List<Member>> editRoomVacation = {
      for (final r in [1, 2, 3]) r: roomSplits[r]!.vacation,
    };

    int currentTab = _selectedRotationTab;
    final outerNavBottomInset = MediaQuery.viewPaddingOf(context).bottom;

    Widget buildTeamRotationEditor({
      required String title,
      required Color accentColor,
      required List<Member> activeTeam,
      required List<Member> vacationTeam,
      required List<({String label, int targetGroup})> moveOptions,
      required void Function(void Function()) setModalState,
      required void Function(Member moved, int targetGroup) onMoveToTarget,
    }) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: TextStyle(fontWeight: FontWeight.bold, color: accentColor, fontSize: 13.5)),
              Text(
                '${activeTeam.length + vacationTeam.length} Members',
                style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ...activeTeam.asMap().entries.map((entry) {
            final idx = entry.key;
            final m = entry.value;
            final isThisWeek = idx == 0;
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
              decoration: BoxDecoration(
                color: isThisWeek
                    ? accentColor.withOpacity(0.12)
                    : (isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC)),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isThisWeek ? accentColor : accentColor.withOpacity(0.3),
                  width: isThisWeek ? 1.4 : 1,
                ),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: isThisWeek ? accentColor : accentColor.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      isThisWeek ? 'THIS WK' : 'W+$idx',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.bold,
                        color: isThisWeek ? Colors.white : accentColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  MemberAvatar(member: m, size: 26),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                  ),
                  if (!isThisWeek)
                    InkWell(
                      onTap: () {
                        setModalState(() {
                          final chosen = activeTeam.removeAt(idx);
                          activeTeam.insert(0, chosen);
                        });
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                        margin: const EdgeInsets.only(right: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.brightGreen.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(6),
                          border: Border.all(color: AppTheme.brightGreen.withOpacity(0.4)),
                        ),
                        child: const Text(
                          'Set Now',
                          style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.brightGreen),
                        ),
                      ),
                    ),
                  InkWell(
                    onTap: () {
                      setModalState(() {
                        final newOff = m.offDay == 'Friday' ? 'Sunday' : 'Friday';
                        activeTeam[idx] = m.copyWith(offDay: newOff);
                      });
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                      decoration: BoxDecoration(
                        color: AppTheme.brightOrange.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(m.offDay, style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange)),
                    ),
                  ),
                  const SizedBox(width: 4),
                  ...moveOptions.map((opt) => Padding(
                        padding: const EdgeInsets.only(right: 3),
                        child: InkWell(
                          onTap: () {
                            setModalState(() {
                              final item = activeTeam.removeAt(idx);
                              onMoveToTarget(item, opt.targetGroup);
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
                            decoration: BoxDecoration(
                              color: accentColor.withOpacity(0.15),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(opt.label, style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: accentColor)),
                          ),
                        ),
                      )),
                  IconButton(
                    icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                    color: idx > 0 ? accentColor : AppTheme.mutedSlate.withOpacity(0.3),
                    onPressed: idx > 0
                        ? () {
                            setModalState(() {
                              final item = activeTeam.removeAt(idx);
                              activeTeam.insert(idx - 1, item);
                            });
                          }
                        : null,
                  ),
                  IconButton(
                    icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                    color: idx < activeTeam.length - 1 ? accentColor : AppTheme.mutedSlate.withOpacity(0.3),
                    onPressed: idx < activeTeam.length - 1
                        ? () {
                            setModalState(() {
                              final item = activeTeam.removeAt(idx);
                              activeTeam.insert(idx + 1, item);
                            });
                          }
                        : null,
                  ),
                ],
              ),
            );
          }),
          ...vacationTeam.map((m) {
            return Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppTheme.brightOrange.withOpacity(0.06),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppTheme.brightOrange.withOpacity(0.25)),
              ),
              child: Row(
                children: [
                  const Text('🏖️', style: TextStyle(fontSize: 12)),
                  const SizedBox(width: 6),
                  MemberAvatar(member: m, size: 24),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12)),
                  ),
                  const Text(
                    'Vacation (Spot Kept)',
                    style: TextStyle(fontSize: 10, color: AppTheme.brightOrange, fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            );
          }),
        ],
      );
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final navBottomInset = outerNavBottomInset > MediaQuery.viewPaddingOf(ctx).bottom
                ? outerNavBottomInset
                : MediaQuery.viewPaddingOf(ctx).bottom;
            return SafeArea(
              top: false,
              bottom: false,
              child: Container(
                height: MediaQuery.sizeOf(context).height * 0.90,
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF111018) : Colors.white,
                  borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                  border: Border.all(color: cyanAccent.withOpacity(0.35)),
                ),
                child: Column(
                  children: [
                    // Handle
                    Center(
                      child: Container(
                        width: 40,
                        height: 4,
                        margin: const EdgeInsets.only(top: 10, bottom: 8),
                        decoration: BoxDecoration(
                          color: AppTheme.mutedSlate.withOpacity(0.4),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),

                    // Header
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Row(
                            children: [
                              const Icon(Icons.swap_vert_circle_rounded, color: cyanAccent, size: 22),
                              const SizedBox(width: 8),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Edit Duty Rotations',
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                    ),
                                  ),
                                  Text(
                                    'Today: ${DateFormat('EEEE, dd MMM').format(todayDate)} • Tap "Set Today" or reorder',
                                    style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          IconButton(
                            icon: const Icon(Icons.close_rounded, size: 20),
                            onPressed: () => Navigator.pop(ctx),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 6),

                    // Segmented Tabs
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Container(
                        padding: const EdgeInsets.all(4),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: InkWell(
                                onTap: () => setModalState(() => currentTab = 0),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 7),
                                  decoration: BoxDecoration(
                                    color: currentTab == 0 ? cyanAccent : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '🍳 Kitchen',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: currentTab == 0 ? Colors.black : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => setModalState(() => currentTab = 1),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 7),
                                  decoration: BoxDecoration(
                                    color: currentTab == 1 ? AppTheme.brightGreen : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '🧺 Laundry',
                                      style: TextStyle(
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                        color: currentTab == 1 ? Colors.black : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => setModalState(() => currentTab = 2),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 7),
                                  decoration: BoxDecoration(
                                    color: currentTab == 2 ? AppTheme.brightOrange : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '🚿 Bath',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        color: currentTab == 2 ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            Expanded(
                              child: InkWell(
                                onTap: () => setModalState(() => currentTab = 3),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(vertical: 7),
                                  decoration: BoxDecoration(
                                    color: currentTab == 3 ? AppTheme.brightPurple : Colors.transparent,
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Center(
                                    child: Text(
                                      '🛏️ Rooms',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        color: currentTab == 3 ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Tab Content
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // ------------------- TAB 0: KITCHEN -------------------
                            if (currentTab == 0) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: cyanAccent.withOpacity(0.08),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: cyanAccent.withOpacity(0.25)),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.today_rounded, size: 16, color: cyanAccent),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Row #1 is TODAY\'s kitchen duty. Tap "Set Today" on any member to start rotation from today. Vacation members keep their spot safely.',
                                        style: TextStyle(fontSize: 11, color: cyanAccent, fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              ...editKitchenActive.asMap().entries.map((entry) {
                                final idx = entry.key;
                                final m = entry.value;
                                final turnDate = todayDate.add(Duration(days: idx));
                                final dayLabel = idx == 0
                                    ? 'TODAY'
                                    : idx == 1
                                        ? 'Tomorrow'
                                        : DateFormat('EEE, d MMM').format(turnDate);
                                final isToday = idx == 0;

                                return Container(
                                  margin: const EdgeInsets.only(bottom: 6),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                                  decoration: BoxDecoration(
                                    color: isToday
                                        ? AppTheme.brightGreen.withOpacity(0.11)
                                        : (isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC)),
                                    borderRadius: BorderRadius.circular(12),
                                    border: Border.all(
                                      color: isToday
                                          ? AppTheme.brightGreen
                                          : (isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                                      width: isToday ? 1.4 : 1,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: isToday ? AppTheme.brightGreen : cyanAccent.withOpacity(0.14),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: Text(
                                          dayLabel,
                                          style: TextStyle(
                                            fontSize: 10,
                                            fontWeight: FontWeight.bold,
                                            color: isToday ? Colors.black : cyanAccent,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      MemberAvatar(member: m, size: 28),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            Text(m.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                            Text('Position #${idx + 1}', style: const TextStyle(fontSize: 10, color: AppTheme.mutedSlate)),
                                          ],
                                        ),
                                      ),
                                      if (!isToday)
                                        InkWell(
                                          onTap: () {
                                            setModalState(() {
                                              final item = editKitchenActive.removeAt(idx);
                                              editKitchenActive.insert(0, item);
                                            });
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                                            margin: const EdgeInsets.only(right: 2),
                                            decoration: BoxDecoration(
                                              color: AppTheme.brightGreen.withOpacity(0.15),
                                              borderRadius: BorderRadius.circular(7),
                                              border: Border.all(color: AppTheme.brightGreen.withOpacity(0.45)),
                                            ),
                                            child: const Text(
                                              'Set Today',
                                              style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightGreen),
                                            ),
                                          ),
                                        ),
                                      IconButton(
                                        icon: const Icon(Icons.arrow_upward_rounded, size: 17),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                        color: idx > 0 ? cyanAccent : AppTheme.mutedSlate.withOpacity(0.3),
                                        onPressed: idx > 0
                                            ? () {
                                                setModalState(() {
                                                  final item = editKitchenActive.removeAt(idx);
                                                  editKitchenActive.insert(idx - 1, item);
                                                });
                                              }
                                            : null,
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.arrow_downward_rounded, size: 17),
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                        color: idx < editKitchenActive.length - 1 ? cyanAccent : AppTheme.mutedSlate.withOpacity(0.3),
                                        onPressed: idx < editKitchenActive.length - 1
                                            ? () {
                                                setModalState(() {
                                                  final item = editKitchenActive.removeAt(idx);
                                                  editKitchenActive.insert(idx + 1, item);
                                                });
                                              }
                                            : null,
                                      ),
                                    ],
                                  ),
                                );
                              }),
                              if (editKitchenVacation.isNotEmpty) ...[
                                const SizedBox(height: 8),
                                const Text(
                                  '🏖️ On Vacation (Spot Preserved Until Return)',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                                ),
                                const SizedBox(height: 6),
                                ...editKitchenVacation.map((m) => Container(
                                      margin: const EdgeInsets.only(bottom: 6),
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      decoration: BoxDecoration(
                                        color: AppTheme.brightOrange.withOpacity(0.08),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: AppTheme.brightOrange.withOpacity(0.3)),
                                      ),
                                      child: Row(
                                        children: [
                                          MemberAvatar(member: m, size: 26),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Text(m.name, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 12.5)),
                                          ),
                                          const Text('Skipped • Spot Kept', style: TextStyle(fontSize: 10, color: AppTheme.brightOrange)),
                                        ],
                                      ),
                                    )),
                              ],
                            ],

                            // ------------------- TAB 1: LAUNDRY (7 Fixed Weekdays Mon..Sun) -------------------
                            if (currentTab == 1) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: AppTheme.brightGreen.withOpacity(0.08),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.brightGreen.withOpacity(0.25)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.local_laundry_service_rounded, size: 16, color: AppTheme.brightGreen),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Fixed Weekday Jodies (Mon–Sun). Today is ${weekdayFullNames[now.weekday]}. Tap any day badge (M–S) on a member to move their laundry day. Supports 14, 15, 16+ members & never auto-shifts for vacation.',
                                        style: const TextStyle(fontSize: 11, color: AppTheme.brightGreen, fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 10),
                              ...List.generate(7, (i) {
                                final weekday = i + 1; // 1=Mon .. 7=Sun
                                final isToday = weekday == now.weekday;
                                final dayMembers = editLaundryByDay[weekday]!;
                                return Container(
                                  margin: const EdgeInsets.only(bottom: 10),
                                  padding: const EdgeInsets.all(10),
                                  decoration: BoxDecoration(
                                    color: isToday
                                        ? AppTheme.brightGreen.withOpacity(0.08)
                                        : (isDark ? const Color(0xFF17161F) : const Color(0xFFF8FAFC)),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isToday
                                          ? AppTheme.brightGreen
                                          : (isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                                      width: isToday ? 1.5 : 1,
                                    ),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Icon(
                                            Icons.calendar_today_rounded,
                                            size: 14,
                                            color: isToday ? AppTheme.brightGreen : AppTheme.mutedSlate,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            weekdayFullNames[weekday]!,
                                            style: TextStyle(
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13.5,
                                              color: isToday
                                                  ? AppTheme.brightGreen
                                                  : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          if (isToday)
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppTheme.brightGreen,
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: const Text(
                                                'TODAY',
                                                style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Colors.black),
                                              ),
                                            ),
                                          const Spacer(),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: AppTheme.mutedSlate.withOpacity(0.14),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              dayMembers.length == 2
                                                  ? '2 Members (Pair)'
                                                  : '${dayMembers.length} ${dayMembers.length == 1 ? 'Member' : 'Members'}',
                                              style: const TextStyle(fontSize: 10, fontWeight: FontWeight.w600, color: AppTheme.mutedSlate),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      if (dayMembers.isEmpty)
                                        const Padding(
                                          padding: EdgeInsets.symmetric(vertical: 6),
                                          child: Text(
                                            'No member assigned to this weekday yet — tap a day chip on any member below.',
                                            style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate, fontStyle: FontStyle.italic),
                                          ),
                                        )
                                      else
                                        ...dayMembers.asMap().entries.map((mEntry) {
                                          final mIdx = mEntry.key;
                                          final m = mEntry.value;
                                          return Container(
                                            margin: const EdgeInsets.only(bottom: 6),
                                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: isDark ? const Color(0xFF1E1D27) : Colors.white,
                                              borderRadius: BorderRadius.circular(10),
                                              border: Border.all(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                                            ),
                                            child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Row(
                                                  children: [
                                                    MemberAvatar(member: m, size: 26),
                                                    const SizedBox(width: 8),
                                                    Expanded(
                                                      child: Row(
                                                        children: [
                                                          Flexible(
                                                            child: Text(
                                                              m.name,
                                                              maxLines: 1,
                                                              overflow: TextOverflow.ellipsis,
                                                              style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                                                            ),
                                                          ),
                                                          if (m.isOnVacation) ...[
                                                            const SizedBox(width: 6),
                                                            Container(
                                                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                                              decoration: BoxDecoration(
                                                                color: AppTheme.brightOrange.withOpacity(0.15),
                                                                borderRadius: BorderRadius.circular(5),
                                                              ),
                                                              child: const Text(
                                                                '🏖️ Vacation',
                                                                style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                                                              ),
                                                            ),
                                                          ],
                                                        ],
                                                      ),
                                                    ),
                                                    if (dayMembers.length > 1) ...[
                                                      IconButton(
                                                        icon: const Icon(Icons.arrow_upward_rounded, size: 16),
                                                        padding: EdgeInsets.zero,
                                                        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                                        color: mIdx > 0 ? AppTheme.brightGreen : AppTheme.mutedSlate.withOpacity(0.3),
                                                        onPressed: mIdx > 0
                                                            ? () {
                                                                setModalState(() {
                                                                  final moved = dayMembers.removeAt(mIdx);
                                                                  dayMembers.insert(mIdx - 1, moved);
                                                                });
                                                              }
                                                            : null,
                                                      ),
                                                      IconButton(
                                                        icon: const Icon(Icons.arrow_downward_rounded, size: 16),
                                                        padding: EdgeInsets.zero,
                                                        constraints: const BoxConstraints(minWidth: 26, minHeight: 26),
                                                        color: mIdx < dayMembers.length - 1
                                                            ? AppTheme.brightGreen
                                                            : AppTheme.mutedSlate.withOpacity(0.3),
                                                        onPressed: mIdx < dayMembers.length - 1
                                                            ? () {
                                                                setModalState(() {
                                                                  final moved = dayMembers.removeAt(mIdx);
                                                                  dayMembers.insert(mIdx + 1, moved);
                                                                });
                                                              }
                                                            : null,
                                                      ),
                                                    ],
                                                  ],
                                                ),
                                                const SizedBox(height: 6),
                                                SingleChildScrollView(
                                                  scrollDirection: Axis.horizontal,
                                                  child: Row(
                                                    children: List.generate(7, (dIdx) {
                                                      final targetDay = dIdx + 1;
                                                      final isSelectedDay = targetDay == weekday;
                                                      final isDayToday = targetDay == now.weekday;
                                                      return Padding(
                                                        padding: const EdgeInsets.only(right: 4),
                                                        child: InkWell(
                                                          borderRadius: BorderRadius.circular(6),
                                                          onTap: isSelectedDay
                                                              ? null
                                                              : () {
                                                                  setModalState(() {
                                                                    dayMembers.removeAt(mIdx);
                                                                    editLaundryByDay[targetDay]!.add(
                                                                      m.copyWith(laundryDay: targetDay),
                                                                    );
                                                                  });
                                                                },
                                                          child: Container(
                                                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                                            decoration: BoxDecoration(
                                                              color: isSelectedDay
                                                                  ? AppTheme.brightGreen
                                                                  : (isDayToday
                                                                      ? AppTheme.brightCyan.withOpacity(0.12)
                                                                      : (isDark ? const Color(0xFF14131B) : const Color(0xFFF1F5F9))),
                                                              borderRadius: BorderRadius.circular(6),
                                                              border: Border.all(
                                                                color: isSelectedDay
                                                                    ? AppTheme.brightGreen
                                                                    : (isDayToday
                                                                        ? AppTheme.brightCyan.withOpacity(0.45)
                                                                        : AppTheme.mutedSlate.withOpacity(0.25)),
                                                              ),
                                                            ),
                                                            child: Text(
                                                              weekdayShort[targetDay]!,
                                                              style: TextStyle(
                                                                fontSize: 10,
                                                                fontWeight: FontWeight.bold,
                                                                color: isSelectedDay
                                                                    ? Colors.black
                                                                    : (isDayToday ? AppTheme.brightCyan : AppTheme.mutedSlate),
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      );
                                                    }),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        }),
                                    ],
                                  ),
                                );
                              }),
                            ],

                            // ------------------- TAB 2: BATHROOMS -------------------
                            if (currentTab == 2) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: AppTheme.royalBlue.withOpacity(0.08),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.royalBlue.withOpacity(0.25)),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.info_outline_rounded, size: 16, color: AppTheme.royalBlue),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        'Weekly off-day cleaning (Fri/Sun). Row #1 (THIS WK) cleans this week; tap "Set Now" to start from this week.',
                                        style: TextStyle(fontSize: 11, color: AppTheme.royalBlue, fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              buildTeamRotationEditor(
                                title: '🚿 Bathroom 1 Team',
                                accentColor: AppTheme.royalBlue,
                                activeTeam: editBath1Active,
                                vacationTeam: editBath1Vacation,
                                moveOptions: const [(label: '→ B2', targetGroup: 2)],
                                setModalState: setModalState,
                                onMoveToTarget: (moved, _) {
                                  final upd = moved.copyWith(bathroomGroup: 2);
                                  if (upd.isOnVacation) {
                                    editBath2Vacation.add(upd);
                                  } else {
                                    editBath2Active.add(upd);
                                  }
                                },
                              ),
                              const SizedBox(height: 12),
                              buildTeamRotationEditor(
                                title: '🚿 Bathroom 2 Team',
                                accentColor: cyanAccent,
                                activeTeam: editBath2Active,
                                vacationTeam: editBath2Vacation,
                                moveOptions: const [(label: '← B1', targetGroup: 1)],
                                setModalState: setModalState,
                                onMoveToTarget: (moved, _) {
                                  final upd = moved.copyWith(bathroomGroup: 1);
                                  if (upd.isOnVacation) {
                                    editBath1Vacation.add(upd);
                                  } else {
                                    editBath1Active.add(upd);
                                  }
                                },
                              ),
                            ],

                            // ------------------- TAB 3: ROOMS (R1 / R2 / R3) -------------------
                            if (currentTab == 3) ...[
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                decoration: BoxDecoration(
                                  color: AppTheme.brightPurple.withOpacity(0.08),
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(color: AppTheme.brightPurple.withOpacity(0.25)),
                                ),
                                child: const Row(
                                  children: [
                                    Icon(Icons.bedroom_parent_rounded, size: 16, color: AppTheme.brightPurple),
                                    SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        '3 Rooms weekly off-day rotation (Fri/Sun). Row #1 (THIS WK) cleans this week; tap R1/R2/R3 badges to move members between rooms.',
                                        style: TextStyle(fontSize: 11, color: AppTheme.brightPurple, fontWeight: FontWeight.w500),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              for (final rNum in [1, 2, 3]) ...[
                                buildTeamRotationEditor(
                                  title: '🛏️ Room $rNum Team',
                                  accentColor: rNum == 1
                                      ? AppTheme.royalBlue
                                      : rNum == 2
                                          ? cyanAccent
                                          : AppTheme.brightPurple,
                                  activeTeam: editRoomActive[rNum]!,
                                  vacationTeam: editRoomVacation[rNum]!,
                                  moveOptions: [
                                    for (final t in [1, 2, 3])
                                      if (t != rNum) (label: '→ R$t', targetGroup: t),
                                  ],
                                  setModalState: setModalState,
                                  onMoveToTarget: (moved, targetRoom) {
                                    final upd = moved.copyWith(roomNumber: targetRoom);
                                    if (upd.isOnVacation) {
                                      editRoomVacation[targetRoom]!.add(upd);
                                    } else {
                                      editRoomActive[targetRoom]!.add(upd);
                                    }
                                  },
                                ),
                                const SizedBox(height: 12),
                              ],
                            ],
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                    ),

                    // Bottom Action Bar (with explicit Android navigation bar inset clearance)
                    Container(
                      padding: EdgeInsets.fromLTRB(16, 12, 16, navBottomInset + 14),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF181720) : Colors.white,
                        border: Border(top: BorderSide(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder)),
                      ),
                      child: Row(
                        children: [
                          TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('Cancel', style: TextStyle(color: AppTheme.mutedSlate)),
                          ),
                          const Spacer(),
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: cyanAccent,
                              foregroundColor: Colors.black,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                            ),
                            onPressed: () async {
                              final Map<String, Member> memberMap = {for (final m in _members) m.id: m};

                              // Save Kitchen indices preserving vacation spots so row 0 = TODAY
                              final updatedKitchen = _assignOrderPreservingVacation(
                                orderedActive: editKitchenActive,
                                vacationMembers: editKitchenVacation,
                                offset: dayIdx,
                                getIndex: (m) => m.kitchenOrderIndex,
                                withIndex: (m, idx) => m.copyWith(kitchenOrderIndex: idx),
                              );
                              for (final m in updatedKitchen) {
                                if (memberMap.containsKey(m.id)) {
                                  memberMap[m.id] = memberMap[m.id]!.copyWith(kitchenOrderIndex: m.kitchenOrderIndex);
                                }
                              }

                              // Save Fixed Weekday Laundry (Mon=1 .. Sun=7) manually
                              int laundryIdx = 0;
                              for (int day = 1; day <= 7; day++) {
                                for (final m in editLaundryByDay[day]!) {
                                  if (memberMap.containsKey(m.id)) {
                                    memberMap[m.id] = memberMap[m.id]!.copyWith(
                                      laundryOrderIndex: laundryIdx++,
                                      laundryDay: day,
                                    );
                                  }
                                }
                              }

                              // Save Bathrooms preserving vacation spots so row 0 = THIS WEEK
                              final updatedB1 = _assignOrderPreservingVacation(
                                orderedActive: editBath1Active,
                                vacationMembers: editBath1Vacation,
                                offset: weekIdx,
                                getIndex: (m) => m.bathroomOrderIndex,
                                withIndex: (m, idx) => m.copyWith(bathroomGroup: 1, bathroomOrderIndex: idx),
                              );
                              for (final m in updatedB1) {
                                if (memberMap.containsKey(m.id)) {
                                  memberMap[m.id] = memberMap[m.id]!.copyWith(
                                    bathroomGroup: 1,
                                    bathroomOrderIndex: m.bathroomOrderIndex,
                                    offDay: m.offDay,
                                  );
                                }
                              }

                              final updatedB2 = _assignOrderPreservingVacation(
                                orderedActive: editBath2Active,
                                vacationMembers: editBath2Vacation,
                                offset: weekIdx + 3,
                                getIndex: (m) => m.bathroomOrderIndex,
                                withIndex: (m, idx) => m.copyWith(bathroomGroup: 2, bathroomOrderIndex: idx),
                              );
                              for (final m in updatedB2) {
                                if (memberMap.containsKey(m.id)) {
                                  memberMap[m.id] = memberMap[m.id]!.copyWith(
                                    bathroomGroup: 2,
                                    bathroomOrderIndex: m.bathroomOrderIndex,
                                    offDay: m.offDay,
                                  );
                                }
                              }

                              // Save Rooms 1, 2, 3 preserving vacation spots so row 0 = THIS WEEK
                              for (final rNum in [1, 2, 3]) {
                                final updatedRoom = _assignOrderPreservingVacation(
                                  orderedActive: editRoomActive[rNum]!,
                                  vacationMembers: editRoomVacation[rNum]!,
                                  offset: weekIdx,
                                  getIndex: (m) => m.roomOrderIndex,
                                  withIndex: (m, idx) => m.copyWith(roomNumber: rNum, roomOrderIndex: idx),
                                );
                                for (final m in updatedRoom) {
                                  if (memberMap.containsKey(m.id)) {
                                    memberMap[m.id] = memberMap[m.id]!.copyWith(
                                      roomNumber: rNum,
                                      roomOrderIndex: m.roomOrderIndex,
                                      offDay: m.offDay,
                                    );
                                  }
                                }
                              }

                              final updatedList = memberMap.values.toList();
                              await widget.storage.saveMembers(updatedList);
                              await _cloudSync.syncNow(widget.storage, pushFirst: true);

                              if (ctx.mounted) Navigator.pop(ctx);
                              _load();

                              if (mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('✅ Duties rotation sequences updated! All rosters recalculated.'),
                                    backgroundColor: AppTheme.brightCyan,
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            },
                            icon: const Icon(Icons.check_circle_rounded, size: 18),
                            label: const Text('Save Rotation Order', style: TextStyle(fontWeight: FontWeight.bold)),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }


  // --- Edit Company Settings Dialog (Admin Only) ---
  void _editCompanySettings() async {
    if (!_isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can modify Accommodation Rules!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final verified = await _verifyPrivacyShield('Admin Authentication to edit Accommodation Settings');
    if (!verified) return;
    if (!mounted) return;

    final nameCtrl = TextEditingController(text: _settings.companyName);
    final allowanceCtrl = TextEditingController(text: _settings.allowancePerMember.toStringAsFixed(0));
    final isDark = AppTheme.isDark(context);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceColor(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Company Accommodation Settings',
          style: TextStyle(
            fontFamily: 'Poppins',
            fontSize: 17,
            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              style: TextStyle(color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
              decoration: const InputDecoration(labelText: 'Company Name'),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: allowanceCtrl,
              keyboardType: TextInputType.number,
              style: TextStyle(color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
              decoration: InputDecoration(
                labelText: 'Allowance per member (${_settings.currency})',
                hintText: '250',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          RippleSaveButton(
            label: 'Save',
            color: AppTheme.brightCyan,
            onSave: () async {
              final newAllowance = double.tryParse(allowanceCtrl.text.trim()) ?? 250.0;
              final updated = _settings.copyWith(
                companyName: nameCtrl.text.trim().isNotEmpty ? nameCtrl.text.trim() : _settings.companyName,
                allowancePerMember: newAllowance,
              );
              await widget.storage.saveSettings(updated);
              await _cloudSync.syncNow(widget.storage, pushFirst: true);
              _load();
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }


  // --- Edit Company Bank Details Dialog (Admin Only) ---
  void _editCompanyBankDetailsDialog() async {
    if (!_isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can edit accommodation bank details!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final verified = await _verifyPrivacyShield('Admin Authentication to edit Bank & Repayment Details');
    if (!verified) return;
    if (!mounted) return;

    final holderCtrl = TextEditingController(text: _settings.companyBankHolder);
    final ibanCtrl = TextEditingController(text: _settings.companyBankIban);
    final aaniCtrl = TextEditingController(text: _settings.companyBankAani);
    final isDark = AppTheme.isDark(context);

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceColor(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Accommodation Bank Account (Nawas)',
          style: TextStyle(fontFamily: 'Poppins', fontSize: 16, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
        ),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: holderCtrl,
                style: TextStyle(color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                decoration: const InputDecoration(labelText: 'Beneficiary Name', hintText: 'Nawas (Admin Repayment)'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ibanCtrl,
                style: TextStyle(color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                decoration: const InputDecoration(labelText: 'UAE IBAN Number', hintText: 'AE28...'),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: aaniCtrl,
                style: TextStyle(color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                decoration: const InputDecoration(labelText: 'AANI Registered Mobile', hintText: '+971 50 ...'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          RippleSaveButton(
            label: 'Save Bank Details',
            color: AppTheme.brightCyan,
            onSave: () async {
              final updated = _settings.copyWith(
                companyBankHolder: holderCtrl.text.trim().isNotEmpty ? holderCtrl.text.trim() : _settings.companyBankHolder,
                companyBankIban: ibanCtrl.text.trim().isNotEmpty ? ibanCtrl.text.trim() : _settings.companyBankIban,
                companyBankAani: aaniCtrl.text.trim().isNotEmpty ? aaniCtrl.text.trim() : _settings.companyBankAani,
              );
              await widget.storage.saveSettings(updated);
              await _cloudSync.syncNow(widget.storage, pushFirst: true);
              _load();
              if (ctx.mounted) Navigator.pop(ctx);
            },
          ),
        ],
      ),
    );
  }




  // --- Chore History Reset Confirmation (Admin Only) ---
  void _confirmChoreHistoryReset() async {
    if (!_isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can reset Chore History!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final verified = await _verifyPrivacyShield('Admin Authentication to Reset Chore History');
    if (!verified) return;

    _rubberBandKey.currentState?.bounce();

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: AppTheme.surfaceColor(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.restore_rounded, color: AppTheme.brightBlue),
            SizedBox(width: 10),
            Text('Reset Chore Logs?'),
          ],
        ),
        content: const Text(
          'This will clear past chore checkmarks, swap logs, and coverage history. Staff rotations remain active.',
          style: TextStyle(fontSize: 13, color: AppTheme.mutedSlate),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightBlue),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('Reset Logs', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.storage.resetChoreHistory();
      _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('✨ Chore history & logbook cleared!'),
            backgroundColor: AppTheme.brightGreen,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  // --- Factory Reset Confirmation (Admin Only) ---
  void _confirmFactoryReset() async {
    if (!_isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can perform Factory Reset!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final verified = await _verifyPrivacyShield('Admin Authentication to perform Factory Reset');
    if (!verified) return;

    _rubberBandKey.currentState?.bounce();

    if (!mounted) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        backgroundColor: AppTheme.surfaceColor(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: AppTheme.brightRed),
            SizedBox(width: 10),
            Text('Factory Reset Flat 104?'),
          ],
        ),
        content: const Text(
          '⚠️ DANGER: This will reset all accommodation records, expenses, and notes to fresh state.\n\nAll catalogue items and product assets will be preserved.',
          style: TextStyle(fontSize: 13, color: AppTheme.mutedSlate),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(dCtx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightRed),
            onPressed: () => Navigator.pop(dCtx, true),
            child: const Text('CONFIRM FACTORY RESET', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      await widget.storage.factoryResetKeepCatalogueAndAssets();
      _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('🚨 Flat 104 factory reset complete! Fresh start initialized.'),
            backgroundColor: AppTheme.brightRed,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Widget _buildInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontFamily: 'Inter', fontSize: 12.5, color: AppTheme.mutedSlate)),
          Flexible(
            child: Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: 'Inter', fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }


  // =========================================================================
  // FIX IMAGE 6: Robust Accordion Section without 1-Character Text Collapse Glitch!
  // Uses ClipRect + AnimatedSize with width: double.infinity.
  // =========================================================================
  Widget _buildAccordionSection({
    required String key,
    required IconData icon,
    required Color iconColor,
    required String title,
    required String subtitle,
    required Widget child,
    Widget? headerTrailing,
    bool isAdminSection = false,
  }) {
    final isExpanded = _expandedSections[key] ?? false;
    final isDark = AppTheme.isDark(context);

    Widget cardContent = Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isExpanded ? iconColor.withOpacity(0.5) : AppTheme.borderColor(context),
          width: isExpanded ? 1.4 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap: () {
              if (isAdminSection && !_isAdmin) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('🔒 Section restricted to Admins!'),
                    backgroundColor: AppTheme.brightRed,
                    behavior: SnackBarBehavior.floating,
                  ),
                );
              }
              _toggleSection(key);
            },
            borderRadius: BorderRadius.circular(20),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  AppTheme.neonBadge(
                    icon: icon,
                    color: iconColor,
                    size: 38,
                    iconSize: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                title,
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14.5,
                                  color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                ),
                              ),
                            ),
                            if (isAdminSection && !_isAdmin) ...[
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.brightRed.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(color: AppTheme.brightRed.withOpacity(0.35)),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.lock_rounded, size: 10, color: AppTheme.brightRed),
                                    SizedBox(width: 3),
                                    Text('ADMIN', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: AppTheme.brightRed)),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          subtitle,
                          style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.mutedSlate),
                        ),
                      ],
                    ),
                  ),
                  if (headerTrailing != null) ...[
                    headerTrailing,
                    const SizedBox(width: 8),
                  ],
                  AnimatedRotation(
                    turns: isExpanded ? 0.25 : 0.0,
                    duration: const Duration(milliseconds: 240),
                    child: const Icon(Icons.chevron_right_rounded, color: AppTheme.mutedSlate),
                  ),
                ],
              ),
            ),
          ),

          // Glitch Fix: AnimatedSize with fixed width: double.infinity prevents character-by-character text reflow!
          ClipRect(
            child: AnimatedSize(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeInOutCubic,
              alignment: Alignment.topCenter,
              child: isExpanded
                  ? Container(
                      width: double.infinity,
                      padding: const EdgeInsets.only(left: 16, right: 16, bottom: 16),
                      child: child,
                    )
                  : const SizedBox(width: double.infinity, height: 0),
            ),
          ),
        ],
      ),
    );

    if (isAdminSection) {
      return PulsingNeonBorder(
        pulseColor: iconColor,
        isPulsing: isExpanded,
        child: cardContent,
      );
    }

    return cardContent;
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    // Requirement 6: Bright Cyan Settings Page Accent
    const cyanAccent = AppTheme.brightCyan;
    final isSyncing = _cloudSync.state == CloudSyncState.syncing;
    final now = DateTime.now();
    final todayDuties = RotationService.getDutiesForDate(now, _members);

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        backgroundColor: AppTheme.bg(context),
        elevation: 0,
        title: Row(
          children: [
            AppTheme.neonBadge(
              icon: Icons.settings_rounded,
              color: cyanAccent,
              size: 32,
              iconSize: 17,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Settings & Rules',
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w700,
                    fontSize: 18,
                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: MorphingThemeSwitch(isDark: isDark, onToggle: _toggleTheme),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        children: [
          // Flatmate Profile Header with Bright Cyan Glow
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF13121A).withOpacity(0.9) : Colors.white.withOpacity(0.9),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: cyanAccent.withOpacity(0.4), width: 1.4),
              boxShadow: [
                BoxShadow(color: cyanAccent.withOpacity(0.15), blurRadius: 18, spreadRadius: 1),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    GestureDetector(
                      onTap: _currentMember == null
                          ? null
                          : () => MemberPhotoEditor.editAndSaveMemberPhoto(
                                context: context,
                                storage: widget.storage,
                                target: _currentMember!,
                                onSaved: () {
                                  if (mounted) _load();
                                },
                              ),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          AvatarSpotlightOrbit(
                            orbitColor: cyanAccent,
                            size: 54,
                            child: MemberAvatar(member: _currentMember, size: 52),
                          ),
                          Positioned(
                            right: -2,
                            bottom: -2,
                            child: Container(
                              padding: const EdgeInsets.all(3.5),
                              decoration: BoxDecoration(
                                color: cyanAccent,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: isDark ? const Color(0xFF13121A) : Colors.white,
                                  width: 1.5,
                                ),
                              ),
                              child: const Icon(Icons.camera_alt_rounded, size: 10, color: Colors.black),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                _currentMember?.name ?? 'Flatmate',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: (_isAdmin
                                          ? AppTheme.emeraldGreen
                                          : (_currentMember?.isViewer == true ? AppTheme.electricPurple : cyanAccent))
                                      .withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(6),
                                  border: Border.all(
                                    color: (_isAdmin
                                            ? AppTheme.emeraldGreen
                                            : (_currentMember?.isViewer == true ? AppTheme.electricPurple : cyanAccent))
                                        .withOpacity(0.4),
                                  ),
                                ),
                                child: Text(
                                  _isAdmin
                                      ? 'ADMIN'
                                      : (_currentMember?.isViewer == true ? 'VIEWER' : 'FLATMATE'),
                                  style: TextStyle(
                                    fontSize: 9,
                                    fontWeight: FontWeight.bold,
                                    color: _isAdmin
                                        ? AppTheme.emeraldGreen
                                        : (_currentMember?.isViewer == true ? AppTheme.electricPurple : cyanAccent),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _currentMember?.isViewer == true
                                ? 'View-Only Member • Excluded from chores & budget'
                                : 'Bathroom ${_currentMember?.bathroomGroup} • Day off: ${_currentMember?.offDay}',
                            style: const TextStyle(fontSize: 11.5, color: AppTheme.mutedSlate),
                          ),
                          if (_currentMember?.isOnVacation == true)
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: AppTheme.brightOrange.withOpacity(0.15),
                                borderRadius: BorderRadius.circular(6),
                                border: Border.all(color: AppTheme.brightOrange.withOpacity(0.4)),
                              ),
                              child: const Text('🏖️ Currently on Vacation (Off-Duty)', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange)),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (_currentMember != null) ...[
                      InkWell(
                        onTap: () => MemberPhotoEditor.editAndSaveMemberPhoto(
                          context: context,
                          storage: widget.storage,
                          target: _currentMember!,
                          onSaved: () {
                            if (mounted) _load();
                          },
                        ),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: cyanAccent.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: cyanAccent.withOpacity(0.35)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.camera_alt_outlined, size: 14, color: cyanAccent),
                              SizedBox(width: 5),
                              Text('Change Photo', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: cyanAccent)),
                            ],
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => MemberPhotoEditor.showChangePinDialog(
                          context: context,
                          storage: widget.storage,
                          target: _currentMember!,
                          currentMember: _currentMember,
                          onSaved: () {
                            if (mounted) _load();
                          },
                        ),
                        borderRadius: BorderRadius.circular(10),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                          decoration: BoxDecoration(
                            color: AppTheme.electricPurple.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: AppTheme.electricPurple.withOpacity(0.35)),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.pin_rounded, size: 14, color: AppTheme.electricPurple),
                              SizedBox(width: 5),
                              Text('Change PIN', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.electricPurple)),
                            ],
                          ),
                        ),
                      ),
                    ],
                    InkWell(
                      onTap: _switchUser,
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: cyanAccent.withOpacity(0.6)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.swap_horiz_rounded, size: 15, color: cyanAccent),
                            SizedBox(width: 4),
                            Text('Switch', style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.bold, color: cyanAccent)),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // =========================================================================
          // REQUIREMENT 1: Multi-Device Cloud Sync (Real Sync with Room Code MAXWIN-104)
          // =========================================================================
          GradientShimmerCard(
            isShimmering: isSyncing,
            child: _buildAccordionSection(
              key: 'sync',
              icon: Icons.cloud_sync_rounded,
              iconColor: AppTheme.brightBlue,
              title: 'Multi-Device Cloud Sync',
              subtitle: 'Code: ${_cloudSync.cloudRoomCode} • Live sync across 12 phones',
              headerTrailing: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: (isSyncing ? AppTheme.brightOrange : AppTheme.brightGreen).withOpacity(0.15),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: (isSyncing ? AppTheme.brightOrange : AppTheme.brightGreen).withOpacity(0.35)),
                ),
                child: Text(
                  isSyncing ? 'SYNCING...' : 'ONLINE',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    color: isSyncing ? AppTheme.brightOrange : AppTheme.brightGreen,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildInfoRow('Cloud Sync Engine:', 'Active Live Background Sync'),
                  _buildInfoRow('Accommodation Sync Code:', _cloudSync.cloudRoomCode),
                  _buildInfoRow('Active Members:', '${_members.length} Flatmates'),
                  _buildInfoRow('Cloud Endpoint:', _settings.cloudSyncEndpoint.isNotEmpty ? _settings.cloudSyncEndpoint : 'Built-in Simulated Engine'),
                  _buildInfoRow('Last Synchronized:', _settings.lastSyncedTime ?? 'Just now'),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.brightBlue,
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 11),
                          ),
                          onPressed: isSyncing ? null : _triggerCloudSync,
                          icon: isSyncing
                              ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                              : const Icon(Icons.sync_rounded, size: 18),
                          label: Text(
                            isSyncing ? 'Syncing...' : 'Sync Now',
                            style: const TextStyle(fontWeight: FontWeight.bold),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.brightBlue,
                          side: const BorderSide(color: AppTheme.brightBlue),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 10),
                        ),
                        onPressed: () {
                          final json = widget.storage.exportAccommodationJson();
                          Clipboard.setData(ClipboardData(text: json));
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('📋 Accommodation JSON backup copied to clipboard!')),
                          );
                        },
                        icon: const Icon(Icons.copy_all_rounded, size: 16),
                        label: const Text('Export JSON', style: TextStyle(fontSize: 11)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: cyanAccent,
                            side: BorderSide(color: cyanAccent.withOpacity(0.5)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 9),
                          ),
                          onPressed: _showCloudSyncConfigDialog,
                          icon: const Icon(Icons.settings_ethernet_rounded, size: 16),
                          label: const Text('Configure Cloud URL', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.brightOrange,
                          side: BorderSide(color: AppTheme.brightOrange.withOpacity(0.5)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
                        ),
                        onPressed: _showCloudSyncGuideDialog,
                        icon: const Icon(Icons.menu_book_rounded, size: 16),
                        label: const Text('Setup Guide', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          // =========================================================================
          // REQUIREMENT: Offline Local Backup & Recovery Vault
          // Protects all 24 entities against updates, resets, or accidents
          // =========================================================================
          _buildAccordionSection(
            key: 'backup',
            icon: Icons.shield_rounded,
            iconColor: AppTheme.electricPurple,
            title: 'Local Backup & Recovery Vault',
            subtitle: _hasLocalBackup
                ? 'Saved: $_localBackupTime'
                : 'Offline snapshot of all 24 modules',
            headerTrailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: (_hasLocalBackup ? AppTheme.brightGreen : AppTheme.brightOrange).withOpacity(0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: (_hasLocalBackup ? AppTheme.brightGreen : AppTheme.brightOrange).withOpacity(0.35)),
              ),
              child: Text(
                _hasLocalBackup ? 'BACKUP READY' : 'NO BACKUP',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: _hasLocalBackup ? AppTheme.brightGreen : AppTheme.brightOrange,
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.electricPurple.withOpacity(0.2)),
                  ),
                  child: Row(
                    children: [
                      const Icon(Icons.inventory_2_rounded, color: AppTheme.electricPurple, size: 28),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Offline Data Preservation',
                              style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.bold),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              _hasLocalBackup
                                  ? 'Active snapshot: $_localBackupTime\nAll ${_members.length} members, catalogue items, finances, and rotations are safely protected in device memory.'
                                  : 'No local snapshot saved yet. Tap "Create Snapshot" below to protect all your data before making changes.',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11,
                                color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                // Snapshot Action Buttons
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.electricPurple,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _createLocalBackup,
                        icon: const Icon(Icons.save_rounded, size: 18),
                        label: const Text('Create Snapshot', style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: _hasLocalBackup ? AppTheme.brightGreen : Colors.grey.withOpacity(0.3),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _hasLocalBackup ? _restoreLocalBackup : null,
                        icon: const Icon(Icons.restore_rounded, size: 18),
                        label: const Text('Restore Snapshot', style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.bold)),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // JSON Export / Import buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                          side: BorderSide(color: (isDark ? Colors.white24 : Colors.black12)),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _exportBackupToClipboard,
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copy JSON File', style: TextStyle(fontFamily: 'Inter', fontSize: 11.5, fontWeight: FontWeight.w600)),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                          side: BorderSide(color: (isDark ? Colors.white24 : Colors.black12)),
                          padding: const EdgeInsets.symmetric(vertical: 9),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _showImportJsonDialog,
                        icon: const Icon(Icons.file_upload_outlined, size: 16),
                        label: const Text('Restore from JSON', style: TextStyle(fontFamily: 'Inter', fontSize: 11.5, fontWeight: FontWeight.w600)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // =========================================================================
          // REQUIREMENT 3: All 3 Duties Rotation Sequences
          // (Custom rotating order for Kitchen, Laundry, Bathrooms & Rooms)
          // =========================================================================
          _buildAccordionSection(
            key: 'rotation',
            icon: Icons.sync_alt_rounded,
            iconColor: cyanAccent,
            title: 'Duties Rotation Sequences',
            subtitle: 'Rotating order for Kitchen, Laundry, Bathrooms & Rooms',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Segmented tab selector
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _selectedRotationTab = 0),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            decoration: BoxDecoration(
                              color: _selectedRotationTab == 0 ? cyanAccent : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Center(
                              child: Text(
                                '🍳 Kitchen (${_members.where((m) => !m.isViewer).length})',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: _selectedRotationTab == 0 ? Colors.black : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _selectedRotationTab = 1),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            decoration: BoxDecoration(
                              color: _selectedRotationTab == 1 ? AppTheme.brightGreen : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Center(
                              child: Text(
                                '🧺 Laundry',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: _selectedRotationTab == 1 ? Colors.black : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _selectedRotationTab = 2),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            decoration: BoxDecoration(
                              color: _selectedRotationTab == 2 ? AppTheme.brightOrange : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Center(
                              child: Text(
                                '🚿 Bath',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: _selectedRotationTab == 2 ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                      Expanded(
                        child: InkWell(
                          onTap: () => setState(() => _selectedRotationTab = 3),
                          child: Container(
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            decoration: BoxDecoration(
                              color: _selectedRotationTab == 3 ? AppTheme.brightPurple : Colors.transparent,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Center(
                              child: Text(
                                '🛏️ Rooms',
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.bold,
                                  color: _selectedRotationTab == 3 ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: cyanAccent.withOpacity(0.12),
                      foregroundColor: cyanAccent,
                      side: BorderSide(color: cyanAccent.withOpacity(0.4)),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: _openRotationEditorDialog,
                    icon: const Icon(Icons.edit_note_rounded, size: 18),
                    label: const Text(
                      'Edit Rotation Sequences & Order',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                    ),
                  ),
                ),
                const SizedBox(height: 12),

                // TAB 0: Kitchen Cleaning Sequence (1 to 12)
                if (_selectedRotationTab == 0) ...[
                  const Text('🍳 Daily Kitchen Cleaning Order (1 Member / Day):', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ...() {
                    final sortedKitchen = _members.where((m) => !m.isViewer).toList()
                      ..sort((a, b) => a.kitchenOrderIndex.compareTo(b.kitchenOrderIndex));
                    return sortedKitchen.asMap().entries.map((entry) {
                      final idx = entry.key + 1;
                      final m = entry.value;
                      final isTodayTurn = todayDuties.kitchenMember?.id == m.id;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: isTodayTurn ? AppTheme.brightRed.withOpacity(0.12) : (isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC)),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: isTodayTurn ? AppTheme.brightRed : (isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                          ),
                        ),
                        child: Row(
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: BoxDecoration(
                                color: isTodayTurn ? AppTheme.brightRed : AppTheme.mutedSlate.withOpacity(0.2),
                                shape: BoxShape.circle,
                              ),
                              child: Center(
                                child: Text(
                                  '$idx',
                                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: isTodayTurn ? Colors.white : (isDark ? Colors.white : Colors.black)),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            MemberAvatar(member: m, size: 26),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                m.name,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: isTodayTurn ? FontWeight.bold : FontWeight.w600,
                                  color: isTodayTurn ? AppTheme.brightRed : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                ),
                              ),
                            ),
                            if (isTodayTurn)
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.brightRed,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text("TODAY'S TURN", style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: Colors.white)),
                              ),
                          ],
                        ),
                      );
                    });
                  }(),
                ],

                // TAB 1: Laundry Sequence (Fixed Weekday Jodies Mon..Sun)
                if (_selectedRotationTab == 1) ...[
                  const Text('🧺 Weekly Uniform Laundry Schedule (Mon–Sun):', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  ...() {
                    final sortedLaundry = _members.where((m) => !m.isViewer).toList()
                      ..sort((a, b) => a.laundryOrderIndex.compareTo(b.laundryOrderIndex));
                    const days = [
                      (1, 'Monday'),
                      (2, 'Tuesday'),
                      (3, 'Wednesday'),
                      (4, 'Thursday'),
                      (5, 'Friday'),
                      (6, 'Saturday'),
                      (7, 'Sunday'),
                    ];
                    return days.map((entry) {
                      final weekday = entry.$1;
                      final dayName = entry.$2;
                      final isToday = now.weekday == weekday;
                      final assigned = sortedLaundry
                          .where((m) => RotationService.effectiveLaundryDay(m) == weekday)
                          .toList();
                      final pairStr = assigned.isEmpty
                          ? '—'
                          : assigned.map((m) => m.isOnVacation ? '${m.name} (Vac)' : m.name).join(' & ');

                      return Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isToday ? AppTheme.brightGreen.withOpacity(0.12) : (isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC)),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: isToday ? AppTheme.brightGreen : (isDark ? AppTheme.faintBorder : AppTheme.lightBorder)),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              children: [
                                Icon(Icons.calendar_today_rounded, size: 14, color: isToday ? AppTheme.brightGreen : AppTheme.mutedSlate),
                                const SizedBox(width: 8),
                                Text(dayName, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5, color: isToday ? AppTheme.brightGreen : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark))),
                                if (isToday) ...[
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                                    decoration: BoxDecoration(color: AppTheme.brightGreen, borderRadius: BorderRadius.circular(4)),
                                    child: const Text('TODAY', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Colors.black)),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                pairStr,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                textAlign: TextAlign.right,
                                style: TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 12,
                                  color: isToday ? AppTheme.brightGreen : AppTheme.mutedSlate,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    });
                  }(),
                ],

                // TAB 2: Bathroom Teams (6+6)
                if (_selectedRotationTab == 2) ...[
                  const Text('🚿 1 Bathroom - 1 Member Weekly Once Policy:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  const Text('Deep cleaned once per week on shop off-days (Friday & Sunday).', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                  const SizedBox(height: 10),
                  ...() {
                    final b1Sorted = _members.where((m) => !m.isViewer && m.bathroomGroup == 1).toList()
                      ..sort((a, b) => a.bathroomOrderIndex.compareTo(b.bathroomOrderIndex));
                    final b2Sorted = _members.where((m) => !m.isViewer && m.bathroomGroup == 2).toList()
                      ..sort((a, b) => a.bathroomOrderIndex.compareTo(b.bathroomOrderIndex));
                    return [
                      // Bathroom 1
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AppTheme.royalBlue.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.royalBlue.withOpacity(0.35)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('🚿 Bathroom 1 • ${b1Sorted.length} Members', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.royalBlue, fontSize: 13)),
                            const SizedBox(height: 4),
                            Text(
                              b1Sorted.map((m) => '${m.name} (${m.offDay.substring(0, 3)})').join(', '),
                              style: const TextStyle(fontSize: 11.5, height: 1.3),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Bathroom 2
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: cyanAccent.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: cyanAccent.withOpacity(0.35)),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('🚿 Bathroom 2 • ${b2Sorted.length} Members', style: const TextStyle(fontWeight: FontWeight.bold, color: cyanAccent, fontSize: 13)),
                            const SizedBox(height: 4),
                            Text(
                              b2Sorted.map((m) => '${m.name} (${m.offDay.substring(0, 3)})').join(', '),
                              style: const TextStyle(fontSize: 11.5, height: 1.3),
                            ),
                          ],
                        ),
                      ),
                    ];
                  }(),
                ],

                // TAB 3: Room Cleaning Teams (Room 1, Room 2, Room 3)
                if (_selectedRotationTab == 3) ...[
                  const Text('🛏️ Room Cleaning Weekly Order (3 Rooms):', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  const Text('1 member per room cleans once per week on Friday or Sunday off-day.', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                  const SizedBox(height: 10),
                  ...[1, 2, 3].map((rNum) {
                    final rSorted = _members.where((m) => !m.isViewer && m.roomNumber == rNum).toList()
                      ..sort((a, b) => a.roomOrderIndex.compareTo(b.roomOrderIndex));
                    final rColor = rNum == 1 ? AppTheme.royalBlue : (rNum == 2 ? cyanAccent : AppTheme.brightPurple);
                    final thisWeekCleaner = RotationService.getWeeklyRoomCleaner(rNum, now, _members);
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: rColor.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: rColor.withOpacity(0.35)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text('🛏️ Room $rNum • ${rSorted.length} Members', style: TextStyle(fontWeight: FontWeight.bold, color: rColor, fontSize: 13)),
                              if (thisWeekCleaner != null)
                                Text('This Wk: ${thisWeekCleaner.name}', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: rColor)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            rSorted.isEmpty
                                ? 'No members assigned yet.'
                                : rSorted.map((m) => '${m.name} (${m.offDay.substring(0, 3)})').join(', '),
                            style: const TextStyle(fontSize: 11.5, height: 1.3),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ],
            ),
          ),

          // =========================================================================
          // REQUIREMENT 21: Staff Contact Directory & WhatsApp Hub (All 12 Members)
          // =========================================================================
          _buildAccordionSection(
            key: 'contacts',
            icon: Icons.contacts_rounded,
            iconColor: AppTheme.brightGreen,
            title: 'Staff Contacts & WhatsApp Hub',
            subtitle: 'Direct call & WhatsApp for all flatmates',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ..._members.map((m) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 8),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                    ),
                    child: Row(
                      children: [
                        MemberAvatar(member: m, size: 34),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(m.name, style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark)),
                              Text('${m.displayPhone} • Bath ${m.bathroomGroup}', style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                            ],
                          ),
                        ),
                        // Quick WhatsApp Direct Button
                        IconButton(
                          tooltip: 'WhatsApp',
                          icon: const Icon(Icons.chat_bubble_outline_rounded, size: 18, color: AppTheme.brightGreen),
                          onPressed: () => _sendWhatsAppMessage(m.displayPhone, 'Hi ${m.name}, greeting from MAXWIN 104!'),
                        ),
                        // Quick Call Button
                        IconButton(
                          tooltip: 'Call Phone',
                          icon: const Icon(Icons.phone_rounded, size: 18, color: AppTheme.brightBlue),
                          onPressed: () => _makeDirectPhoneCall(m.displayPhone),
                        ),
                      ],
                    ),
                  );
                }),
                ...() {
                  final logs = <({String name, String start, String? end})>[];
                  for (final m in _members.where((x) => !x.isViewer)) {
                    for (final h in m.vacationHistory) {
                      final s = h['start'] ?? '';
                      final e = h['end'];
                      if (s.isNotEmpty) {
                        logs.add((name: m.name, start: s, end: e));
                      }
                    }
                    if (m.isOnVacation && m.vacationStartDate != null && m.vacationStartDate!.isNotEmpty) {
                      logs.add((name: m.name, start: m.vacationStartDate!, end: null));
                    }
                  }
                  if (logs.isEmpty) return const <Widget>[];
                  logs.sort((a, b) => (b.end ?? b.start).compareTo(a.end ?? a.start));
                  return <Widget>[
                    const SizedBox(height: 12),
                    const Text(
                      'Vacation & Rejoining Log',
                      style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 12.5, color: AppTheme.brightCyan),
                    ),
                    const SizedBox(height: 6),
                    ...logs.take(12).map((entry) => Container(
                          margin: const EdgeInsets.only(bottom: 5),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF14131B) : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: (entry.end == null ? AppTheme.brightOrange : AppTheme.brightGreen).withOpacity(0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                entry.end == null ? Icons.flight_takeoff_rounded : Icons.flight_land_rounded,
                                size: 15,
                                color: entry.end == null ? AppTheme.brightOrange : AppTheme.brightGreen,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  entry.end == null
                                      ? '${entry.name}: On Leave since ${entry.start}'
                                      : '${entry.name}: Left ${entry.start} → Rejoined ${entry.end}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )),
                  ];
                }(),
              ],
            ),
          ),

          // =========================================================================
          // REQUIREMENT 2: Privacy Shield (Biometric Fingerprint & PIN Lock)
          // =========================================================================
          _buildAccordionSection(
            key: 'privacy',
            icon: Icons.fingerprint_rounded,
            iconColor: AppTheme.brightViolet,
            title: 'Privacy Shield & Biometrics',
            subtitle: 'Fingerprint lock for editing finances & QR codes',
            headerTrailing: NeumorphicSwitch(
              value: _settings.privacyShieldEnabled,
              activeColor: AppTheme.brightViolet,
              hapticIntensity: _settings.hapticIntensity,
              onChanged: (val) async {
                final updated = _settings.copyWith(privacyShieldEnabled: val);
                await widget.storage.saveSettings(updated);
                await _cloudSync.syncNow(widget.storage);
                _load();
              },
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Locks sensitive financial edits, Settle All actions, and personal bank QR codes behind the device fingerprint sensor or secure 4-digit PIN.',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.mutedSlate),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Fingerprint Authentication:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.brightViolet,
                        side: const BorderSide(color: AppTheme.brightViolet),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      ),
                      onPressed: () async {
                                                final verified = await _verifyPrivacyShield('Testing Privacy Shield Biometrics');
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(verified ? '✅ Fingerprint Verified Successfully!' : '❌ Verification Cancelled.'),
                              backgroundColor: verified ? AppTheme.brightGreen : AppTheme.brightRed,
                            ),
                          );
                        }
                      },
                      child: const Text('Test Unlock', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _buildInfoRow('Security Fallback PIN:', '•••• (${_settings.privacyPin})'),
              ],
            ),
          ),

          // =========================================================================
          // REQUIREMENT 4: Sound FX & Haptic Customizer
          // =========================================================================
          _buildAccordionSection(
            key: 'sound',
            icon: Icons.volume_up_rounded,
            iconColor: cyanAccent,
            title: 'Sound FX & Haptic Customizer',
            subtitle: 'Chimes, tones & tactile vibration settings',
              headerTrailing: NeumorphicSwitch(
              value: _settings.soundChimeTone != 'Mute',
              activeColor: cyanAccent,
              hapticIntensity: _settings.hapticIntensity,
              onChanged: (val) async {
                AudioService().setSoundEnabled(val);
                final updated = _settings.copyWith(soundChimeTone: val ? 'Bright Success' : 'Mute');
                await widget.storage.saveSettings(updated);
                _load();
              },
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInfoRow('Completion Chime Tone:', _settings.soundChimeTone),
                _buildInfoRow('Haptic Feedback Intensity:', _settings.hapticIntensity),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: cyanAccent,
                    side: const BorderSide(color: cyanAccent),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                  ),
                  onPressed: _testSoundAndHaptic,
                  icon: const Icon(Icons.play_arrow_rounded, size: 16),
                  label: const Text('Test Chime & Haptic', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 11.5)),
                ),
              ],
            ),
          ),

          // =========================================================================
          // REQUIREMENT 10: Gas Cylinder Lifespan & Alert (10 to 20 Days, Admin Only)
          // =========================================================================
          () {
            final clampedGasDays = _settings.gasAlertDaysThreshold.clamp(10, 20);
            return _buildAccordionSection(
              key: 'gas',
              icon: Icons.local_fire_department_rounded,
              iconColor: AppTheme.brightOrange,
              isAdminSection: true,
              title: 'Gas Cylinder Lifespan',
              subtitle: 'Cylinder lifespan & alert set to $clampedGasDays days (10–20d)',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Set gas cylinder lifespan (10 to 20 days). MAXWIN 104 warns early in the final 3 days or once usage reaches this threshold.',
                    style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.mutedSlate),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text('Lifespan & Alert Day:', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                      Text('$clampedGasDays Days', style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.brightOrange)),
                    ],
                  ),
                  Slider(
                    value: clampedGasDays.toDouble(),
                    min: 10,
                    max: 20,
                    divisions: 10,
                    label: '$clampedGasDays Days',
                    activeColor: AppTheme.brightOrange,
                    onChanged: (val) async {
                      if (!_isAdmin) return;
                      await widget.storage.setGasLifespanDays(val.round());
                      await _cloudSync.syncNow(widget.storage);
                      _load();
                    },
                  ),
                ],
              ),
            );
          }(),

          // =========================================================================
          // REQUIREMENT 11: Vacation Mode Manager (Admin Only, Past/Custom Dates)
          // =========================================================================
          _buildAccordionSection(
            key: 'vacation',
            icon: Icons.beach_access_rounded,
            iconColor: AppTheme.brightOrange,
            isAdminSection: true,
            title: 'Vacation Mode Manager',
            subtitle: 'Mark leave dates & pro-rate ongoing mess share by days',
            headerTrailing: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
              decoration: BoxDecoration(
                color: AppTheme.brightOrange.withOpacity(0.15),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(color: AppTheme.brightOrange.withOpacity(0.35)),
              ),
              child: Text(
                '${_members.where((m) => !m.isViewer && m.isOnVacation).length} On Leave',
                style: const TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Toggle vacation mode and pick the departure date (including past dates). Kitchen duties skip leave days while ongoing mess extra charges pro-rate by active days.',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.mutedSlate),
                ),
                const SizedBox(height: 12),
                ..._members.where((m) => !m.isViewer).map((m) {
                  return Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: [
                        MemberAvatar(member: m, size: 28),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                m.name,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                              ),
                              if (m.isOnVacation)
                                GestureDetector(
                                  onTap: () async {
                                    if (!_isAdmin) return;
                                    final picked = await MemberVacationDialog.showStartDateDialog(
                                      context,
                                      member: m,
                                      isEditingExisting: true,
                                    );
                                    if (picked != null) {
                                      await widget.storage.updateMemberVacationStartDate(m.id, picked);
                                      await _cloudSync.syncNow(widget.storage, pushFirst: true);
                                      _load();
                                    }
                                  },
                                  child: Text(
                                    'Left: ${m.vacationStartDate ?? "Today"} • Tap to change date',
                                    style: const TextStyle(fontSize: 10.5, color: AppTheme.brightOrange, fontWeight: FontWeight.w600),
                                  ),
                                )
                              else if (m.vacationEndDate != null && m.vacationEndDate!.isNotEmpty)
                                Text(
                                  m.vacationStartDate != null && m.vacationStartDate!.isNotEmpty
                                      ? 'Left: ${m.vacationStartDate} • Rejoined: ${m.vacationEndDate}'
                                      : 'Rejoined: ${m.vacationEndDate}',
                                  style: const TextStyle(fontSize: 10.5, color: AppTheme.brightGreen, fontWeight: FontWeight.w600),
                                ),
                            ],
                          ),
                        ),
                        Switch(
                          value: m.isOnVacation,
                          activeColor: AppTheme.brightOrange,
                          onChanged: (val) async {
                            if (!_isAdmin) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('🔒 Only an Admin can toggle Vacation Mode!'), backgroundColor: AppTheme.brightRed),
                              );
                              return;
                            }
                            if (val) {
                              final startDate = await MemberVacationDialog.showStartDateDialog(
                                context,
                                member: m,
                              );
                              if (startDate == null) return;
                              await widget.storage.setMemberVacation(m.id, true, vacationDate: startDate);
                            } else {
                              final returnDate = await MemberVacationDialog.showReturnDateDialog(
                                context,
                                member: m,
                              );
                              if (returnDate == null) return;
                              await widget.storage.setMemberVacation(m.id, false, vacationDate: returnDate);
                            }
                            await _cloudSync.syncNow(widget.storage, pushFirst: true);
                            _load();
                          },
                        ),
                      ],
                    ),
                  );
                }),
                ...() {
                  final logs = <({String name, String start, String? end})>[];
                  for (final m in _members.where((x) => !x.isViewer)) {
                    for (final h in m.vacationHistory) {
                      final s = h['start'] ?? '';
                      final e = h['end'];
                      if (s.isNotEmpty) {
                        logs.add((name: m.name, start: s, end: e));
                      }
                    }
                    if (m.isOnVacation && m.vacationStartDate != null && m.vacationStartDate!.isNotEmpty) {
                      logs.add((name: m.name, start: m.vacationStartDate!, end: null));
                    }
                  }
                  if (logs.isEmpty) return const <Widget>[];
                  logs.sort((a, b) => (b.end ?? b.start).compareTo(a.end ?? a.start));
                  return <Widget>[
                    const SizedBox(height: 12),
                    const Text(
                      'Vacation & Rejoining Log',
                      style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 12.5, color: AppTheme.brightCyan),
                    ),
                    const SizedBox(height: 6),
                    ...logs.take(12).map((entry) => Container(
                          margin: const EdgeInsets.only(bottom: 5),
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF14131B) : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: (entry.end == null ? AppTheme.brightOrange : AppTheme.brightGreen).withOpacity(0.35),
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                entry.end == null ? Icons.flight_takeoff_rounded : Icons.flight_land_rounded,
                                size: 15,
                                color: entry.end == null ? AppTheme.brightOrange : AppTheme.brightGreen,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  entry.end == null
                                      ? '${entry.name}: On Leave since ${entry.start}'
                                      : '${entry.name}: Left ${entry.start} → Rejoined ${entry.end}',
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )),
                  ];
                }(),
              ],
            ),
          ),

          // =========================================================================
          // REQUIREMENT 8 & 19: Duty Reminders & WhatsApp Broadcast with Direct Mode
          // =========================================================================
          _buildAccordionSection(
            key: 'reminder',
            icon: Icons.notifications_active_rounded,
            iconColor: AppTheme.brightGreen,
            title: 'Duty Reminder Function',
            subtitle: 'Daily morning notification & WhatsApp broadcast',
            headerTrailing: NeumorphicSwitch(
              value: _settings.dutyReminderEnabled,
              activeColor: AppTheme.brightGreen,
              hapticIntensity: _settings.hapticIntensity,
              onChanged: (val) async {
                final updated = _settings.copyWith(dutyReminderEnabled: val);
                await widget.storage.saveSettings(updated);
                await _cloudSync.syncNow(widget.storage);
                _load();
              },
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInfoRow('Daily Reminder Time:', _settings.dutyReminderTime),
                const SizedBox(height: 8),
                // Direct WhatsApp Sharing Mode Toggle
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('Direct WhatsApp Chat Launch:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                    Switch(
                      value: _directWhatsAppMode,
                      activeColor: AppTheme.brightGreen,
                      onChanged: (val) => setState(() => _directWhatsAppMode = val),
                    ),
                  ],
                ),
                // Auto Cleaning/Laundry Individual WhatsApp Pings Toggle (Fix 12)
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Targeted Cleaning & Laundry Pings:', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                          Text('1-tap individual WhatsApp messages to assigned members', style: TextStyle(fontSize: 10.5, color: AppTheme.mutedSlate)),
                        ],
                      ),
                    ),
                    Switch(
                      value: _settings.autoWhatsappChoreReminders,
                      activeColor: const Color(0xFF25D366),
                      onChanged: (val) async {
                        final updated = _settings.copyWith(autoWhatsappChoreReminders: val);
                        await widget.storage.saveSettings(updated);
                        await _cloudSync.syncNow(widget.storage);
                        _load();
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                if (_settings.autoWhatsappChoreReminders) ...[
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF25D366).withOpacity(0.15),
                        foregroundColor: const Color(0xFF25D366),
                        side: const BorderSide(color: Color(0xFF25D366)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: () => WhatsAppHelper.showTargetedDutyDispatcher(
                        context: context,
                        members: _members,
                        date: DateTime.now(),
                      ),
                      icon: const Icon(Icons.mark_chat_unread_rounded, size: 17),
                      label: const Text("Send Today's Member WhatsApp Alerts", style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                    ),
                  ),
                  const SizedBox(height: 8),
                ],
                Row(
                  children: [
                    Expanded(
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF25D366),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _broadcastWhatsAppRoster,
                        icon: const Icon(Icons.share_rounded, size: 16),
                        label: const Text('Broadcast Duty Roster', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Inter', fontSize: 11.5, fontWeight: FontWeight.bold)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.brightGreen,
                        side: const BorderSide(color: AppTheme.brightGreen),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      ),
                      onPressed: _testDutyReminder,
                      child: const Text('Test Alert', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF25D366),
                      foregroundColor: Colors.black,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 11),
                    ),
                    onPressed: () => WhatsAppHelper.showCustomBroadcastSheet(
                      context: context,
                      members: _members,
                      senderName: _currentMember?.name,
                    ),
                    icon: const Icon(Icons.campaign_rounded, size: 18),
                    label: const Text(
                      'WhatsApp Broadcast (All Registered Numbers)',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'Poppins', fontSize: 12, fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: cyanAccent,
                      side: const BorderSide(color: cyanAccent),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                      padding: const EdgeInsets.symmetric(vertical: 10),
                    ),
                    onPressed: () => showFridgeQrPosterDialog(context, widget.storage),
                    icon: const Icon(Icons.qr_code_2_rounded, size: 17),
                    label: const Text('Printable Fridge QR Poster (A4 PDF)', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),

          // =========================================================================
          // REQUIREMENT 12: Accommodation Profile & Bank Details (Admin Only)
          // =========================================================================
          _buildAccordionSection(
            key: 'company',
            icon: Icons.apartment_rounded,
            iconColor: AppTheme.emeraldGreen,
            isAdminSection: true,
            title: 'Accommodation Profile & Bank Details',
            subtitle: 'Admin: allowance, accommodation rules & bank IBAN',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildInfoRow('Company Name:', _settings.companyName),
                _buildInfoRow('Monthly Allowance / Person:', '${_settings.currency} ${_settings.allowancePerMember.toStringAsFixed(0)}'),
                _buildInfoRow(
                  'Total Company Budget:',
                  '${_settings.currency} ${(_settings.allowancePerMember * SettlementService.budgetMemberCountForMonth(_members, SettlementService.monthKeyForDate(DateTime.now()))).toStringAsFixed(0)}',
                ),
                _buildInfoRow('Beneficiary (Repayment Holder):', _settings.companyBankHolder),
                _buildInfoRow('UAE IBAN:', _settings.companyBankIban),
                _buildInfoRow('AANI Mobile:', _settings.companyBankAani),
                const SizedBox(height: 12),
                if (_isAdmin)
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.emeraldGreen,
                            side: const BorderSide(color: AppTheme.emeraldGreen),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _editCompanySettings,
                          icon: const Icon(Icons.edit_note_rounded, size: 18),
                          label: const Text('Edit Rules', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.emeraldGreen,
                            side: const BorderSide(color: AppTheme.emeraldGreen),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: _editCompanyBankDetailsDialog,
                          icon: const Icon(Icons.account_balance_rounded, size: 18),
                          label: const Text('Edit Bank / AANI', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
          ),

          // =========================================================================
          // REQUIREMENT 13: Danger Zone & Factory Resets (Admin Only)
          // =========================================================================
          RubberBandCard(
            key: _rubberBandKey,
            child: _buildAccordionSection(
              key: 'danger',
              icon: Icons.warning_amber_rounded,
              iconColor: AppTheme.brightRed,
              isAdminSection: true,
              title: 'Danger Zone & Factory Resets',
              subtitle: 'Financial reset, chore log wipe & clean restart',
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Administrative reset actions. Protected by biometric privacy shield authentication.',
                    style: TextStyle(fontFamily: 'Inter', fontSize: 11.5, color: AppTheme.mutedSlate),
                  ),
                  const SizedBox(height: 12),

                  // Chore History Reset
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.restore_rounded, color: AppTheme.brightBlue),
                    title: const Text('Reset Chore History & Logs', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                    subtitle: const Text('Clears past chore checkmarks & swap requests.', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                    trailing: OutlinedButton(
                      style: OutlinedButton.styleFrom(foregroundColor: AppTheme.brightBlue, side: const BorderSide(color: AppTheme.brightBlue)),
                      onPressed: _confirmChoreHistoryReset,
                      child: const Text('Reset Logs'),
                    ),
                  ),
                  const Divider(height: 1),

                  // 4. Factory Reset (Keep Catalogue)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.delete_forever_rounded, color: AppTheme.brightRed),
                    title: const Text('Factory Reset Accommodation', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppTheme.brightRed)),
                    subtitle: const Text('Resets Flat 104 data. Preserves supermarket catalogue & icons.', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                    trailing: ElevatedButton(
                      style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightRed),
                      onPressed: _confirmFactoryReset,
                      child: const Text('Reset', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                    ),
                  ),
                ],
              ),
            ),
          ),

          // =========================================================================
          // REQUIREMENT 14: Manage Members Link Tile (Admin Protected)
          // =========================================================================
          Container(
            margin: const EdgeInsets.only(top: 4, bottom: 12),
            decoration: BoxDecoration(
              color: AppTheme.surfaceColor(context),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: ListTile(
              leading: AppTheme.neonBadge(
                icon: Icons.group_rounded,
                color: cyanAccent,
              ),
              title: Row(
                children: [
                  const Flexible(
                    child: Text(
                      'Manage Accommodation Members',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 14),
                    ),
                  ),
                  if (!_isAdmin) ...[
                    const SizedBox(width: 6),
                    const Icon(Icons.lock_rounded, size: 14, color: AppTheme.mutedSlate),
                  ],
                ],
              ),
              subtitle: Text('${_members.length} registered flatmates', style: const TextStyle(fontSize: 12, color: AppTheme.mutedSlate)),
              trailing: const Icon(Icons.arrow_forward_ios_rounded, size: 16, color: AppTheme.mutedSlate),
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(builder: (context) => MembersScreen(storage: widget.storage)),
                ).then((_) => _load());
              },
            ),
          ),

          // =========================================================================
          // APP UPDATES (ANDROID SELF-UPDATER) & WEB APK DOWNLOAD
          // =========================================================================
          Builder(
            builder: (context) {
              final resolvedRepo = AppReleaseConfig.resolveRepoSlug(_settings.githubReleaseRepo);
              final hasRepo = resolvedRepo.isNotEmpty;
              return Container(
                margin: const EdgeInsets.only(top: 4, bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.surfaceColor(context),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: (kIsWeb ? AppTheme.brightGreen : cyanAccent).withOpacity(0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppTheme.neonBadge(
                          icon: kIsWeb ? Icons.android_rounded : Icons.system_update_rounded,
                          color: kIsWeb ? AppTheme.brightGreen : cyanAccent,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                kIsWeb ? 'Get MAXWIN 104 Android App (APK)' : 'App Updates & Self-Updater',
                                style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 14),
                              ),
                              Text(
                                kIsWeb
                                    ? 'Direct free APK download via GitHub Releases (no Netlify)'
                                    : '${AppReleaseConfig.displayVersion} • ${hasRepo ? resolvedRepo : "GitHub Repo not set"}',
                                style: const TextStyle(fontSize: 11.5, color: AppTheme.mutedSlate),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: kIsWeb ? AppTheme.brightGreen : cyanAccent,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        icon: _isCheckingUpdate
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.black),
                              )
                            : Icon(
                                kIsWeb ? Icons.download_rounded : Icons.refresh_rounded,
                                size: 18,
                                color: Colors.black,
                              ),
                        label: Text(
                          _isCheckingUpdate
                              ? 'Checking GitHub Releases...'
                              : (kIsWeb ? 'Download Latest Android APK' : 'Check for Updates Now'),
                          style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold, fontSize: 13),
                        ),
                        onPressed: _isCheckingUpdate ? null : () => _handleCheckForUpdates(isWebMode: kIsWeb),
                      ),
                    ),
                    if (kIsWeb && hasRepo) ...[
                      const SizedBox(height: 6),
                      Center(
                        child: TextButton.icon(
                          onPressed: () => launchUrl(
                            Uri.parse('https://github.com/$resolvedRepo/releases/latest'),
                            mode: LaunchMode.externalApplication,
                          ),
                          icon: const Icon(Icons.open_in_new_rounded, size: 14),
                          label: const Text('Open GitHub Releases Page', style: TextStyle(fontSize: 11.5)),
                        ),
                      ),
                    ],
                    if (_isAdmin) ...[
                      const SizedBox(height: 6),
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: cyanAccent,
                            side: BorderSide(color: cyanAccent.withOpacity(0.5)),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          icon: const Icon(Icons.settings_ethernet_rounded, size: 16),
                          label: Text(
                            hasRepo ? 'GitHub Repo: $resolvedRepo (Edit)' : 'Configure GitHub Releases Repo',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600),
                          ),
                          onPressed: _configureGithubRepoDialog,
                        ),
                      ),
                    ],
                  ],
                ),
              );
            },
          ),

          // =========================================================================
          // REQUIREMENTS 18, 19, 20: App Details & Sabith Credits Badge
          // =========================================================================
          Container(
            margin: const EdgeInsets.only(top: 8, bottom: 30),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF111018) : const Color(0xFFF1F5F9),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: cyanAccent.withOpacity(0.3)),
            ),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.verified_rounded, size: 16, color: cyanAccent),
                    const SizedBox(width: 6),
                    Text(
                      'MAXWIN 104 Accommodation App',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.bold,
                        fontSize: 13.5,
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  '${AppReleaseConfig.displayVersion} • Flat 104 Production • OTA Ready',
                  style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                ),
                const SizedBox(height: 10),
                const Divider(height: 1),
                const SizedBox(height: 10),
                // Sabith Creator Badge
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                        color: cyanAccent.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: cyanAccent.withOpacity(0.4)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.code_rounded, size: 14, color: cyanAccent),
                          SizedBox(width: 6),
                          Text(
                            'App Created by Sabith',
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: cyanAccent,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

}
