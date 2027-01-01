import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import 'package:url_launcher/url_launcher.dart';
import '../main.dart';
import '../constants/app_release_config.dart';
import '../models/member.dart';
import '../models/company_settings.dart';
import '../models/expense_item.dart';
import '../models/shopping_item.dart';
import '../models/sticky_note.dart';
import '../models/catalogue_item.dart';
import '../models/chore_item.dart';
import '../services/storage_service.dart';
import '../services/rotation_service.dart';
import '../services/audio_service.dart';
import '../services/receipt_scanner_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/settlement_service.dart';
import '../services/urgent_reminder_service.dart';
import '../services/app_update_service.dart';
import '../theme/app_theme.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/member_avatar.dart';
import '../widgets/running_text_ticker.dart';
import '../widgets/pulsing_gas_flame.dart';
import '../widgets/shimmer_skeleton.dart';
import '../widgets/universal_image.dart';
import '../widgets/global_expense_dialog.dart';
import 'app_opening_screen.dart';

class DashboardScreen extends StatefulWidget {
  final StorageService storage;
  final Function(int tabIndex, {int? subTabIndex}) onNavigateToTab;

  const DashboardScreen({
    super.key,
    required this.storage,
    required this.onNavigateToTab,
  });

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with TickerProviderStateMixin {
  late CompanySettings _settings;
  late List<Member> _members;
  late Member? _currentMember;
  late List<ExpenseItem> _expenses;
  late List<ShoppingItem> _shopping;
  late List<StickyNote> _notes;
  DateTime get _today => DateTime.now();

  Future<void> _syncDashboardChoreToggle({
    required String todayKey,
    required String choreKey,
    required String dutyTitle,
    required String memberName,
    required bool newDone,
  }) async {
    if (StorageService.isWeeklyChoreKey(choreKey)) {
      await widget.storage.setWeeklyChoreDoneForWeek(_today, choreKey, newDone);
    } else {
      await widget.storage.setChoreDone(todayKey, choreKey, newDone);
    }
    if (newDone) {
      HapticFeedback.lightImpact();
      await AudioService().playDoneSound();
      final coveringId = widget.storage.getCoverageForDuty(todayKey, choreKey);
      final coveringMember = coveringId != null ? _members.where((m) => m.id == coveringId).firstOrNull : null;
      await widget.storage.addChoreLog(
        ChoreLog(
          id: const Uuid().v4(),
          dutyName: dutyTitle,
          memberName: memberName,
          dateStr: todayKey,
          timestamp: DateTime.now(),
          isCovered: coveringMember != null,
          coveredByName: coveringMember?.name,
        ),
      );
    } else {
      if (StorageService.isWeeklyChoreKey(choreKey)) {
        await widget.storage.removeWeeklyChoreLogForDuty(_today, dutyTitle);
      } else {
        await widget.storage.removeChoreLogForDuty(todayKey, dutyTitle);
      }
    }
    CloudSyncService().syncNow(widget.storage, pushFirst: true);
  }

  bool _kitchenDone = false;
  final Set<String> _laundryDone = {};
  bool _bath1Done = false;
  bool _bath2Done = false;
  bool _room1Done = false;
  bool _room2Done = false;
  bool _room3Done = false;
  bool _showAllShopping = false;

  // 20-second notice timer & ribbon state
  bool _showNoticeBanner = true;
  String? _dismissedUpdateTag;
  bool _isManualSyncing = false;
  bool _highPriorityRibbonClosed = false;
  bool _overspendRibbonClosed = false;
  bool _gasRibbonClosed = false;
  bool _internetRibbonClosed = false;
  Timer? _noticeTimer;

  // Animation controller for high-priority pulsing ribbon
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  // Rotor animation controller for laundry washing machine
  late AnimationController _rotorController;

  @override
  void initState() {
    super.initState();

    // Flashing neon animation for urgent notices
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 0.65, end: 1.0).animate(_pulseController);

    // Laundry rotor gentle spinning animation
    _rotorController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();

    _load();
    widget.storage.addListener(_load);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      AppUpdateService.checkQuietlyIfStale(_settings.githubReleaseRepo);
    });

    // 20-second automatic timer for regular notice banner
    _noticeTimer = Timer(const Duration(seconds: 20), () {
      if (mounted) {
        setState(() => _showNoticeBanner = false);
      }
    });
  }

  @override
  void dispose() {
    _noticeTimer?.cancel();
    _pulseController.dispose();
    _rotorController.dispose();
    widget.storage.removeListener(_load);
    super.dispose();
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _settings = widget.storage.getSettings();
      _members = widget.storage.getMembers();
      _currentMember = widget.storage.getLoggedInMember();
      _expenses = widget.storage.getExpenses();
      _shopping = widget.storage.getShopping();
      _notes = widget.storage.getStickyNotes();

      final todayKey = DateFormat('yyyy-MM-dd').format(_today);
      _kitchenDone = widget.storage.isChoreDone(todayKey, 'kitchen');
      _laundryDone.clear();
      for (final m in _members) {
        if (widget.storage.isChoreDone(todayKey, 'laundry_${m.id}')) {
          _laundryDone.add(m.id);
        }
      }
      _bath1Done = widget.storage.isWeeklyChoreDoneForWeek(_today, 'bath1');
      _bath2Done = widget.storage.isWeeklyChoreDoneForWeek(_today, 'bath2');
      _room1Done = widget.storage.isWeeklyChoreDoneForWeek(_today, 'room1');
      _room2Done = widget.storage.isWeeklyChoreDoneForWeek(_today, 'room2');
      _room3Done = widget.storage.isWeeklyChoreDoneForWeek(_today, 'room3');

      // Reset closed ribbon state if a deleted transaction makes it due again
      final now = DateTime.now();
      final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';
      if (!widget.storage.isInternetPaidForMonth(monthKey) && now.day >= 10) {
        _internetRibbonClosed = false;
      }

      final lastGas = widget.storage.getLastGasPurchaseDate();
      final lifespan = widget.storage.getGasLifespanDays();
      final finishDate = lastGas.add(Duration(days: lifespan));
      final daysLeft = finishDate.difference(DateTime(now.year, now.month, now.day)).inDays;
      if (daysLeft <= 3) {
        _gasRibbonClosed = false;
      }
    });

    final dutiesToday = RotationService.getDutiesForDate(_today, _members);
    final bothLaundryDone = dutiesToday.laundryMembers.isNotEmpty &&
        dutiesToday.laundryMembers.every((m) => _laundryDone.contains(m.id));

    if (bothLaundryDone) {
      if (_rotorController.isAnimating) {
        _rotorController.stop();
        _rotorController.reset();
      }
    } else {
      if (!_rotorController.isAnimating) {
        _rotorController.repeat();
      }
    }
  }

  Widget _buildAvatarWithNeonRing(Member member, {required bool isDone, double size = 30}) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: size + 6,
          height: size + 6,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isDone ? AppTheme.brightGreen : AppTheme.brightOrange.withOpacity(0.45),
              width: 1.8,
            ),
            boxShadow: [
              if (isDone)
                BoxShadow(
                  color: AppTheme.brightGreen.withOpacity(0.4),
                  blurRadius: 8,
                  spreadRadius: 1,
                ),
            ],
          ),
        ),
        MemberAvatar(member: member, size: size),
        if (isDone)
          Positioned(
            bottom: 0,
            child: Transform.rotate(
              angle: -0.2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                decoration: BoxDecoration(
                  color: AppTheme.brightGreen,
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(color: AppTheme.brightGreen.withOpacity(0.5), blurRadius: 4),
                  ],
                ),
                child: const Text(
                  'DONE',
                  style: TextStyle(fontFamily: 'Inter', fontSize: 7.5, fontWeight: FontWeight.w900, color: Colors.black, height: 1.0),
                ),
              ),
            ),
          ),
      ],
    );
  }

  void _toggleTheme() {
    final isDark = themeNotifier.value == ThemeMode.dark;
    final newMode = isDark ? ThemeMode.light : ThemeMode.dark;
    themeNotifier.value = newMode;
    widget.storage.saveThemeModeString(newMode == ThemeMode.dark ? 'dark' : 'light');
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

  // Permission check for duty completion
  void _verifyAndToggleDuty({
    required Member? assignedMember,
    required VoidCallback onToggle,
    required String dutyName,
  }) async {
    final current = _currentMember;
    final isAdmin = current?.isAdmin == true;
    final isAssigned = current != null && assignedMember != null && current.id == assignedMember.id;

    if (!isAdmin && !isAssigned) {
      final name = assignedMember?.name ?? 'Assigned Member';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Permission denied: Only $name or an Admin can mark this $dutyName done.'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    onToggle();
  }

  Future<void> _manualCloudSync() async {
    HapticFeedback.lightImpact();
    setState(() => _isManualSyncing = true);
    await CloudSyncService().syncNow(widget.storage, pushFirst: true);
    _load();
    if (mounted) {
      setState(() => _isManualSyncing = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.cloud_done_rounded, color: Colors.white, size: 18),
              SizedBox(width: 8),
              Text('Cloud Sync Complete! Real-time data synchronized.'),
            ],
          ),
          backgroundColor: AppTheme.brightGreen,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  Future<void> _quickAddCatalogueItem(CatalogueItem item) async {
    final member = widget.storage.getLoggedInMember();
    final newItem = ShoppingItem(
      id: const Uuid().v4(),
      name: item.name,
      quantity: '1',
      category: item.category,
      imagePath: item.customImagePath ?? item.assetPath,
      emoji: item.emoji,
      addedByMemberId: member?.id,
      addedByName: member?.name,
    );
    final updated = [newItem, ..._shopping];
    await widget.storage.saveShopping(updated);
    await widget.storage.recordRecentlyUsed(item.name);
    _load();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Added "${item.name}" to shopping list!'),
          backgroundColor: AppTheme.brightGreen,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  Widget _buildCatalogueVisual(CatalogueItem item, {double size = 20}) {
    final effectivePath = item.customImagePath ?? item.assetPath;
    if (effectivePath != null && effectivePath.isNotEmpty) {
      return UniversalImage(
        imagePath: effectivePath,
        width: size,
        height: size,
        fit: BoxFit.contain,
        borderRadius: BorderRadius.circular(4),
        placeholder: Text(item.emoji ?? '🛒', style: TextStyle(fontSize: size * 0.8)),
        errorWidget: Text(item.emoji ?? '🛒', style: TextStyle(fontSize: size * 0.8)),
      );
    }
    if (item.emoji != null && item.emoji!.isNotEmpty) {
      return Text(item.emoji!, style: TextStyle(fontSize: size * 0.8));
    }
    return Icon(Icons.shopping_bag_outlined, color: AppTheme.brightGreen, size: size * 0.8);
  }

  // Notice Management Dialog / Sheet
  void _openNoticeManagementSheet() {
    final isDark = AppTheme.isDark(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final notesList = widget.storage.getStickyNotes();

            return SafeArea(
              top: false,
              bottom: true,
              child: Container(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(context).size.height * 0.82,
                ),
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 16,
                ),
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Row(
                            children: [
                              AppTheme.neonBadge(
                                icon: Icons.campaign_rounded,
                                color: AppTheme.brightOrange,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Accommodation Notices',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontSize: 17,
                                    fontWeight: FontWeight.w700,
                                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Add Notice Button
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.brightViolet,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.add_rounded, color: Colors.white),
                        label: const Text('Post New Notice', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                        onPressed: () {
                          Navigator.pop(ctx);
                          _openAddNoticeDialog();
                        },
                      ),
                    ),
                    const SizedBox(height: 10),
                    // WhatsApp Broadcast All Members
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppTheme.brightGreen,
                          side: BorderSide(color: AppTheme.brightGreen.withOpacity(0.5)),
                          backgroundColor: AppTheme.brightGreen.withOpacity(0.1),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 11),
                        ),
                        icon: const Icon(Icons.campaign_rounded, color: AppTheme.brightGreen, size: 20),
                        label: const Text('WhatsApp Broadcast All Members', style: TextStyle(fontWeight: FontWeight.bold)),
                        onPressed: () {
                          final activeText = notesList.isNotEmpty ? notesList.first.text : null;
                          Navigator.pop(ctx);
                          WhatsAppHelper.showCustomBroadcastSheet(
                            context: this.context,
                            members: _members,
                            senderName: _currentMember?.name,
                            initialMessage: activeText,
                          );
                        },
                      ),
                    ),

                    const SizedBox(height: 16),
                    Text(
                      'Active Notices (${notesList.length})',
                      style: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, color: AppTheme.mutedSlate),
                    ),
                    const SizedBox(height: 8),

                    if (notesList.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(child: Text('No notices posted.', style: TextStyle(color: AppTheme.mutedSlate))),
                      )
                    else
                      ...notesList.map((note) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: note.isHighPriority ? AppTheme.brightRed.withOpacity(0.5) : AppTheme.faintBorder,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                note.isHighPriority ? Icons.warning_amber_rounded : Icons.info_outline_rounded,
                                color: note.isHighPriority ? AppTheme.brightRed : AppTheme.brightOrange,
                                size: 20,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (note.isHighPriority)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        margin: const EdgeInsets.only(bottom: 4),
                                        decoration: BoxDecoration(
                                          color: AppTheme.brightRed.withOpacity(0.15),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Text('HIGH PRIORITY', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.brightRed)),
                                      ),
                                    Text(
                                      note.text,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Broadcast via WhatsApp',
                                icon: const Icon(Icons.campaign_rounded, color: AppTheme.brightGreen, size: 20),
                                onPressed: () {
                                  Navigator.pop(ctx);
                                  WhatsAppHelper.showCustomBroadcastSheet(
                                    context: this.context,
                                    members: _members,
                                    senderName: _currentMember?.name,
                                    initialMessage: note.text,
                                  );
                                },
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline_rounded, color: AppTheme.brightRed, size: 20),
                                onPressed: () async {
                                  final confirmed = await AppTheme.confirmDelete(
                                    context,
                                    title: 'Delete Notice?',
                                    message: 'Are you sure you want to delete this notice for all accommodation members?',
                                  );
                                  if (confirmed) {
                                    await widget.storage.deleteStickyNote(note.id);
                                    CloudSyncService().syncNow(widget.storage, pushFirst: true);
                                    setModalState(() {});
                                    _load();
                                  }
                                },
                              ),
                            ],
                          ),
                        );
                      }),
                    const SizedBox(height: 36),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
  }

  // Etisalat WiFi Internet Bill Payment Dialog -> Uses Global Add Expense Dialog
  void _showInternetBillPaymentDialog() {
    showGlobalExpenseDialog(
      context: context,
      storage: widget.storage,
      initialTitle: 'Etisalat WiFi Internet Bill',
      initialAmount: 299.0,
      initialCategory: 'Internet & WiFi',
      onSaved: _load,
    );
  }

  // Cooking Gas Cylinder Refill Dialog -> Uses Global Add Expense Dialog
  void _showGasRefillDialog() {
    showGlobalExpenseDialog(
      context: context,
      storage: widget.storage,
      initialTitle: 'Gas & Cooking Cylinder Refill',
      initialAmount: 75.0,
      initialCategory: 'Gas & Cooking Cylinder',
      onSaved: _load,
    );
  }
  void _openAddNoticeDialog() {
    final textController = TextEditingController();
    bool isHighPriority = false;
    final isDark = AppTheme.isDark(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return SafeArea(
              top: false,
              bottom: true,
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 20,
                  bottom: MediaQuery.of(context).viewInsets.bottom + 16,
                ),
                child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Create Notice',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                          ),
                        ),
                        IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const SizedBox(height: 14),

                    TextField(
                      controller: textController,
                      maxLines: 4,
                      style: TextStyle(fontFamily: 'Inter', color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                      decoration: InputDecoration(
                        hintText: 'Enter notice message for all MAXWIN 104 staff...',
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 16),

                    // Priority Selector
                    const Text('Notice Priority:', style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: ChoiceChip(
                            selected: !isHighPriority,
                            avatar: const Icon(Icons.notifications_none_rounded, size: 16),
                            label: const Text('Normal Notice'),
                            selectedColor: AppTheme.brightViolet,
                            backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                            labelStyle: TextStyle(
                              color: !isHighPriority ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (val) {
                              if (val) setModalState(() => isHighPriority = false);
                            },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: ChoiceChip(
                            selected: isHighPriority,
                            avatar: const Icon(Icons.warning_amber_rounded, size: 16),
                            label: const Text('High Priority'),
                            selectedColor: AppTheme.brightRed,
                            backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                            labelStyle: TextStyle(
                              color: isHighPriority ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                              fontWeight: FontWeight.w600,
                            ),
                            onSelected: (val) {
                              if (val) setModalState(() => isHighPriority = true);
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      isHighPriority
                          ? '• Flashes in an urgent glowing ribbon below topbar for all members.'
                          : '• Appears for 20 seconds at app launch, then stays in bottom notice area.',
                      style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                    ),

                    const SizedBox(height: 22),

                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isHighPriority ? AppTheme.brightRed : AppTheme.brightViolet,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () async {
                          final text = textController.text.trim();
                          if (text.isEmpty) return;

                          final note = StickyNote(
                            id: const Uuid().v4(),
                            text: text,
                            isHighPriority: isHighPriority,
                            authorMemberId: _currentMember?.id ?? 'admin',
                          );

                          final existing = widget.storage.getStickyNotes();
                          await widget.storage.saveStickyNotes([note, ...existing]);
                          CloudSyncService().syncNow(widget.storage, pushFirst: true);

                          setState(() {
                            _showNoticeBanner = true;
                            _highPriorityRibbonClosed = false;
                          });
                          _load();

                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: const Text('Publish Notice', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
                      ),
                    ),
                    const SizedBox(height: 28),
                  ],
                ),
              ),
            ),
          );
        },
      );
    },
  );
  }

  // --- Staff Contacts Directory & Quick Action Hub (Call & WhatsApp) ---
  Future<void> _makeDirectPhoneCall(String phone) async {
    final clean = phone.replaceAll(RegExp(r'[^0-9+]'), '');
    final uri = Uri.parse('tel:$clean');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
        return;
      }
    } catch (_) {}
    // Fallback: Copy to clipboard
    await Clipboard.setData(ClipboardData(text: clean));
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('📋 Copied phone number $clean to clipboard!'),
          backgroundColor: AppTheme.brightCyan,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _openDirectWhatsApp(Member member) async {
    await WhatsAppHelper.openChat(
      phone: member.displayPhone,
      message: 'Hi ${member.name}, greeting from MAXWIN 104!',
      context: context,
    );
  }

  void _showStaffContactsSheet() {
    final isDark = AppTheme.isDark(context);
    final searchCtrl = TextEditingController();
    final freshMembers = widget.storage.getMembers();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: isDark ? const Color(0xFF0F0E17) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (bCtx) {
        String query = '';
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final filtered = freshMembers.where((m) {
              if (query.trim().isEmpty) return true;
              final q = query.trim().toLowerCase();
              return m.name.toLowerCase().contains(q) ||
                  m.displayPhone.toLowerCase().contains(q) ||
                  m.role.toLowerCase().contains(q) ||
                  m.offDay.toLowerCase().contains(q);
            }).toList();

            return SafeArea(
              top: false,
              bottom: true,
              child: Padding(
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(ctx).viewInsets.bottom,
                ),
                child: SizedBox(
                  height: MediaQuery.of(ctx).size.height * 0.85,
                  child: Column(
                  children: [
                    // Handle pill
                    const SizedBox(height: 12),
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? Colors.white24 : Colors.black12,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Header row
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: Row(
                        children: [
                          AppTheme.neonBadge(
                            icon: Icons.contacts_rounded,
                            color: AppTheme.brightCyan,
                            size: 40,
                            iconSize: 22,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'MAXWIN 104 Staff Directory',
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 16,
                                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                  ),
                                ),
                                Text(
                                  '${freshMembers.length} Members • Direct Call & WhatsApp Action Hub',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11,
                                    color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            icon: Icon(
                              Icons.close_rounded,
                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                            ),
                            onPressed: () => Navigator.pop(bCtx),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Search box
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: TextField(
                        controller: searchCtrl,
                        style: TextStyle(
                          color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                          fontSize: 13,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search staff by name or phone...',
                          hintStyle: TextStyle(
                            color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
                            fontSize: 12.5,
                          ),
                          prefixIcon: const Icon(Icons.search_rounded, size: 20, color: AppTheme.brightCyan),
                          suffixIcon: query.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded, size: 18),
                                  onPressed: () {
                                    searchCtrl.clear();
                                    setSheetState(() => query = '');
                                  },
                                )
                              : null,
                          filled: true,
                          fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F9),
                          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: BorderSide(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(color: AppTheme.brightCyan),
                          ),
                        ),
                        onChanged: (val) {
                          setSheetState(() => query = val);
                        },
                      ),
                    ),
                    const SizedBox(height: 8),

                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 18),
                      child: SizedBox(
                        width: double.infinity,
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF25D366),
                            foregroundColor: Colors.black,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 10),
                          ),
                          icon: const Icon(Icons.campaign_rounded, size: 18),
                          label: const Text(
                            'WhatsApp Broadcast to All Registered Numbers',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 12),
                          ),
                          onPressed: () => WhatsAppHelper.showCustomBroadcastSheet(
                            context: context,
                            members: freshMembers,
                            senderName: widget.storage.getLoggedInMember()?.name,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Staff List
                    Expanded(
                      child: ListView.separated(
                        padding: EdgeInsets.fromLTRB(
                          18,
                          6,
                          18,
                          MediaQuery.viewPaddingOf(ctx).bottom + 28,
                        ),
                        itemCount: filtered.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 10),
                        itemBuilder: (lCtx, index) {
                          final m = filtered[index];
                          return Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF16151F) : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder,
                              ),
                            ),
                            child: Row(
                              children: [
                                // Avatar
                                MemberAvatar(member: m, size: 42),
                                const SizedBox(width: 10),

                                // Details Column
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              m.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: 'Poppins',
                                                fontWeight: FontWeight.bold,
                                                fontSize: 13.5,
                                                color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                              ),
                                            ),
                                          ),
                                          if (m.isAdmin) ...[
                                            const SizedBox(width: 4),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                              decoration: BoxDecoration(
                                                color: AppTheme.brightOrange.withOpacity(0.15),
                                                borderRadius: BorderRadius.circular(5),
                                                border: Border.all(color: AppTheme.brightOrange, width: 0.8),
                                              ),
                                              child: const Text(
                                                'Admin',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppTheme.brightOrange,
                                                ),
                                              ),
                                            ),
                                          ],
                                          if (m.isViewer) ...[
                                            const SizedBox(width: 4),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                              decoration: BoxDecoration(
                                                color: AppTheme.electricPurple.withOpacity(0.15),
                                                borderRadius: BorderRadius.circular(5),
                                                border: Border.all(color: AppTheme.electricPurple, width: 0.8),
                                              ),
                                              child: const Text(
                                                'Viewer',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppTheme.electricPurple,
                                                ),
                                              ),
                                            ),
                                          ],
                                          if (m.isOnVacation && !m.isViewer) ...[
                                            const SizedBox(width: 4),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                              decoration: BoxDecoration(
                                                color: AppTheme.brightRed.withOpacity(0.15),
                                                borderRadius: BorderRadius.circular(5),
                                                border: Border.all(color: AppTheme.brightRed, width: 0.8),
                                              ),
                                              child: const Text(
                                                'Vacation',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 9,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppTheme.brightRed,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      GestureDetector(
                                        onTap: () async {
                                          await Clipboard.setData(ClipboardData(text: m.displayPhone));
                                          if (mounted) {
                                            ScaffoldMessenger.of(context).showSnackBar(
                                              SnackBar(
                                                content: Text('📋 Copied ${m.name}\'s phone: ${m.displayPhone}'),
                                                backgroundColor: AppTheme.brightCyan,
                                                behavior: SnackBarBehavior.floating,
                                              ),
                                            );
                                          }
                                        },
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Icons.phone_iphone_rounded, size: 12, color: AppTheme.brightCyan),
                                              const SizedBox(width: 3),
                                              Text(
                                                m.displayPhone,
                                                style: const TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                  color: AppTheme.brightCyan,
                                                ),
                                              ),
                                              const SizedBox(width: 3),
                                              Icon(
                                                Icons.copy_rounded,
                                                size: 10,
                                                color: (isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted).withOpacity(0.7),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                      const SizedBox(height: 1.5),
                                      Text(
                                        'Bath ${m.bathroomGroup} • Off: ${m.offDay}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 10,
                                          color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
                                        ),
                                      ),
                                      if (m.outstandingBalance != 0.0 &&
                                          !widget.storage.isMemberOpeningHidden(m.id))
                                        Text(
                                          m.outstandingBalance > 0
                                              ? '⚠️ Initial: Owes AED ${m.outstandingBalance.toStringAsFixed(2)}'
                                              : '🎁 Initial: Credit AED ${(-m.outstandingBalance).toStringAsFixed(2)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 9.5,
                                            fontWeight: FontWeight.w600,
                                            color: m.outstandingBalance > 0 ? AppTheme.brightRed : AppTheme.emeraldGreen,
                                          ),
                                        ),
                                    ],
                                  ),
                                ),

                                const SizedBox(width: 6),

                                // Compact WhatsApp & Call Action Buttons
                                Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    // Direct WhatsApp Button
                                    Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () {
                                          HapticFeedback.lightImpact();
                                          _openDirectWhatsApp(m);
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: AppTheme.brightGreen.withOpacity(0.16),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: AppTheme.brightGreen.withOpacity(0.8),
                                              width: 1.0,
                                            ),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.chat_bubble_rounded, size: 13, color: AppTheme.brightGreen),
                                              SizedBox(width: 3),
                                              Text(
                                                'WhatsApp',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppTheme.brightGreen,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 4),

                                    // Direct Call Button
                                    Material(
                                      color: Colors.transparent,
                                      child: InkWell(
                                        borderRadius: BorderRadius.circular(8),
                                        onTap: () {
                                          HapticFeedback.lightImpact();
                                          _makeDirectPhoneCall(m.displayPhone);
                                        },
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 5),
                                          decoration: BoxDecoration(
                                            color: AppTheme.brightBlue.withOpacity(0.16),
                                            borderRadius: BorderRadius.circular(8),
                                            border: Border.all(
                                              color: AppTheme.brightBlue.withOpacity(0.8),
                                              width: 1.0,
                                            ),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.phone_rounded, size: 13, color: AppTheme.brightBlue),
                                              SizedBox(width: 3),
                                              Text(
                                                'Call',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppTheme.brightBlue,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
            );
          },
        );
      },
    );
  }

  Widget _buildCompactTopbarButton({
    required String tooltip,
    required Widget icon,
    required VoidCallback? onPressed,
  }) {
    return SizedBox(
      width: 34,
      height: 36,
      child: IconButton(
        tooltip: tooltip,
        padding: EdgeInsets.zero,
        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
        splashRadius: 18,
        icon: icon,
        onPressed: onPressed,
      ),
    );
  }

  void _showAddExpenseModal() {
    _openAddExpenseFromOcrSheet();
  }

  void _openAddExpenseFromOcrSheet({ReceiptScanResult? result, String? imagePath}) {
    showGlobalExpenseDialog(
      context: context,
      storage: widget.storage,
      preScannedResult: result,
      preScannedImagePath: imagePath,
      onSaved: _load,
    );
  }
  Widget _buildItemThumbnail(ShoppingItem item) {
    if (item.imagePath != null && item.imagePath!.isNotEmpty) {
      return UniversalImage(
        imagePath: item.imagePath,
        width: 28,
        height: 28,
        fit: BoxFit.contain,
        borderRadius: BorderRadius.circular(6),
        placeholder: Text(item.emoji ?? '🍎', style: const TextStyle(fontSize: 20)),
        errorWidget: Text(item.emoji ?? '🍎', style: const TextStyle(fontSize: 20)),
      );
    }
    if (item.emoji != null && item.emoji!.isNotEmpty) {
      return Text(item.emoji!, style: const TextStyle(fontSize: 20));
    }
    return Icon(item.categoryIcon, color: AppTheme.brightGreen, size: 18);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final now = DateTime.now();
    final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final totalExtra = widget.storage.getTotalExtraBudget(monthKey);
    final billableMembers = _members.where((m) => !m.isViewer).toList();
    final budgetMemberCount = SettlementService.budgetMemberCountForMonth(_members, monthKey);
    final activeBillable = billableMembers.where((m) => !m.isOnVacation).length;
    final splitDivisor = activeBillable > 0 ? activeBillable : (billableMembers.isNotEmpty ? billableMembers.length : 1);
    final totalBudget = (_settings.allowancePerMember * budgetMemberCount) + totalExtra;

    final monthExpenses = _expenses
        .where((e) => SettlementService.monthKeyForDate(e.date) == monthKey && !e.isSettled)
        .toList();
    final spentMonth = monthExpenses.fold(0.0, (sum, e) => sum + e.amount);
    final remainingBudget = (totalBudget - spentMonth).clamp(0.0, totalBudget);
    final budgetRatio = totalBudget > 0 ? (spentMonth / totalBudget).clamp(0.0, 1.0) : 0.0;
    final isOverspend = spentMonth > totalBudget;
    final overspendAmount = isOverspend ? (spentMonth - totalBudget) : 0.0;

    // Requirement 2: Cooking Gas Cylinder Tracker
    final hasRealGas = widget.storage.hasRealGasPurchase();
    final lastGasDate = widget.storage.getLastGasPurchaseDate();
    final gasLifespan = widget.storage.getGasLifespanDays();
    final gasFinishDate = lastGasDate.add(Duration(days: gasLifespan));
    final gasDaysInUse = DateTime(now.year, now.month, now.day).difference(lastGasDate).inDays;
    final gasDaysRemaining = (gasLifespan - gasDaysInUse);
    final showGasWarning = hasRealGas && (gasDaysInUse >= _settings.gasAlertDaysThreshold || gasDaysRemaining <= 3);

    // Requirement 4: Etisalat Internet Renewal (Due 15th, warning before 5 days, auto-off after paid)
    final isInternetPaid = widget.storage.isInternetPaidForMonth(monthKey);
    final isInternetWarning = now.day >= 10 && !isInternetPaid;
    final internetDaysUntilDue = 15 - now.day;

    // Requirement 3: Monthly Payday Settlement Countdown (5th of each month)
    final DateTime nextPayday;
    if (now.day <= 5) {
      nextPayday = DateTime(now.year, now.month, 5);
    } else {
      nextPayday = DateTime(now.year, now.month + 1, 5);
    }
    final paydayDaysRemaining = nextPayday.difference(DateTime(now.year, now.month, now.day)).inDays;

    final dutiesToday = RotationService.getDutiesForDate(_today, _members);
    final dayOfWeek = DateFormat('EEEE').format(_today);
    final isFriSun = dayOfWeek == 'Friday' || dayOfWeek == 'Sunday';

    final neededShopping = _shopping.where((i) => !i.isBought && !i.isInCart).toList();

    // High priority notice check
    final highPriorityNote = _notes.where((n) => n.isHighPriority).isNotEmpty
        ? _notes.firstWhere((n) => n.isHighPriority)
        : null;

    final normalNote = _notes.isNotEmpty ? _notes.first : null;

    return Scaffold(
          backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        titleSpacing: 8,
        backgroundColor: AppTheme.bg(context),
        title: Row(
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFE4F2EB),
                borderRadius: BorderRadius.circular(8),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: Image.asset(
                  'assets/images/ic_logo.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => const Icon(Icons.home_work_rounded, color: AppTheme.brightViolet, size: 16),
                ),
              ),
            ),
            const SizedBox(width: 6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'MAXWIN 104',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      letterSpacing: 0.3,
                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                    ),
                  ),
                  Text(
                    'Logged in: ${_currentMember?.name ?? "Staff"}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontFamily: 'Inter', fontSize: 9.5, color: AppTheme.mutedSlate),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildCompactTopbarButton(
                  tooltip: 'Staff Contacts & WhatsApp',
                  icon: const Icon(Icons.contacts_rounded, color: AppTheme.brightCyan, size: 20),
                  onPressed: _showStaffContactsSheet,
                ),
                _buildCompactTopbarButton(
                  tooltip: 'Add Expense & Scan Receipt',
                  icon: const Icon(Icons.add_circle_outline_rounded, color: AppTheme.emeraldGreen, size: 20),
                  onPressed: _showAddExpenseModal,
                ),
                _buildCompactTopbarButton(
                  tooltip: 'Accommodation Notices',
                  icon: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      const Icon(Icons.campaign_rounded, color: AppTheme.brightOrange, size: 20),
                      if (highPriorityNote != null && !_highPriorityRibbonClosed)
                        Positioned(
                          top: -2,
                          right: -2,
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: const BoxDecoration(color: AppTheme.brightRed, shape: BoxShape.circle),
                          ),
                        ),
                    ],
                  ),
                  onPressed: _openNoticeManagementSheet,
                ),
                ListenableBuilder(
                  listenable: CloudSyncService(),
                  builder: (context, _) {
                    final isSyncing = _isManualSyncing || CloudSyncService().state == CloudSyncState.syncing;
                    return _buildCompactTopbarButton(
                      tooltip: isSyncing ? 'Syncing with cloud...' : 'Sync with Cloud Now',
                      icon: isSyncing
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                valueColor: AlwaysStoppedAnimation<Color>(AppTheme.brightGreen),
                              ),
                            )
                          : const Icon(Icons.sync_rounded, color: AppTheme.brightGreen, size: 20),
                      onPressed: isSyncing ? null : _manualCloudSync,
                    );
                  },
                ),
                _buildCompactTopbarButton(
                  tooltip: isDark ? 'Switch to Light Mode' : 'Switch to Dark Mode',
                  icon: Icon(
                    isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded,
                    color: isDark ? AppTheme.brightOrange : AppTheme.brightViolet,
                    size: 20,
                  ),
                  onPressed: _toggleTheme,
                ),
                _buildCompactTopbarButton(
                  tooltip: 'Switch Staff Profile (PIN)',
                  icon: Icon(
                    Icons.lock_open_rounded,
                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                    size: 20,
                  ),
                  onPressed: _switchUser,
                ),
              ],
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          // 1.1 High Priority Flashing Danger Running Text Ribbon
          if (highPriorityNote != null && !_highPriorityRibbonClosed)
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppTheme.brightRed.withOpacity(0.18 * _pulseAnimation.value),
                    border: Border(
                      bottom: BorderSide(
                        color: AppTheme.brightRed.withOpacity(_pulseAnimation.value),
                        width: 1.5,
                      ),
                    ),
                  ),
                  child: Row(
                    children: [
                      // Danger icon flashing with scale and opacity
                      Transform.scale(
                        scale: 0.85 + (0.25 * _pulseAnimation.value),
                        child: Opacity(
                          opacity: (0.3 + 0.7 * _pulseAnimation.value).clamp(0.0, 1.0),
                          child: const Icon(
                            Icons.warning_rounded,
                            color: AppTheme.brightRed,
                            size: 20,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      // Running Text Ticker
                      Expanded(
                        child: RunningTextTicker(
                          text: 'DANGER / URGENT: ${highPriorityNote.text}',
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.brightRed,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: () => setState(() => _highPriorityRibbonClosed = true),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(Icons.close_rounded, size: 17, color: AppTheme.brightRed),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

          // 1.3 Automatic Overspent Budget Alert Running Ribbon (IF overspent)
          if (isOverspend && !_overspendRibbonClosed)
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return InkWell(
                  onTap: () => widget.onNavigateToTab(3), // Tap to open Finances
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.brightOrange.withOpacity(0.18 * _pulseAnimation.value),
                      border: Border(
                        bottom: BorderSide(
                          color: AppTheme.brightOrange.withOpacity(_pulseAnimation.value),
                          width: 1.5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        // Appropriate flashing overspend finance alert icon
                        Transform.scale(
                          scale: 0.85 + (0.25 * _pulseAnimation.value),
                          child: Opacity(
                            opacity: (0.3 + 0.7 * _pulseAnimation.value).clamp(0.0, 1.0),
                            child: const Icon(
                              Icons.trending_down_rounded,
                              color: AppTheme.brightOrange,
                              size: 20,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        // Running Text Ticker for overspent amount
                        Expanded(
                          child: RunningTextTicker(
                            text: '⚠️ BUDGET EXCEEDED: MAXWIN 104 overspent by ${_settings.currency} ${overspendAmount.toStringAsFixed(2)}! Total spent ${_settings.currency} ${spentMonth.toStringAsFixed(0)} / Budget ${_settings.currency} ${totalBudget.toStringAsFixed(0)} • Each member share: ${_settings.currency} ${(overspendAmount / splitDivisor).toStringAsFixed(2)} • Tap to settle',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.brightOrange,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => setState(() => _overspendRibbonClosed = true),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.close_rounded, size: 17, color: AppTheme.brightOrange),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

          // Requirement 2: Cooking Gas Cylinder Warning Running Ribbon (before 10 days, auto-off after gas purchase)
          if (showGasWarning && !_gasRibbonClosed)
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return InkWell(
                  onTap: _showGasRefillDialog,
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.brightOrange.withOpacity(0.18 * _pulseAnimation.value),
                      border: Border(
                        bottom: BorderSide(
                          color: AppTheme.brightOrange.withOpacity(_pulseAnimation.value),
                          width: 1.5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        PulsingGasFlame(
                          daysRemaining: gasDaysRemaining,
                          size: 26,
                          iconSize: 17,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: RunningTextTicker(
                            text: gasDaysRemaining <= 0
                                ? '🔥 GAS CYLINDER OVERDUE / EMPTY: Please switch to steppini cylinder immediately and order a refill! • Tap to log refill'
                                : '🔥 GAS REFILL ALERT: Cooking gas finishes in ~$gasDaysRemaining days (approx ${DateFormat('dd MMM').format(gasFinishDate)})! Refill steppini spare cylinder before main cylinder runs out! • Tap to log refill',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.brightOrange,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => setState(() => _gasRibbonClosed = true),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.close_rounded, size: 17, color: AppTheme.brightOrange),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

          // Requirement 4: Etisalat Internet Renewal Running Ribbon (5 days before 15th, auto-off after payment)
          if (isInternetWarning && !_internetRibbonClosed)
            AnimatedBuilder(
              animation: _pulseAnimation,
              builder: (context, child) {
                return InkWell(
                  onTap: _showInternetBillPaymentDialog, // Open Internet Bill Payment dialog directly
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppTheme.brightBlue.withOpacity(0.18 * _pulseAnimation.value),
                      border: Border(
                        bottom: BorderSide(
                          color: AppTheme.brightBlue.withOpacity(_pulseAnimation.value),
                          width: 1.5,
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Transform.scale(
                          scale: 0.85 + (0.25 * _pulseAnimation.value),
                          child: Opacity(
                            opacity: (0.3 + 0.7 * _pulseAnimation.value).clamp(0.0, 1.0),
                            child: const Icon(
                              Icons.wifi_rounded,
                              color: AppTheme.brightBlue,
                              size: 20,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: RunningTextTicker(
                            text: internetDaysUntilDue <= 0
                                ? '📶 ETISALAT BILL DUE TODAY: Pay MAXWIN 104 WiFi bill by 15th to avoid disconnection! • Tap to record payment'
                                : '📶 ETISALAT RENEWAL NOTICE: WiFi bill due on 15th ($internetDaysUntilDue days left)! Avoid disconnection in MAXWIN 104 • Tap to record payment',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.brightBlue,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        InkWell(
                          onTap: () => setState(() => _internetRibbonClosed = true),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(Icons.close_rounded, size: 17, color: AppTheme.brightBlue),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),

          // 1.4 Normal 20-second Notice Banner (auto-closes after 20s if no urgent notice)
          if (_showNoticeBanner &&
              normalNote != null &&
              !normalNote.isHighPriority &&
              highPriorityNote == null &&
              !isOverspend &&
              !showGasWarning &&
              !isInternetWarning)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.brightBlue.withOpacity(0.12),
                border: Border(
                  bottom: BorderSide(color: AppTheme.brightBlue.withOpacity(0.35), width: 1),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.campaign_outlined, color: AppTheme.brightBlue, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Notice: ${normalNote.text}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () => setState(() => _showNoticeBanner = false),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 4),
                      child: Icon(Icons.close_rounded, size: 16, color: AppTheme.mutedSlate),
                    ),
                  ),
                ],
              ),
            ),

          Expanded(
            child: RefreshIndicator(
              onRefresh: () async => _load(),
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 0. Pending App Update Notification Card (when a newer APK release is available to download)
                    ValueListenableBuilder<UpdateCheckResult?>(
                      valueListenable: AppUpdateService.latestUpdateNotifier,
                      builder: (context, updateRes, _) {
                        final release = updateRes?.release;
                        final hasPendingUpdate = updateRes?.status == UpdateCheckStatus.updateAvailable &&
                            release != null &&
                            _dismissedUpdateTag != release.tagName;
                        if (!hasPendingUpdate) return const SizedBox.shrink();

                        final tag = release.tagName.isNotEmpty ? release.tagName : 'New Version';
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: AppTheme.brightGreen.withOpacity(isDark ? 0.14 : 0.10),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppTheme.brightGreen.withOpacity(0.55), width: 1.3),
                          ),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(18),
                            onTap: () => showAppUpdateDialog(
                              context,
                              release: release,
                              updateAvailable: true,
                              repoSlug: _settings.githubReleaseRepo,
                            ),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                              child: Row(
                                children: [
                                  AppTheme.neonBadge(
                                    icon: Icons.system_update_rounded,
                                    color: AppTheme.brightGreen,
                                    size: 36,
                                    iconSize: 19,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          'App Update Available: $tag',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontFamily: 'Poppins',
                                            fontSize: 13,
                                            fontWeight: FontWeight.bold,
                                            color: AppTheme.brightGreen,
                                          ),
                                        ),
                                        Text(
                                          'Installed ${AppReleaseConfig.currentVersionName}+${AppReleaseConfig.currentBuildNumber} • ${release.formattedSize} ready to download',
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: isDark ? AppTheme.crispWhite.withOpacity(0.85) : AppTheme.lightTextDark,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  ElevatedButton(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.brightGreen,
                                      foregroundColor: Colors.black,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      minimumSize: Size.zero,
                                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                    onPressed: () => showAppUpdateDialog(
                                      context,
                                      release: release,
                                      updateAvailable: true,
                                      repoSlug: _settings.githubReleaseRepo,
                                    ),
                                    child: const Text('Update', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                                  ),
                                  const SizedBox(width: 2),
                                  InkWell(
                                    borderRadius: BorderRadius.circular(12),
                                    onTap: () => setState(() => _dismissedUpdateTag = release.tagName),
                                    child: const Padding(
                                      padding: EdgeInsets.all(4),
                                      child: Icon(Icons.close_rounded, size: 17, color: AppTheme.mutedSlate),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),

                    // 1. Budget Summary Widget with Shimmer Skeleton Sync Indicator
                    ListenableBuilder(
                      listenable: CloudSyncService(),
                      builder: (context, _) {
                        final isSyncing = CloudSyncService().state == CloudSyncState.syncing;
                        return ShimmerSkeleton(
                          isShimmering: isSyncing,
                          highlightColor: AppTheme.brightCyan.withOpacity(0.22),
                          child: InkWell(
                            onTap: () => widget.onNavigateToTab(3), // Navigate to Finances
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceColor(context),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: isOverspend
                                      ? AppTheme.brightRed.withOpacity(0.6)
                                      : AppTheme.borderColor(context),
                                  width: isOverspend ? 1.5 : 1,
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Row(
                                          children: [
                                            AppTheme.neonBadge(
                                              icon: Icons.account_balance_wallet_rounded,
                                              color: AppTheme.brightGreen,
                                              size: 36,
                                              iconSize: 18,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                alignment: Alignment.centerLeft,
                                                child: Text(
                                                  'Company Budget',
                                                  maxLines: 1,
                                                  style: TextStyle(
                                                    fontFamily: 'Poppins',
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 15,
                                                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                                  ),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      ConstrainedBox(
                                        constraints: const BoxConstraints(maxWidth: 138),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: AppTheme.brightViolet.withOpacity(0.12),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(color: AppTheme.brightViolet.withOpacity(0.45)),
                                          ),
                                          child: FittedBox(
                                            fit: BoxFit.scaleDown,
                                            child: Text(
                                              totalExtra > 0
                                                  ? '${_settings.currency} ${_settings.allowancePerMember.toStringAsFixed(0)}/m (+${totalExtra.toStringAsFixed(0)})'
                                                  : '${_settings.currency} ${_settings.allowancePerMember.toStringAsFixed(0)}/member',
                                              maxLines: 1,
                                              style: const TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: AppTheme.brightViolet,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                            const SizedBox(height: 16),

                            // Metric Stats
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text('Total Budget', maxLines: 1, style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                                      ),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerLeft,
                                        child: Text(
                                          '${_settings.currency} ${totalBudget.toStringAsFixed(0)}',
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontFamily: 'Poppins',
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      const FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text('Spent This Month', maxLines: 1, style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                                      ),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        child: Text(
                                          '${_settings.currency} ${spentMonth.toStringAsFixed(0)}',
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontFamily: 'Poppins',
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                            color: isOverspend ? AppTheme.brightRed : AppTheme.brightViolet,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                          isOverspend ? 'Overspent' : 'Remaining',
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: isOverspend ? AppTheme.brightRed : AppTheme.mutedSlate,
                                            fontWeight: isOverspend ? FontWeight.bold : FontWeight.normal,
                                          ),
                                        ),
                                      ),
                                      FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.centerRight,
                                        child: Text(
                                          isOverspend
                                              ? '+${_settings.currency} ${overspendAmount.toStringAsFixed(0)}'
                                              : '${_settings.currency} ${remainingBudget.toStringAsFixed(0)}',
                                          maxLines: 1,
                                          style: TextStyle(
                                            fontFamily: 'Poppins',
                                            fontSize: 18,
                                            fontWeight: FontWeight.bold,
                                            color: isOverspend ? AppTheme.brightRed : AppTheme.brightGreen,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 12),

                            // Progress Bar
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: LinearProgressIndicator(
                                value: budgetRatio,
                                minHeight: 8,
                                backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFE2EBE5),
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  isOverspend ? AppTheme.brightRed : AppTheme.brightViolet,
                                ),
                              ),
                            ),

                            // 1.2 Dedicated Overspent Amount Banner inside Company Budget tile
                            if (isOverspend) ...[
                              const SizedBox(height: 14),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: AppTheme.brightRed.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppTheme.brightRed.withOpacity(0.4)),
                                ),
                                child: Row(
                                  children: [
                                    AppTheme.neonBadge(
                                      icon: Icons.error_outline_rounded,
                                      color: AppTheme.brightRed,
                                      size: 32,
                                      iconSize: 18,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'Company Budget Exceeded!',
                                            style: TextStyle(
                                              fontFamily: 'Poppins',
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.bold,
                                              color: AppTheme.brightRed,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            'Total Overspent: ${_settings.currency} ${overspendAmount.toStringAsFixed(2)}  •  ${_settings.currency} ${(overspendAmount / splitDivisor).toStringAsFixed(2)} / member',
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 11,
                                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const Icon(Icons.arrow_forward_ios_rounded, size: 13, color: AppTheme.brightRed),
                                  ],
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),

                    const SizedBox(height: 14),

                    // Urgent Push-Style Local Reminders (Bills, Gas, Budget Variance, Chore Turn)
                    ...() {
                      final urgentAlerts = UrgentReminderService.evaluateAlerts(widget.storage, nowOverride: _today);
                      if (urgentAlerts.isEmpty) return const <Widget>[];
                      return <Widget>[
                        Container(
                          margin: const EdgeInsets.only(bottom: 14),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceColor(context),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: AppTheme.brightOrange.withOpacity(0.45)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Row(
                                children: [
                                  Icon(Icons.notifications_active_rounded, size: 15, color: AppTheme.brightOrange),
                                  SizedBox(width: 6),
                                  Expanded(
                                    child: Text(
                                      'Urgent Local Reminders',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontFamily: 'Poppins', fontSize: 12.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              ...urgentAlerts.take(3).map((alert) => Padding(
                                    padding: const EdgeInsets.only(bottom: 6),
                                    child: InkWell(
                                      borderRadius: BorderRadius.circular(10),
                                      onTap: () {
                                        if (alert.actionType == 'wifi') {
                                          _showInternetBillPaymentDialog();
                                        } else if (alert.actionType == 'gas') {
                                          _showGasRefillDialog();
                                        } else {
                                          widget.onNavigateToTab(alert.targetTabIndex);
                                        }
                                      },
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                        decoration: BoxDecoration(
                                          color: alert.color.withOpacity(0.1),
                                          borderRadius: BorderRadius.circular(10),
                                          border: Border.all(color: alert.color.withOpacity(0.3)),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(alert.icon, size: 16, color: alert.color),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    alert.title,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: alert.color),
                                                  ),
                                                  Text(
                                                    alert.subtitle,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: const TextStyle(fontSize: 10, color: AppTheme.mutedSlate),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Icon(Icons.chevron_right_rounded, size: 16, color: alert.color),
                                          ],
                                        ),
                                      ),
                                    ),
                                  )),
                            ],
                          ),
                        ),
                      ];
                    }(),

                    // 2. Today's Duties (Kitchen + Laundry 2/day + This Week Bathrooms & Rooms)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            "Today's Duties ($dayOfWeek)",
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => widget.onNavigateToTab(2), // Navigate to Chores
                          child: const Text('Full Rota →', style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.brightOrange, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    // Kitchen Card (1.2 Permission Check)
                    if (dutiesToday.kitchenMember != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceColor(context),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppTheme.borderColor(context)),
                        ),
                        child: Row(
                          children: [
                            AppTheme.neonBadge(
                              icon: Icons.soup_kitchen_rounded,
                              color: AppTheme.brightRed,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Kitchen Cleaning (Daily)', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                                  Text(
                                    dutiesToday.kitchenMember!.name,
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 15,
                                      fontWeight: FontWeight.bold,
                                      color: _kitchenDone ? AppTheme.brightGreen : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _buildAvatarWithNeonRing(dutiesToday.kitchenMember!, isDone: _kitchenDone, size: 30),
                            const SizedBox(width: 8),
                            IconButton(
                              icon: Icon(
                                _kitchenDone ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                color: _kitchenDone ? AppTheme.brightGreen : AppTheme.mutedSlate,
                                size: 26,
                              ),
                              onPressed: () {
                                _verifyAndToggleDuty(
                                  assignedMember: dutiesToday.kitchenMember,
                                  dutyName: 'Kitchen',
                                  onToggle: () async {
                                    final todayKey = DateFormat('yyyy-MM-dd').format(_today);
                                    final newDone = !_kitchenDone;
                                    setState(() => _kitchenDone = newDone);
                                    await _syncDashboardChoreToggle(
                                      todayKey: todayKey,
                                      choreKey: 'kitchen',
                                      dutyTitle: 'Kitchen Cleaning',
                                      memberName: dutiesToday.kitchenMember!.name,
                                      newDone: newDone,
                                    );
                                  },
                                );
                              },
                            ),
                          ],
                        ),
                      ),

                    // Laundry Card (2 members per day with spinning rotor - stops when both done)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceColor(context),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.borderColor(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              AnimatedBuilder(
                                animation: _rotorController,
                                builder: (context, child) {
                                  return Transform.rotate(
                                    angle: _rotorController.value * 2 * 3.1415926535,
                                    child: child,
                                  );
                                },
                                child: AppTheme.neonBadge(
                                  icon: Icons.local_laundry_service_rounded,
                                  color: AppTheme.brightGreen,
                                ),
                              ),
                              const SizedBox(width: 12),
                              const Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text('Daily Laundry (2 Members)', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                                    Text('Assigned Washing Turn', style: TextStyle(fontFamily: 'Poppins', fontSize: 14, fontWeight: FontWeight.bold)),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Row(
                            children: dutiesToday.laundryMembers.map((m) {
                              final isDone = _laundryDone.contains(m.id);
                              return Expanded(
                                child: Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 4),
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      _buildAvatarWithNeonRing(m, isDone: isDone, size: 26),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          m.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: isDone ? AppTheme.brightGreen : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                          ),
                                        ),
                                      ),
                                      InkWell(
                                        onTap: () {
                                          _verifyAndToggleDuty(
                                            assignedMember: m,
                                            dutyName: 'Laundry',
                                            onToggle: () async {
                                              final todayKey = DateFormat('yyyy-MM-dd').format(_today);
                                              final newDone = !isDone;
                                              setState(() {
                                                if (newDone) {
                                                  _laundryDone.add(m.id);
                                                } else {
                                                  _laundryDone.remove(m.id);
                                                }
                                              });
                                              await _syncDashboardChoreToggle(
                                                todayKey: todayKey,
                                                choreKey: 'laundry_${m.id}',
                                                dutyTitle: 'Laundry Turn',
                                                memberName: m.name,
                                                newDone: newDone,
                                              );
                                              _load();
                                            },
                                          );
                                        },
                                        child: Icon(
                                          isDone ? Icons.check_circle_rounded : Icons.radio_button_unchecked_rounded,
                                          size: 20,
                                          color: isDone ? AppTheme.brightGreen : AppTheme.mutedSlate,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),

                    // Bathrooms Card (ALWAYS show This Week's Cleaners; Tick/Done unlocked ONLY on Friday & Sunday)
                    ...() {
                      final b1Weekly = dutiesToday.bathroom1Cleaner ??
                          RotationService.getWeeklyBathroomCleaner(1, _today, _members);
                      final b2Weekly = dutiesToday.bathroom2Cleaner ??
                          RotationService.getWeeklyBathroomCleaner(2, _today, _members);
                      final r1Weekly = dutiesToday.room1Cleaner ??
                          RotationService.getWeeklyRoomCleaner(1, _today, _members);
                      final r2Weekly = dutiesToday.room2Cleaner ??
                          RotationService.getWeeklyRoomCleaner(2, _today, _members);
                      final r3Weekly = dutiesToday.room3Cleaner ??
                          RotationService.getWeeklyRoomCleaner(3, _today, _members);

                      Widget buildOffDayTile({
                        required String label,
                        required Color labelColor,
                        required Member member,
                        required bool isDone,
                        required String choreKey,
                        required void Function(bool) onStateUpdated,
                      }) {
                        return Expanded(
                          child: InkWell(
                            onTap: isFriSun
                                ? () {
                                    _verifyAndToggleDuty(
                                      assignedMember: member,
                                      dutyName: label,
                                      onToggle: () async {
                                        final todayKey = DateFormat('yyyy-MM-dd').format(_today);
                                        final newDone = !isDone;
                                        onStateUpdated(newDone);
                                        await _syncDashboardChoreToggle(
                                          todayKey: todayKey,
                                          choreKey: choreKey,
                                          dutyTitle: '$label Cleaning',
                                          memberName: member.name,
                                          newDone: newDone,
                                        );
                                      },
                                    );
                                  }
                                : null,
                            borderRadius: BorderRadius.circular(10),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 7),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          alignment: Alignment.centerLeft,
                                          child: Text(label, maxLines: 1, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: labelColor)),
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      if (isDone)
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: AppTheme.brightGreen.withOpacity(0.18),
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: AppTheme.brightGreen.withOpacity(0.55)),
                                          ),
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(Icons.check_circle_rounded, size: 11, color: AppTheme.brightGreen),
                                              SizedBox(width: 2),
                                              Text(
                                                'DONE',
                                                style: TextStyle(
                                                  fontSize: 8.5,
                                                  fontWeight: FontWeight.bold,
                                                  color: AppTheme.brightGreen,
                                                ),
                                              ),
                                            ],
                                          ),
                                        )
                                      else if (isFriSun)
                                        const Icon(
                                          Icons.radio_button_unchecked_rounded,
                                          size: 16,
                                          color: AppTheme.mutedSlate,
                                        )
                                      else
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: AppTheme.brightOrange.withOpacity(0.14),
                                            borderRadius: BorderRadius.circular(5),
                                          ),
                                          child: Text(
                                            member.offDay.substring(0, 3),
                                            style: const TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                                          ),
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 5),
                                  Row(
                                    children: [
                                      _buildAvatarWithNeonRing(member, isDone: isDone, size: 22),
                                      const SizedBox(width: 5),
                                      Expanded(
                                        child: Text(
                                          member.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w600,
                                            color: isDone
                                                ? AppTheme.brightGreen
                                                : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }

                      return <Widget>[
                        if (b1Weekly != null || b2Weekly != null)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceColor(context),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: AppTheme.brightCyan.withOpacity(0.4)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    AppTheme.neonBadge(icon: Icons.bathtub_rounded, color: AppTheme.brightCyan),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            isFriSun
                                                ? 'Weekly Bathroom Deep Clean ($dayOfWeek Off-Day)'
                                                : 'This Week Bathroom Cleaners (Tick on Fri/Sun)',
                                            style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                          ),
                                          Text(
                                            isFriSun ? 'Assigned Cleaner Today' : 'This Week Bathrooms',
                                            style: const TextStyle(fontFamily: 'Poppins', fontSize: 14, fontWeight: FontWeight.bold),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    if (b1Weekly != null)
                                      buildOffDayTile(
                                        label: 'Bathroom 1',
                                        labelColor: AppTheme.brightCyan,
                                        member: b1Weekly,
                                        isDone: _bath1Done,
                                        choreKey: 'bath1',
                                        onStateUpdated: (val) => setState(() => _bath1Done = val),
                                      ),
                                    if (b1Weekly != null && b2Weekly != null) const SizedBox(width: 8),
                                    if (b2Weekly != null)
                                      buildOffDayTile(
                                        label: 'Bathroom 2',
                                        labelColor: AppTheme.brightCyan,
                                        member: b2Weekly,
                                        isDone: _bath2Done,
                                        choreKey: 'bath2',
                                        onStateUpdated: (val) => setState(() => _bath2Done = val),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        if (r1Weekly != null || r2Weekly != null || r3Weekly != null)
                          Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: AppTheme.surfaceColor(context),
                              borderRadius: BorderRadius.circular(18),
                              border: Border.all(color: AppTheme.brightPurple.withOpacity(0.4)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    AppTheme.neonBadge(icon: Icons.bedroom_parent_rounded, color: AppTheme.brightPurple),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            isFriSun
                                                ? 'Weekly Room Cleaning ($dayOfWeek Off-Day)'
                                                : 'This Week Room Cleaners (Tick on Fri/Sun)',
                                            style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                          ),
                                          Text(
                                            isFriSun ? 'Assigned Room Cleaners' : 'This Week Rooms',
                                            style: const TextStyle(fontFamily: 'Poppins', fontSize: 14, fontWeight: FontWeight.bold),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                Row(
                                  children: [
                                    if (r1Weekly != null)
                                      buildOffDayTile(
                                        label: 'Room 1',
                                        labelColor: AppTheme.royalBlue,
                                        member: r1Weekly,
                                        isDone: _room1Done,
                                        choreKey: 'room1',
                                        onStateUpdated: (val) => setState(() => _room1Done = val),
                                      ),
                                    if (r1Weekly != null && (r2Weekly != null || r3Weekly != null))
                                      const SizedBox(width: 6),
                                    if (r2Weekly != null)
                                      buildOffDayTile(
                                        label: 'Room 2',
                                        labelColor: AppTheme.brightCyan,
                                        member: r2Weekly,
                                        isDone: _room2Done,
                                        choreKey: 'room2',
                                        onStateUpdated: (val) => setState(() => _room2Done = val),
                                      ),
                                    if (r3Weekly != null && (r1Weekly != null || r2Weekly != null))
                                      const SizedBox(width: 6),
                                    if (r3Weekly != null)
                                      buildOffDayTile(
                                        label: 'Room 3',
                                        labelColor: AppTheme.brightPurple,
                                        member: r3Weekly,
                                        isDone: _room3Done,
                                        choreKey: 'room3',
                                        onStateUpdated: (val) => setState(() => _room3Done = val),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                      ];
                    }(),

                    const SizedBox(height: 16),

                    // Requirement 3 & 4: Monthly Payday Settlement (5th) & Etisalat Renewal (15th) Card
                    Row(
                      children: [
                        // Payday Settlement Card (5th of each month)
                        Expanded(
                          child: InkWell(
                            onTap: () => widget.onNavigateToTab(3, subTabIndex: 2), // Go to Settlement tab of Finances
                            borderRadius: BorderRadius.circular(18),
                            child: Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceColor(context),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: AppTheme.borderColor(context)),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      AppTheme.neonBadge(
                                        icon: Icons.calendar_month_rounded,
                                        color: AppTheme.brightViolet,
                                        size: 28,
                                        iconSize: 15,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                                            decoration: BoxDecoration(
                                              color: AppTheme.brightViolet.withOpacity(0.15),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              paydayDaysRemaining == 0
                                                  ? 'TODAY'
                                                  : '$paydayDaysRemaining DAYS',
                                              style: const TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                color: AppTheme.brightViolet,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Payday Settle',
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    '5th of every month',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    paydayDaysRemaining == 0
                                        ? 'Settle today! Tap here →'
                                        : 'Next: 5th ${DateFormat('MMM').format(nextPayday)}',
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.brightGreen,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Etisalat Internet Renewal Card (15th of each month)
                        Expanded(
                          child: InkWell(
                            onTap: _showInternetBillPaymentDialog, // Open Internet Bill Payment Dialog
                            borderRadius: BorderRadius.circular(18),
                            child: Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: AppTheme.surfaceColor(context),
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(
                                  color: isInternetPaid
                                      ? AppTheme.borderColor(context)
                                      : (isInternetWarning
                                          ? AppTheme.brightOrange.withOpacity(0.6)
                                          : AppTheme.borderColor(context)),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      AppTheme.neonBadge(
                                        icon: Icons.wifi_rounded,
                                        color: isInternetPaid ? AppTheme.brightGreen : AppTheme.brightBlue,
                                        size: 28,
                                        iconSize: 15,
                                      ),
                                      const SizedBox(width: 4),
                                      Flexible(
                                        child: FittedBox(
                                          fit: BoxFit.scaleDown,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2.5),
                                            decoration: BoxDecoration(
                                              color: (isInternetPaid ? AppTheme.brightGreen : AppTheme.brightOrange).withOpacity(0.15),
                                              borderRadius: BorderRadius.circular(8),
                                            ),
                                            child: Text(
                                              isInternetPaid
                                                  ? 'PAID'
                                                  : (internetDaysUntilDue <= 0 ? 'DUE' : '${internetDaysUntilDue}D LEFT'),
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 9.5,
                                                fontWeight: FontWeight.w800,
                                                color: isInternetPaid ? AppTheme.brightGreen : AppTheme.brightOrange,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  const Text(
                                    'Etisalat WiFi',
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  const Text(
                                    'Due 15th every month',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      color: AppTheme.mutedSlate,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    isInternetPaid
                                        ? 'Bill clear for ${DateFormat('MMM').format(now)}'
                                        : 'Pay by 15th ${DateFormat('MMM').format(now)} →',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isInternetPaid ? AppTheme.brightGreen : AppTheme.brightOrange,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Requirement 2: Cooking Gas Cylinder Tracker Card
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceColor(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: showGasWarning
                              ? AppTheme.brightOrange.withOpacity(0.6)
                              : AppTheme.borderColor(context),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Row(
                                  children: [
                                    PulsingGasFlame(
                                      daysRemaining: gasDaysRemaining,
                                      size: 36,
                                      iconSize: 18,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Cooking Gas Cylinder',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Poppins',
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                            ),
                                          ),
                                          Text(
                                            'Refilled: ${DateFormat("dd MMM yyyy").format(lastGasDate)}',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 11,
                                              color: AppTheme.mutedSlate,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: showGasWarning ? AppTheme.brightOrange : AppTheme.brightViolet,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                icon: const Icon(Icons.refresh_rounded, size: 14),
                                label: const Text('Refill', style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.bold)),
                                onPressed: _showGasRefillDialog,
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          // Gas Level Gauge Bar
                          ClipRRect(
                            borderRadius: BorderRadius.circular(8),
                            child: LinearProgressIndicator(
                              value: (gasDaysRemaining / gasLifespan).clamp(0.0, 1.0),
                              minHeight: 8,
                              backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFE2EBE5),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                gasDaysRemaining <= 1
                                    ? AppTheme.brightRed
                                    : (gasDaysRemaining <= 3 ? AppTheme.brightOrange : AppTheme.emeraldGreen),
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  gasDaysRemaining <= 0
                                      ? '⚠️ Main Cylinder Empty / Overdue'
                                      : '~ $gasDaysRemaining days left (~${gasLifespan}d lifespan)',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: gasDaysRemaining <= 3 ? AppTheme.brightOrange : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Finish: ~${DateFormat("dd MMM").format(gasFinishDate)}',
                                style: const TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 11,
                                  color: AppTheme.mutedSlate,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: (gasDaysRemaining <= 10 ? AppTheme.brightOrange : AppTheme.emeraldGreen).withOpacity(0.1),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  gasDaysRemaining <= 10 ? Icons.error_outline_rounded : Icons.check_circle_outline_rounded,
                                  size: 15,
                                  color: gasDaysRemaining <= 10 ? AppTheme.brightOrange : AppTheme.emeraldGreen,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    gasDaysRemaining <= 10
                                        ? 'Action: Refill steppini spare cylinder now before main finishes!'
                                        : 'Steppini spare cylinder is on standby in kitchen.',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: gasDaysRemaining <= 10 ? AppTheme.brightOrange : AppTheme.emeraldGreen,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),

                    // 3. Quick Shopping Widget with Show All toggle & Catalogue Suggestions
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Shopping List (${neededShopping.length} to buy)',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => widget.onNavigateToTab(1), // Navigate to Shopping
                          child: const Text('Open Store Shelf →', style: TextStyle(fontFamily: 'Inter', fontSize: 11.5, color: AppTheme.brightViolet, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceColor(context),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppTheme.borderColor(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (neededShopping.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text('All items bought! Need more groceries? Pick from catalogue below:', style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate)),
                            )
                          else ...[
                            ...(_showAllShopping ? neededShopping : neededShopping.take(3)).map((item) {
                              return Padding(
                                padding: const EdgeInsets.symmetric(vertical: 5),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 34,
                                      height: 34,
                                      decoration: BoxDecoration(
                                        color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(color: AppTheme.brightViolet.withOpacity(0.2)),
                                      ),
                                      child: Center(child: _buildItemThumbnail(item)),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Text(
                                        item.name,
                                        style: TextStyle(
                                          fontFamily: 'Inter',
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                          color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      item.quantity,
                                      style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                    ),
                                  ],
                                ),
                              );
                            }),
                            if (neededShopping.length > 3) ...[
                              const SizedBox(height: 6),
                              InkWell(
                                onTap: () => setState(() => _showAllShopping = !_showAllShopping),
                                borderRadius: BorderRadius.circular(8),
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(vertical: 6),
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        _showAllShopping ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                                        size: 18,
                                        color: AppTheme.brightGreen,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        _showAllShopping ? 'Show less' : 'Show all (${neededShopping.length} items)',
                                        style: const TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.brightGreen),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ],
                          const Divider(height: 18),
                          const Text('Quick 1-Click Catalogue Suggestions:', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate, fontWeight: FontWeight.w500)),
                          const SizedBox(height: 8),
                          Builder(
                            builder: (context) {
                              final catalogue = widget.storage.getCatalogue();
                              final neededNamesLower = neededShopping.map((i) => i.name.toLowerCase()).toSet();
                              final suggestedCatalogue = catalogue.where((c) => !neededNamesLower.contains(c.name.toLowerCase())).take(8).toList();

                              if (suggestedCatalogue.isEmpty) {
                                return const Text('All popular catalogue items already added!', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate));
                              }

                              return Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: suggestedCatalogue.map((catItem) {
                                  return ActionChip(
                                    avatar: _buildCatalogueVisual(catItem, size: 18),
                                    label: Text(catItem.name),
                                    backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                    labelStyle: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                    ),
                                    onPressed: () => _quickAddCatalogueItem(catItem),
                                  );
                                }).toList(),
                              );
                            },
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 4. Accommodation Noticeboard / Sticky Notes (1.4 Always keep at bottom)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            'Accommodation Notices',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Poppins',
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                            ),
                          ),
                        ),
                        const SizedBox(width: 6),
                        TextButton(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: _openNoticeManagementSheet,
                          child: const Text('Manage Notices →', style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.brightViolet, fontWeight: FontWeight.bold)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),

                    if (_notes.isNotEmpty)
                      ..._notes.take(3).map((note) {
                        return Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceColor(context),
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: note.isHighPriority
                                  ? AppTheme.brightRed.withOpacity(0.5)
                                  : AppTheme.brightOrange.withOpacity(0.35),
                            ),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              AppTheme.neonBadge(
                                icon: note.isHighPriority ? Icons.warning_amber_rounded : Icons.campaign_rounded,
                                color: note.isHighPriority ? AppTheme.brightRed : AppTheme.brightOrange,
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    if (note.isHighPriority)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        margin: const EdgeInsets.only(bottom: 4),
                                        decoration: BoxDecoration(
                                          color: AppTheme.brightRed.withOpacity(0.15),
                                          borderRadius: BorderRadius.circular(6),
                                        ),
                                        child: const Text('URGENT', style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.brightRed)),
                                      ),
                                    Text(
                                      note.text,
                                      maxLines: 4,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 13,
                                        height: 1.4,
                                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        );
                      })
                    else
                      Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceColor(context),
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: AppTheme.borderColor(context)),
                        ),
                        child: const Center(
                          child: Text('No notices posted. Tap icon in topbar to create one.', style: TextStyle(color: AppTheme.mutedSlate, fontSize: 12)),
                        ),
                      ),

                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF25D366),
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 14),
                        ),
                        icon: const Icon(Icons.campaign_rounded, size: 19),
                        label: const Text(
                          'WhatsApp Broadcast to All Registered Members',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 12.5),
                        ),
                        onPressed: () => WhatsAppHelper.showCustomBroadcastSheet(
                          context: context,
                          members: _members,
                          senderName: widget.storage.getLoggedInMember()?.name,
                        ),
                      ),
                    ),

                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
