import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../models/member.dart';
import '../models/shopping_item.dart';
import '../models/chore_item.dart';
import '../models/catalogue_item.dart';
import '../services/storage_service.dart';
import '../services/rotation_service.dart';
import '../services/audio_service.dart';
import '../services/cloud_sync_service.dart';
import '../theme/app_theme.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/member_avatar.dart';
import '../widgets/universal_image.dart';

class TasksScreen extends StatefulWidget {
  final StorageService storage;
  final String? initialMemberId;

  const TasksScreen({super.key, required this.storage, this.initialMemberId});

  @override
  State<TasksScreen> createState() => TasksScreenState();
}

class TasksScreenState extends State<TasksScreen> with TickerProviderStateMixin {
  late List<Member> _members;
  late Member? _currentMember;
  late TabController _tabController;
  late AnimationController _rotorController;

  DateTime get _today => DateTime.now();
  String get _todayKey => DateFormat('yyyy-MM-dd').format(_today);

  String _logSearchQuery = '';
  String _selectedLogFilter = 'All';
  DateTime _calendarFocusMonth = DateTime(DateTime.now().year, DateTime.now().month, 1);
  DateTime _selectedCalendarDay = DateTime(DateTime.now().year, DateTime.now().month, DateTime.now().day);

  void resetToFirstTab() {
    if (mounted && _tabController.index != 0) {
      _tabController.index = 0;
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 4, vsync: this);
    _rotorController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    );

    _load();
    widget.storage.addListener(_load);
  }

  @override
  void dispose() {
    widget.storage.removeListener(_load);
    _tabController.dispose();
    _rotorController.dispose();
    super.dispose();
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _members = widget.storage.getMembers();
      _currentMember = widget.storage.getLoggedInMember();
    });

    // Requirement 7: Stop spinning laundry rotor when both members done washing
    final dutiesToday = RotationService.getDutiesForDate(_today, _members);
    final bothLaundryDone = dutiesToday.laundryMembers.isNotEmpty &&
        dutiesToday.laundryMembers.every((m) => widget.storage.isChoreDone(_todayKey, 'laundry_${m.id}'));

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

  // --- Permission Guard ---
  void _verifyAndToggleDuty(Member? assignedMember, String dutyKey, String dutyName, VoidCallback onConfirm) {
    final current = _currentMember;
    final isAdmin = current?.isAdmin ?? false;
    final coveringId = widget.storage.getCoverageForDuty(_todayKey, dutyKey);
    final isCovering = coveringId != null && current != null && current.id == coveringId;
    final isAssigned = assignedMember != null && current != null && current.id == assignedMember.id;

    if (!isAdmin && !isAssigned && !isCovering) {
      final name = assignedMember?.name ?? "the assigned member";
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              const Icon(Icons.lock_outline_rounded, color: Colors.white, size: 20),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Only $name, designated substitute, or an Admin can mark this duty as done!',
                  style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    onConfirm();
  }

  // --- Toggle Duty Completion & Log ---
  Future<void> _toggleDuty(String dutyKey, String dutyName, Member? member) async {
    final isWeekly = StorageService.isWeeklyChoreKey(dutyKey);
    final isDone = isWeekly
        ? widget.storage.isWeeklyChoreDoneForWeek(_today, dutyKey)
        : widget.storage.isChoreDone(_todayKey, dutyKey);
    final newDone = !isDone;

    if (isWeekly) {
      await widget.storage.setWeeklyChoreDoneForWeek(_today, dutyKey, newDone);
    } else {
      await widget.storage.setChoreDone(_todayKey, dutyKey, newDone);
    }

    if (newDone) {
      HapticFeedback.lightImpact();
      await AudioService().playDoneSound();

      final coveringId = widget.storage.getCoverageForDuty(_todayKey, dutyKey);
      final coveringMember = coveringId != null ? _members.firstWhere((m) => m.id == coveringId, orElse: () => _members.first) : null;

      final log = ChoreLog(
        id: const Uuid().v4(),
        dutyName: dutyName,
        memberName: member?.name ?? 'Assigned Member',
        dateStr: _todayKey,
        timestamp: DateTime.now(),
        isCovered: coveringMember != null,
        coveredByName: coveringMember?.name,
      );
      await widget.storage.addChoreLog(log);
    } else {
      // Requirement 4: Unticking removes previous chore log entry so only active done duties are recorded
      if (isWeekly) {
        await widget.storage.removeWeeklyChoreLogForDuty(_today, dutyName);
      } else {
        await widget.storage.removeChoreLogForDuty(_todayKey, dutyName);
      }
    }

    CloudSyncService().syncNow(widget.storage, pushFirst: true);
    _load();
  }

  // --- Requirement 5: Cleaning Supply Depletion Trigger from Catalogue Only ---
  Widget _buildCatalogueItemIcon(CatalogueItem item, {double size = 32}) {
    final effectivePath = item.customImagePath ?? item.assetPath;
    if (effectivePath != null && effectivePath.isNotEmpty) {
      return UniversalImage(
        imagePath: effectivePath,
        width: size,
        height: size,
        fit: BoxFit.contain,
        borderRadius: BorderRadius.circular(8),
        placeholder: Text(item.emoji ?? '🧴', style: TextStyle(fontSize: size * 0.75)),
        errorWidget: Text(item.emoji ?? '🧴', style: TextStyle(fontSize: size * 0.75)),
      );
    }
    if (item.emoji != null && item.emoji!.isNotEmpty) {
      return Text(item.emoji!, style: TextStyle(fontSize: size * 0.75));
    }
    return Icon(Icons.cleaning_services_rounded, color: AppTheme.brightGreen, size: size * 0.75);
  }

  Future<void> _addCatalogueSupplyToShopping(CatalogueItem catItem) async {
    final shopping = widget.storage.getShopping();
    final alreadyPresent = shopping.any((i) => !i.isBought && i.name.toLowerCase() == catItem.name.toLowerCase());

    if (alreadyPresent) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('"${catItem.name}" is already in Shopping List!'),
            backgroundColor: AppTheme.brightOrange,
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
      }
      return;
    }

    final member = _currentMember ?? widget.storage.getLoggedInMember();
    final newItem = ShoppingItem(
      id: const Uuid().v4(),
      name: catItem.name,
      category: catItem.category,
      quantity: '1',
      isInCart: false,
      isBought: false,
      imagePath: catItem.customImagePath ?? catItem.assetPath,
      emoji: catItem.emoji,
      addedByMemberId: member?.id,
      addedByName: member?.name,
    );

    await widget.storage.saveShopping([newItem, ...shopping]);
    CloudSyncService().syncNow(widget.storage, pushFirst: true);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Row(
            children: [
              _buildCatalogueItemIcon(catItem, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Text('Added "${catItem.name}" to Shopping List (To Buy)!'),
              ),
            ],
          ),
          backgroundColor: AppTheme.brightGreen,
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
    }
  }

  void _openCatalogueSupplySheet() {
    final catalogue = widget.storage.getCatalogue();
    final cleaningItems = catalogue.where((c) {
      final name = c.name.toLowerCase();
      final cat = c.category.toLowerCase();
      return cat.contains('clean') ||
          cat.contains('household') ||
          name.contains('detergent') ||
          name.contains('washing') ||
          name.contains('harpic') ||
          name.contains('bleach') ||
          name.contains('garbage') ||
          name.contains('soap') ||
          name.contains('floor') ||
          name.contains('dish') ||
          name.contains('sponge') ||
          name.contains('toilet') ||
          name.contains('freshener');
    }).toList();

    showModalBottomSheet(
      context: context,
      backgroundColor: AppTheme.surfaceColor(context),
      isScrollControlled: true,
      useSafeArea: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final isDark = AppTheme.isDark(ctx);
        return DraggableScrollableSheet(
          initialChildSize: 0.6,
          minChildSize: 0.4,
          maxChildSize: 0.85,
          expand: false,
          builder: (context, scrollController) {
            return SafeArea(
              top: false,
              bottom: true,
              child: Column(
              children: [
                Container(
                  margin: const EdgeInsets.only(top: 10, bottom: 8),
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppTheme.mutedSlate.withOpacity(0.4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  child: Row(
                    children: [
                      AppTheme.neonBadge(
                        icon: Icons.cleaning_services_rounded,
                        color: AppTheme.brightGreen,
                        size: 36,
                        iconSize: 18,
                      ),
                      const SizedBox(width: 12),
                      const Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Report Low Cleaning Supplies',
                              style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15),
                            ),
                            Text(
                              'Select catalogue item to auto-add to Shopping List',
                              style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close_rounded, size: 20),
                        onPressed: () => Navigator.pop(ctx),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: cleaningItems.isEmpty
                      ? const Center(
                          child: Text(
                            'No cleaning products found in catalogue.',
                            style: TextStyle(color: AppTheme.mutedSlate, fontSize: 13),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: EdgeInsets.fromLTRB(
                            16,
                            16,
                            16,
                            MediaQuery.viewPaddingOf(context).bottom + 24,
                          ),
                          itemCount: cleaningItems.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final item = cleaningItems[index];
                            return InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                Navigator.pop(ctx);
                                _addCatalogueSupplyToShopping(item);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppTheme.borderColor(context)),
                                ),
                                child: Row(
                                  children: [
                                    _buildCatalogueItemIcon(item, size: 32),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.name,
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 13,
                                              fontWeight: FontWeight.w600,
                                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                            ),
                                          ),
                                          Text(
                                            item.category,
                                            style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                      decoration: BoxDecoration(
                                        color: AppTheme.brightGreen.withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(color: AppTheme.brightGreen.withOpacity(0.35)),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.add_shopping_cart_rounded, size: 14, color: AppTheme.brightGreen),
                                          SizedBox(width: 4),
                                          Text(
                                            'To Buy',
                                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.brightGreen),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
            );
          },
        );
      },
    );
  }

  // --- Requirement 4: Automated WhatsApp Roster Broadcast ---
  Future<void> _broadcastRosterToWhatsApp() async {
    final duties = RotationService.getDutiesForDate(_today, _members);
    final dateStr = DateFormat('EEEE, dd MMM yyyy').format(_today);
    final dayOfWeek = DateFormat('EEEE').format(_today);
    final isFriSun = dayOfWeek == 'Friday' || dayOfWeek == 'Sunday';

    final buffer = StringBuffer();
    buffer.writeln('🧹 *MAXWIN 104 - Today\'s Duty Roster*');
    buffer.writeln('📅 Date: $dateStr');
    buffer.writeln('');

    buffer.writeln('🍳 *Kitchen Cleaning:* ${duties.kitchenMember?.name ?? "—"}');
    buffer.writeln('👕 *Laundry Turn (2 Members):* ${duties.laundryMembers.map((m) => m.name).join(' & ')}');

    if (isFriSun) {
      buffer.writeln('🚿 *Bathroom 1:* ${duties.bathroom1Cleaner?.name ?? "—"}');
      buffer.writeln('🚿 *Bathroom 2:* ${duties.bathroom2Cleaner?.name ?? "—"}');
      if (duties.room1Cleaner != null) buffer.writeln('🛏️ *Room 1 Cleaner:* ${duties.room1Cleaner!.name}');
      if (duties.room2Cleaner != null) buffer.writeln('🛏️ *Room 2 Cleaner:* ${duties.room2Cleaner!.name}');
      if (duties.room3Cleaner != null) buffer.writeln('🛏️ *Room 3 Cleaner:* ${duties.room3Cleaner!.name}');
      buffer.writeln('✨ _Deep cleaning scheduled on shop off-day._');
    } else {
      buffer.writeln('🚿 *Bathrooms & Rooms:* Deep cleaning on Friday & Sunday off-days.');
    }

    buffer.writeln('');
    buffer.writeln('🏢 _MAXWIN Auto Parts Accommodation_');
    final message = buffer.toString();

    await WhatsAppHelper.openChat(message: message, context: context);
  }

  // --- Requirement 6 & 8: One-Tap WhatsApp Direct Duty Ping ---
  Future<void> _pingMemberWhatsApp(Member member, String dutyTitle) async {
    final message = WhatsAppHelper.buildMemberChoreMessage(
      member: member,
      dutyTitle: dutyTitle,
      date: _today,
    );
    await WhatsAppHelper.openChat(
      phone: member.displayPhone,
      message: message,
      context: context,
    );
  }

  // --- Requirement 1: Peer Duty Swap Exchange ---
  void _openRequestSwapDialog(String dutyType, Member? currentCleaner) {
    final isAdmin = _currentMember?.isAdmin ?? false;
    if (!isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can approve and initiate duty swaps!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_members.where((m) => !m.isViewer).length < 2) return;
    final otherMembers = _members
        .where((m) => !m.isViewer && m.id != (currentCleaner?.id ?? _currentMember?.id))
        .toList();
    if (otherMembers.isEmpty) return;

    String targetMemberId = otherMembers.first.id;
    final isDark = AppTheme.isDark(context);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return AlertDialog(
            backgroundColor: AppTheme.surfaceColor(context),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                const Icon(Icons.swap_horiz_rounded, color: AppTheme.brightOrange),
                const SizedBox(width: 8),
                Text(
                  'Request $dutyType Swap',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Request a peer to swap turns for today\'s $dutyType cleaning:',
                  style: const TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: targetMemberId,
                  dropdownColor: isDark ? AppTheme.charcoalSurface : Colors.white,
                  decoration: InputDecoration(
                    labelText: 'Swap with flatmate',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                  items: otherMembers.map((m) => DropdownMenuItem(value: m.id, child: Text(m.name))).toList(),
                  onChanged: (val) {
                    if (val != null) setModalState(() => targetMemberId = val);
                  },
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightOrange),
                onPressed: () async {
                  final fromId = currentCleaner?.id ?? _currentMember?.id ?? 'm1';
                  final fromM = _members.firstWhere((m) => m.id == fromId, orElse: () => _members.first);
                  final toM = _members.firstWhere((m) => m.id == targetMemberId, orElse: () => otherMembers.first);

                  final swap = DutySwap(
                    id: const Uuid().v4(),
                    type: dutyType,
                    fromMemberId: fromId,
                    toMemberId: toM.id,
                    fromMemberName: fromM.name,
                    toMemberName: toM.name,
                    dateStr: _todayKey,
                    status: 'pending',
                  );

                  final messenger = ScaffoldMessenger.of(context);
                  final existing = widget.storage.getDutySwaps();
                  await widget.storage.saveDutySwaps([swap, ...existing]);
                  CloudSyncService().syncNow(widget.storage, pushFirst: true);

                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();

                  if (mounted) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text('Sent swap request to ${toM.name}!'),
                        backgroundColor: AppTheme.brightOrange,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                child: const Text('Send Request', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  // --- Requirement 1: Accept Peer Duty Swap ---
  Future<void> _acceptSwap(DutySwap swap) async {
    final aIdx = _members.indexWhere((m) => m.id == swap.fromMemberId);
    final bIdx = _members.indexWhere((m) => m.id == swap.toMemberId);
    if (aIdx == -1 || bIdx == -1) return;

    final memberA = _members[aIdx];
    final memberB = _members[bIdx];

    List<Member> updatedList = List.from(_members);

    if (swap.type == 'Kitchen') {
      final idxA = memberA.kitchenOrderIndex;
      final idxB = memberB.kitchenOrderIndex;
      updatedList[aIdx] = memberA.copyWith(kitchenOrderIndex: idxB);
      updatedList[bIdx] = memberB.copyWith(kitchenOrderIndex: idxA);
    } else if (swap.type == 'Laundry') {
      final idxA = memberA.laundryOrderIndex;
      final idxB = memberB.laundryOrderIndex;
      final dayA = RotationService.effectiveLaundryDay(memberA);
      final dayB = RotationService.effectiveLaundryDay(memberB);
      updatedList[aIdx] = memberA.copyWith(laundryOrderIndex: idxB, laundryDay: dayB);
      updatedList[bIdx] = memberB.copyWith(laundryOrderIndex: idxA, laundryDay: dayA);
    }

    await widget.storage.saveMembers(updatedList);

    final allSwaps = widget.storage.getDutySwaps();
    final updatedSwaps = allSwaps.map((s) => s.id == swap.id ? s.copyWith(status: 'accepted') : s).toList();
    await widget.storage.saveDutySwaps(updatedSwaps);
    CloudSyncService().syncNow(widget.storage, pushFirst: true);

    await AudioService().playDoneSound();
    _load();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('✅ Swap accepted! ${swap.fromMemberName} & ${swap.toMemberName} turns switched.'),
          backgroundColor: AppTheme.brightGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // --- Requirement 5: Emergency Standby Coverage ---
  void _openEmergencyCoverageDialog(String dutyKey, String dutyTitle, Member? assignedMember) {
    final isAdmin = _currentMember?.isAdmin ?? false;
    if (!isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can assign emergency standby coverage!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final eligible = _members.where((m) => !m.isViewer && m.id != assignedMember?.id).toList();
    if (eligible.isEmpty) return;

    String coveringMemberId = eligible.first.id;
    final isDark = AppTheme.isDark(context);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return AlertDialog(
            backgroundColor: AppTheme.surfaceColor(context),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: const Row(
              children: [
                Icon(Icons.health_and_safety_rounded, color: AppTheme.brightRed),
                SizedBox(width: 8),
                Text('Emergency / Sick Cover', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 16)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'If ${assignedMember?.name ?? "member"} is sick or on emergency leave, assign a flatmate to cover today\'s $dutyTitle:',
                  style: const TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: coveringMemberId,
                  dropdownColor: isDark ? AppTheme.charcoalSurface : Colors.white,
                  decoration: InputDecoration(
                    labelText: 'Covering Flatmate',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                  items: eligible.map((m) => DropdownMenuItem(value: m.id, child: Text(m.name))).toList(),
                  onChanged: (val) {
                    if (val != null) setModalState(() => coveringMemberId = val);
                  },
                ),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightRed),
                onPressed: () async {
                  final messenger = ScaffoldMessenger.of(context);
                  await widget.storage.setCoverageForDuty(_todayKey, dutyKey, coveringMemberId);
                  CloudSyncService().syncNow(widget.storage, pushFirst: true);
                  final covM = _members.firstWhere((m) => m.id == coveringMemberId, orElse: () => eligible.first);

                  if (ctx.mounted) Navigator.pop(ctx);
                  _load();

                  if (mounted) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text('🏥 Assigned ${covM.name} to cover $dutyTitle today!'),
                        backgroundColor: AppTheme.brightOrange,
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  }
                },
                child: const Text('Assign Cover', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  // --- Requirement 8: Off-Day Change Wizard (Admin Only) ---
  void _openOffDayWizard(Member member) {
    if (_currentMember?.isAdmin != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Only Admin can edit member off-days & bathroom groups!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    String chosenOffDay = member.offDay;
    int chosenGroup = member.bathroomGroup;
    int chosenRoom = member.roomNumber;
    final isDark = AppTheme.isDark(context);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          return AlertDialog(
            backgroundColor: AppTheme.surfaceColor(context),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Row(
              children: [
                const Icon(Icons.tune_rounded, color: AppTheme.brightOrange),
                const SizedBox(width: 8),
                Text('Off-Day & Rota Wizard', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 16, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark)),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Editing schedule for ${member.name}:', style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13)),
                const SizedBox(height: 12),
                const Text('Weekly Shop Off-Day:', style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    ChoiceChip(
                      selected: chosenOffDay == 'Friday',
                      selectedColor: AppTheme.brightOrange,
                      backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                      label: Text('Friday Off', style: TextStyle(color: chosenOffDay == 'Friday' ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark))),
                      onSelected: (val) {
                        if (val) setModalState(() => chosenOffDay = 'Friday');
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      selected: chosenOffDay == 'Sunday',
                      selectedColor: AppTheme.brightOrange,
                      backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                      label: Text('Sunday Off', style: TextStyle(color: chosenOffDay == 'Sunday' ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark))),
                      onSelected: (val) {
                        if (val) setModalState(() => chosenOffDay = 'Sunday');
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('Assigned Bathroom (6+6):', style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate)),
                const SizedBox(height: 6),
                Row(
                  children: [
                    ChoiceChip(
                      selected: chosenGroup == 1,
                      selectedColor: AppTheme.brightBlue,
                      backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                      label: Text('Bathroom 1', style: TextStyle(color: chosenGroup == 1 ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark))),
                      onSelected: (val) {
                        if (val) setModalState(() => chosenGroup = 1);
                      },
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      selected: chosenGroup == 2,
                      selectedColor: AppTheme.brightGreen,
                      backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                      label: Text('Bathroom 2', style: TextStyle(color: chosenGroup == 2 ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark))),
                      onSelected: (val) {
                        if (val) setModalState(() => chosenGroup = 2);
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                const Text('Assigned Room (3 Rooms in MAXWIN 104):', style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate)),
                const SizedBox(height: 6),
                Row(
                  children: [1, 2, 3].map((r) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        selected: chosenRoom == r,
                        selectedColor: r == 1 ? AppTheme.royalBlue : (r == 2 ? AppTheme.brightCyan : AppTheme.electricPurple),
                        backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        label: Text('Room $r', style: TextStyle(color: chosenRoom == r ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark))),
                        onSelected: (val) {
                          if (val) setModalState(() => chosenRoom = r);
                        },
                      ),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 8),
                const Text('• Note: Changing off-day automatically moves this member\'s bathroom and room cleaning rotation to their new off-day.', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
              ],
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightOrange),
                onPressed: () async {
                  final updated = member.copyWith(offDay: chosenOffDay, bathroomGroup: chosenGroup, roomNumber: chosenRoom);
                  final list = _members.map((m) => m.id == member.id ? updated : m).toList();
                  await widget.storage.saveMembers(list);
                  CloudSyncService().syncNow(widget.storage, pushFirst: true);
                  _load();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: const Text('Save Changes', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  // --- Requirement 11: Circular Neon Duty Ring Helper ---
  Widget _buildAvatarWithNeonRing(Member member, {bool isDone = false, double size = 44}) {
    return Stack(
      alignment: Alignment.center,
      children: [
        Container(
          width: size + 8,
          height: size + 8,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(
              color: isDone ? AppTheme.brightGreen : AppTheme.brightOrange.withOpacity(0.5),
              width: 2,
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
        // Requirement 17: Avatar Duty Stamp Effect (Rotated DONE badge)
        if (isDone)
          Positioned(
            bottom: 0,
            child: Transform.rotate(
              angle: -0.2,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                decoration: BoxDecoration(
                  color: AppTheme.brightGreen,
                  borderRadius: BorderRadius.circular(4),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withOpacity(0.5), blurRadius: 4),
                  ],
                ),
                child: const Text(
                  'DONE',
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 8,
                    fontWeight: FontWeight.w900,
                    color: Colors.black,
                    letterSpacing: 0.5,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  // --- Requirement 15 & Fix: Morphing Checkbox to Badge ---
  Widget _buildMorphingCheckbox({required bool isDone, required VoidCallback onToggle}) {
    return InkWell(
      onTap: () {
        HapticFeedback.lightImpact();
        onToggle();
      },
      borderRadius: BorderRadius.circular(19),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeInOut,
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: isDone ? AppTheme.brightGreen : Colors.transparent,
          shape: BoxShape.circle,
          border: Border.all(
            color: isDone ? AppTheme.brightGreen : AppTheme.mutedSlate.withOpacity(0.5),
            width: isDone ? 2 : 1.8,
          ),
        ),
        child: Center(
          child: AnimatedScale(
            scale: isDone ? 1.0 : 0.0,
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutBack,
            child: const Icon(Icons.check_rounded, color: Colors.white, size: 22),
          ),
        ),
      ),
    );
  }

  // --- Main Duty Card Builder with Quick Supplies & Actions ---
  Widget _buildDutyCard({
    required String dutyKey,
    required String title,
    required String subtitle,
    required IconData icon,
    required Color iconColor, // Requirement 22: Kitchen red, Bathroom cyan, Cleaning green
    required Member? member,
    required bool isDone,
    required VoidCallback onToggle,
    bool isBathroomDuty = false,
    bool canToggle = true,
  }) {
    final isDark = AppTheme.isDark(context);
    final coveringId = widget.storage.getCoverageForDuty(_todayKey, dutyKey);
    final coveringMember = coveringId != null ? _members.firstWhere((m) => m.id == coveringId, orElse: () => _members.first) : null;

    final isAdmin = _currentMember?.isAdmin ?? false;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDone ? AppTheme.brightGreen.withOpacity(0.5) : AppTheme.borderColor(context),
          width: isDone ? 1.5 : 1.0,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Requirement 22: fixed icon colors
              AppTheme.neonBadge(icon: icon, color: iconColor),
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
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate, fontWeight: FontWeight.w600),
                          ),
                        ),
                        if (isDone) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                            decoration: BoxDecoration(
                              color: AppTheme.brightGreen.withOpacity(0.18),
                              borderRadius: BorderRadius.circular(6),
                              border: Border.all(color: AppTheme.brightGreen.withOpacity(0.5)),
                            ),
                            child: const Text(
                              'DONE',
                              style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: AppTheme.brightGreen),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    // Requirement 19: Member name changes to bright green if duty done!
                    Text(
                      coveringMember != null
                          ? '${member?.name ?? "Unassigned"} (Covered by ${coveringMember.name})'
                          : (member?.name ?? 'Unassigned'),
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDone
                            ? AppTheme.brightGreen
                            : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                      ),
                    ),
                    Text(subtitle, style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              // Requirement 11 & 17: Avatar with circular ring & stamp
              if (member != null) _buildAvatarWithNeonRing(coveringMember ?? member, isDone: isDone, size: 36),
              const SizedBox(width: 10),
              // Morphing Checkbox (locked outside Friday/Sunday for Bathrooms & Rooms)
              if (canToggle)
                _buildMorphingCheckbox(isDone: isDone, onToggle: onToggle)
              else if (isDone)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.brightGreen.withOpacity(0.18),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.brightGreen.withOpacity(0.55)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_circle_rounded, size: 13, color: AppTheme.brightGreen),
                      SizedBox(width: 4),
                      Text('DONE', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                  decoration: BoxDecoration(
                    color: AppTheme.brightOrange.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.brightOrange.withOpacity(0.35)),
                  ),
                  child: Text(
                    member != null ? member.offDay.substring(0, 3) : 'Fri/Sun',
                    style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                  ),
                ),
            ],
          ),

          const SizedBox(height: 12),
          const Divider(height: 1),
          const SizedBox(height: 8),

          // Actions Row (WhatsApp Ping, Peer Swap, Emergency Cover, Low Supply)
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  // Requirement 6: One-Tap WhatsApp Ping
                  if (member != null)
                    InkWell(
                      onTap: () => _pingMemberWhatsApp(coveringMember ?? member, title),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.brightGreen.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.brightGreen.withOpacity(0.3)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.chat_bubble_outline_rounded, size: 12, color: AppTheme.brightGreen),
                            SizedBox(width: 4),
                            Text('Ping', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                          ],
                        ),
                      ),
                    ),

                  // Requirement 1 & 18: Peer Duty Swap (Bathroom only editable by admin)
                  if (!isBathroomDuty || isAdmin)
                    InkWell(
                      onTap: () => _openRequestSwapDialog(isBathroomDuty ? 'Bathroom' : 'Kitchen', coveringMember ?? member),
                      borderRadius: BorderRadius.circular(8),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: AppTheme.brightOrange.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.brightOrange.withOpacity(0.3)),
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.swap_horiz_rounded, size: 13, color: AppTheme.brightOrange),
                            SizedBox(width: 4),
                            Text('Swap', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange)),
                          ],
                        ),
                      ),
                    ),

                  // Requirement 5: Emergency Standby Cover
                  InkWell(
                    onTap: () => _openEmergencyCoverageDialog(dutyKey, title, coveringMember ?? member),
                    borderRadius: BorderRadius.circular(8),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppTheme.brightRed.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: AppTheme.brightRed.withOpacity(0.3)),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.health_and_safety_rounded, size: 12, color: AppTheme.brightRed),
                          SizedBox(width: 4),
                          Text('Cover', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppTheme.brightRed)),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              // Quick Supply Depletion Trigger (Requirement 3 & 5: Catalogue products)
              InkWell(
                onTap: _openCatalogueSupplySheet,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                  decoration: BoxDecoration(
                    color: AppTheme.brightGreen.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppTheme.brightGreen.withOpacity(0.3)),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add_shopping_cart_rounded, size: 12, color: AppTheme.brightGreen),
                      SizedBox(width: 4),
                      Text('Low Supply', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // --- Requirement 13: High-Contrast OLED Duty Heatmap Widget ---
  Widget _buildOledDutyHeatmap() {
    final isDark = AppTheme.isDark(context);
    final days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.grid_view_rounded, size: 16, color: AppTheme.brightOrange),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Weekly Flatmate Activity Heatmap',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          // Header Days
          Row(
            children: [
              const SizedBox(width: 58), // Member name spacing
              ...days.map((d) => Expanded(
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          d,
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.bold,
                            color: (d == 'Fri' || d == 'Sun') ? AppTheme.brightOrange : AppTheme.mutedSlate,
                          ),
                        ),
                      ),
                    ),
                  )),
            ],
          ),
          const SizedBox(height: 8),
          // Member Rows
          ..._members.map((m) {
            return Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  SizedBox(
                    width: 58,
                    child: Text(
                      m.name.split(' ').first,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                      ),
                    ),
                  ),
                  ...List.generate(7, (dayIndex) {
                    // Check if member has kitchen, laundry, or bathroom turn on that day
                    final targetDate = _today.subtract(Duration(days: _today.weekday - 1 - dayIndex));
                    final duties = RotationService.getDutiesForDate(targetDate, _members);
                    final isKitchen = duties.kitchenMember?.id == m.id;
                    final isLaundry = duties.laundryMembers.any((l) => l.id == m.id);
                    final isB1 = duties.bathroom1Cleaner?.id == m.id;
                    final isB2 = duties.bathroom2Cleaner?.id == m.id;
                    final isR1 = duties.room1Cleaner?.id == m.id;
                    final isR2 = duties.room2Cleaner?.id == m.id;
                    final isR3 = duties.room3Cleaner?.id == m.id;
                    final isBath = isB1 || isB2;
                    final isRoom = isR1 || isR2 || isR3;

                    Color dotColor = isDark ? const Color(0xFF1E1C28) : const Color(0xFFE2E8F0);
                    if (isBath) {
                      dotColor = isB1 ? const Color(0xFF2563EB) : const Color(0xFF00E5FF);
                    } else if (isRoom) {
                      dotColor = AppTheme.electricPurple;
                    } else if (isKitchen) {
                      dotColor = AppTheme.brightRed;
                    } else if (isLaundry) {
                      dotColor = AppTheme.brightGreen;
                    }

                    final String? badgeLabel = isBath
                        ? (isB1 ? 'B1' : 'B2')
                        : (isRoom ? (isR1 ? 'R1' : isR2 ? 'R2' : 'R3') : null);

                    return Expanded(
                      child: Container(
                        height: 20,
                        margin: const EdgeInsets.symmetric(horizontal: 2),
                        decoration: BoxDecoration(
                          color: dotColor,
                          borderRadius: BorderRadius.circular(4),
                          border: (isKitchen || isBath || isRoom || isLaundry)
                              ? Border.all(color: dotColor.withOpacity(0.8), width: 1)
                              : null,
                        ),
                        child: badgeLabel != null
                            ? Center(
                                child: Text(
                                  badgeLabel,
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w900,
                                    color: isB2 ? Colors.black : Colors.white,
                                    height: 1.0,
                                  ),
                                ),
                              )
                            : null,
                      ),
                    );
                  }),
                ],
              ),
            );
          }),
          const SizedBox(height: 8),
          const Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 4,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 8, color: AppTheme.brightRed),
                  SizedBox(width: 4),
                  Text('Kitchen', style: TextStyle(fontSize: 10, color: AppTheme.mutedSlate)),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 8, color: Color(0xFF2563EB)),
                  SizedBox(width: 4),
                  Text('Bathroom 1', style: TextStyle(fontSize: 10, color: AppTheme.mutedSlate)),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 8, color: Color(0xFF06B6D4)),
                  SizedBox(width: 4),
                  Text('Bathroom 2', style: TextStyle(fontSize: 10, color: AppTheme.mutedSlate)),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 8, color: AppTheme.electricPurple),
                  SizedBox(width: 4),
                  Text('Rooms 1-3', style: TextStyle(fontSize: 10, color: AppTheme.mutedSlate)),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.circle, size: 8, color: AppTheme.brightGreen),
                  SizedBox(width: 4),
                  Text('Laundry', style: TextStyle(fontSize: 10, color: AppTheme.mutedSlate)),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInteractiveMonthlyCalendar(bool isDark) {
    final year = _calendarFocusMonth.year;
    final month = _calendarFocusMonth.month;
    final firstWeekday = DateTime(year, month, 1).weekday; // 1=Mon..7=Sun
    final daysInMonth = DateTime(year, month + 1, 0).day;
    final totalCells = ((firstWeekday - 1) + daysInMonth + 6) ~/ 7 * 7;

    final selectedDuties = RotationService.getDutiesForDate(_selectedCalendarDay, _members);
    final selDayName = DateFormat('EEEE').format(_selectedCalendarDay);
    final selB1 = RotationService.getWeeklyBathroomCleaner(1, _selectedCalendarDay, _members);
    final selB2 = RotationService.getWeeklyBathroomCleaner(2, _selectedCalendarDay, _members);
    final selR1 = RotationService.getWeeklyRoomCleaner(1, _selectedCalendarDay, _members);
    final selR2 = RotationService.getWeeklyRoomCleaner(2, _selectedCalendarDay, _members);
    final selR3 = RotationService.getWeeklyRoomCleaner(3, _selectedCalendarDay, _members);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor(context),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.calendar_month_rounded, size: 18, color: AppTheme.brightCyan),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Duty Calendar (${DateFormat("MMMM yyyy").format(_calendarFocusMonth)})',
                  style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 14),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: () => setState(() {
                  _calendarFocusMonth = DateTime(year, month - 1, 1);
                }),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                onPressed: () => setState(() {
                  _calendarFocusMonth = DateTime(year, month + 1, 1);
                }),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: ['M', 'T', 'W', 'T', 'F', 'S', 'S'].asMap().entries.map((e) {
              final isFriSunCol = e.key == 4 || e.key == 6;
              return Expanded(
                child: Center(
                  child: Text(
                    e.value,
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.bold,
                      color: isFriSunCol ? AppTheme.brightOrange : AppTheme.mutedSlate,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 6),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: totalCells,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              childAspectRatio: 1.05,
              crossAxisSpacing: 4,
              mainAxisSpacing: 4,
            ),
            itemBuilder: (_, idx) {
              final dayNum = idx - (firstWeekday - 1) + 1;
              if (dayNum < 1 || dayNum > daysInMonth) {
                return const SizedBox.shrink();
              }
              final date = DateTime(year, month, dayNum);
              final isToday = date.year == _today.year && date.month == _today.month && date.day == _today.day;
              final isSelected = date.year == _selectedCalendarDay.year &&
                  date.month == _selectedCalendarDay.month &&
                  date.day == _selectedCalendarDay.day;
              final isFriSun = date.weekday == DateTime.friday || date.weekday == DateTime.sunday;

              return InkWell(
                borderRadius: BorderRadius.circular(8),
                onTap: () => setState(() => _selectedCalendarDay = date),
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? AppTheme.brightOrange
                        : isToday
                            ? AppTheme.brightCyan.withOpacity(0.18)
                            : isFriSun
                                ? AppTheme.brightOrange.withOpacity(0.08)
                                : (isDark ? const Color(0xFF191822) : const Color(0xFFF8FAFC)),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: isSelected
                          ? AppTheme.brightOrange
                          : isToday
                              ? AppTheme.brightCyan
                              : Colors.transparent,
                    ),
                  ),
                  child: Center(
                    child: Text(
                      '$dayNum',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: (isSelected || isToday) ? FontWeight.bold : FontWeight.w500,
                        color: isSelected
                            ? Colors.white
                            : isFriSun
                                ? AppTheme.brightOrange
                                : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? const Color(0xFF191822) : const Color(0xFFF8FAFC),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: AppTheme.borderColor(context)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  DateFormat('EEEE, dd MMM yyyy').format(_selectedCalendarDay),
                  style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 12.5, color: AppTheme.brightOrange),
                ),
                const SizedBox(height: 6),
                Text(
                  '🍳 Kitchen: ${selectedDuties.kitchenMember?.name ?? "—"}',
                  style: const TextStyle(fontSize: 11.5),
                ),
                Text(
                  '🧺 Laundry: ${selectedDuties.laundryMembers.map((m) => m.name).join(" & ")}',
                  style: const TextStyle(fontSize: 11.5),
                ),
                const SizedBox(height: 3),
                Text(
                  '🚿 This Week Bathrooms ($selDayName): B1: ${selB1?.name ?? "—"} (${selB1?.offDay ?? "-"}) | B2: ${selB2?.name ?? "—"} (${selB2?.offDay ?? "-"})',
                  style: const TextStyle(fontSize: 11, color: AppTheme.brightCyan),
                ),
                Text(
                  '🛏️ This Week Rooms: R1: ${selR1?.name ?? "—"} | R2: ${selR2?.name ?? "—"} | R3: ${selR3?.name ?? "—"}',
                  style: const TextStyle(fontSize: 11, color: AppTheme.electricPurple),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final dutiesToday = RotationService.getDutiesForDate(_today, _members);
    final dayOfWeek = DateFormat('EEEE').format(_today);
    final isFriday = dayOfWeek == 'Friday';
    final isSunday = dayOfWeek == 'Sunday';
    final isFridayOrSunday = isFriday || isSunday;

    final isAdmin = _currentMember?.isAdmin ?? false;
    final myGroup = _currentMember?.bathroomGroup ?? 1;

    final bath1Members = _members.where((m) => !m.isViewer && m.bathroomGroup == 1).toList();
    final bath2Members = _members.where((m) => !m.isViewer && m.bathroomGroup == 2).toList();

    // Active Swaps involving me
    final swaps = widget.storage.getDutySwaps();
    final pendingSwapsForMe = swaps.where((s) => s.status == 'pending' && (s.toMemberId == _currentMember?.id || isAdmin)).toList();

    // Duty states
    final kitchenDone = widget.storage.isChoreDone(_todayKey, 'kitchen');
    final bath1Done = widget.storage.isWeeklyChoreDoneForWeek(_today, 'bath1');
    final bath2Done = widget.storage.isWeeklyChoreDoneForWeek(_today, 'bath2');
    final bothLaundryDone = dutiesToday.laundryMembers.isNotEmpty &&
        dutiesToday.laundryMembers.every((m) => widget.storage.isChoreDone(_todayKey, 'laundry_${m.id}'));

    final b1Weekly = RotationService.getWeeklyBathroomCleaner(1, _today, _members);
    final b2Weekly = RotationService.getWeeklyBathroomCleaner(2, _today, _members);
    final r1Weekly = RotationService.getWeeklyRoomCleaner(1, _today, _members);
    final r2Weekly = RotationService.getWeeklyRoomCleaner(2, _today, _members);
    final r3Weekly = RotationService.getWeeklyRoomCleaner(3, _today, _members);

    final b1CleanerToday = dutiesToday.bathroom1Cleaner ?? b1Weekly;
    final b2CleanerToday = dutiesToday.bathroom2Cleaner ?? b2Weekly;
    final showB1 = b1CleanerToday != null && (isAdmin || myGroup == 1);
    final showB2 = b2CleanerToday != null && (isAdmin || myGroup == 2);

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        titleSpacing: 8,
        backgroundColor: AppTheme.bg(context),
        title: Row(
          children: [
            AppTheme.neonBadge(
              icon: Icons.cleaning_services_rounded,
              color: AppTheme.brightOrange,
              size: 28,
              iconSize: 16,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Accommodation Chores',
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Live Cloud Sync indicator & tap
                ListenableBuilder(
                  listenable: CloudSyncService(),
                  builder: (context, _) {
                    final isSyncing = CloudSyncService().state == CloudSyncState.syncing;
                    final isOffline = CloudSyncService().state == CloudSyncState.offline;
                    return SizedBox(
                      width: 34,
                      height: 36,
                      child: IconButton(
                        tooltip: isSyncing ? 'Syncing with cloud...' : 'Sync Chores Now',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                        splashRadius: 18,
                        icon: isSyncing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2.2, color: AppTheme.brightOrange),
                              )
                            : Icon(
                                isOffline ? Icons.cloud_off_rounded : Icons.cloud_done_rounded,
                                color: isOffline ? AppTheme.mutedSlate : AppTheme.brightOrange,
                                size: 20,
                              ),
                        onPressed: () async {
                          HapticFeedback.lightImpact();
                          await CloudSyncService().syncNow(widget.storage);
                          _load();
                        },
                      ),
                    );
                  },
                ),
                // Direct Per-Member Cleaning/Laundry WhatsApp Dispatcher (Feature #12)
                SizedBox(
                  width: 34,
                  height: 36,
                  child: IconButton(
                    tooltip: 'Send Specific Member WhatsApp Reminders',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    splashRadius: 18,
                    icon: const Icon(Icons.mark_chat_unread_rounded, color: Color(0xFF25D366), size: 20),
                    onPressed: () => WhatsAppHelper.showTargetedDutyDispatcher(
                      context: context,
                      members: _members,
                      date: _today,
                    ),
                  ),
                ),
                // Automated WhatsApp Roster Broadcast
                SizedBox(
                  width: 34,
                  height: 36,
                  child: IconButton(
                    tooltip: 'Export Duty Roster to WhatsApp Group',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                    splashRadius: 18,
                    icon: const Icon(Icons.share_rounded, color: AppTheme.brightOrange, size: 20),
                    onPressed: _broadcastRosterToWhatsApp,
                  ),
                ),
              ],
            ),
          ),
        ],
        // Requirement 21: Bright Orange Accent for Chores Screen
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.brightOrange,
          unselectedLabelColor: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
          indicatorColor: AppTheme.brightOrange,
          indicatorWeight: 3,
          labelPadding: const EdgeInsets.symmetric(horizontal: 4),
          labelStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700, fontSize: 12),
          tabs: const [
            Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text("Today's Duty", maxLines: 1))),
            Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text('7-Day & Heatmap', maxLines: 1))),
            Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text('Bathrooms & Rooms', maxLines: 1))),
            Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text('Logbook', maxLines: 1))),
          ],
        ),
      ),
      body: Stack(
        children: [
          TabBarView(
            controller: _tabController,
            children: [
              // ================= TAB 1: TODAY'S DUTIES =================
              SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Pending Swap Requests Banner (Requirement 1 & 2)
                    if (pendingSwapsForMe.isNotEmpty) ...[
                      ...pendingSwapsForMe.map((swap) {
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.brightOrange.withOpacity(0.15),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppTheme.brightOrange.withOpacity(0.4)),
                          ),
                          child: Row(
                            children: [
                              const Icon(Icons.swap_horiz_rounded, color: AppTheme.brightOrange, size: 24),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  '${swap.fromMemberName} requested to swap ${swap.type} duty with you!',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12,
                                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                  ),
                                ),
                              ),
                              ElevatedButton(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.brightGreen,
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                  minimumSize: Size.zero,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                                onPressed: () => _acceptSwap(swap),
                                child: const Text('Accept', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],

                    // Date & Off-Day Banner
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceColor(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppTheme.borderColor(context)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_today_rounded, color: AppTheme.brightOrange, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              DateFormat('EEEE, MMMM d, yyyy').format(_today),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Poppins',
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                                color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                              ),
                            ),
                          ),
                          if (isFridayOrSunday) ...[
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                              decoration: BoxDecoration(
                                color: AppTheme.brightOrange.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(color: AppTheme.brightOrange.withOpacity(0.35)),
                              ),
                              child: Text(
                                '$dayOfWeek OFF',
                                style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),

                    const SizedBox(height: 16),

                    // 1. Kitchen Duty Today (Requirement 22: Bright Red Icon)
                    _buildDutyCard(
                      dutyKey: 'kitchen',
                      title: 'Kitchen Cleaning Rotation',
                      subtitle: 'Daily rotating order for all flatmates',
                      icon: Icons.soup_kitchen_rounded,
                      iconColor: AppTheme.brightRed,
                      member: dutiesToday.kitchenMember,
                      isDone: kitchenDone,
                      onToggle: () {
                        _verifyAndToggleDuty(dutiesToday.kitchenMember, 'kitchen', 'Kitchen Cleaning', () {
                          _toggleDuty('kitchen', 'Kitchen Cleaning', dutiesToday.kitchenMember);
                        });
                      },
                    ),

                    const SizedBox(height: 14),

                    // 2. Laundry Duty Today (Requirement 12: Laundry Twin-Capsule Widget)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceColor(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.borderColor(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              // Requirement 16 & 7: Spinning Laundry Rotor (stops when both done)
                              RotationTransition(
                                turns: bothLaundryDone ? const AlwaysStoppedAnimation(0.0) : _rotorController,
                                child: AppTheme.neonBadge(
                                  icon: Icons.local_laundry_service_rounded,
                                  color: AppTheme.brightGreen, // Requirement 22: Cleaning/laundry bright green
                                  size: 38,
                                  iconSize: 20,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            'Laundry Turn',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontFamily: 'Poppins',
                                              fontSize: 14,
                                              fontWeight: FontWeight.bold,
                                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                            ),
                                          ),
                                        ),
                                        if (bothLaundryDone) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: AppTheme.brightGreen.withOpacity(0.15),
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(color: AppTheme.brightGreen.withOpacity(0.4)),
                                            ),
                                            child: const Text('DONE ✨', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    const Text(
                                      'Rotating 2 members wash uniforms daily',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 6),
                              // Requirement 2: Laundry Slot Trade Marketplace
                              InkWell(
                                onTap: () => _openRequestSwapDialog('Laundry', dutiesToday.laundryMembers.firstOrNull),
                                borderRadius: BorderRadius.circular(8),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AppTheme.brightOrange.withOpacity(0.12),
                                    borderRadius: BorderRadius.circular(8),
                                    border: Border.all(color: AppTheme.brightOrange.withOpacity(0.3)),
                                  ),
                                  child: const Text('Trade Slot', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange)),
                                ),
                              ),
                            ],
                          ),

                          const SizedBox(height: 14),

                          // Twin Capsules
                          Row(
                            children: dutiesToday.laundryMembers.map((m) {
                              final lKey = 'laundry_${m.id}';
                              final isDone = widget.storage.isChoreDone(_todayKey, lKey);

                              return Expanded(
                                child: Container(
                                  margin: const EdgeInsets.symmetric(horizontal: 3),
                                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                    borderRadius: BorderRadius.circular(14),
                                    border: Border.all(
                                      color: isDone ? AppTheme.brightGreen : Colors.transparent,
                                      width: 1.2,
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      _buildAvatarWithNeonRing(m, isDone: isDone, size: 24),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                            // Requirement 19: name green if done
                                            Text(
                                              m.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: isDone ? AppTheme.brightGreen : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                              ),
                                            ),
                                            Row(
                                              children: [
                                                Container(
                                                  width: 5,
                                                  height: 5,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    color: isDone ? AppTheme.brightGreen : AppTheme.brightOrange,
                                                  ),
                                                ),
                                                const SizedBox(width: 3),
                                                Expanded(
                                                  child: FittedBox(
                                                    fit: BoxFit.scaleDown,
                                                    alignment: Alignment.centerLeft,
                                                    child: Text(
                                                      isDone ? 'Finished' : 'Washing',
                                                      maxLines: 1,
                                                      style: TextStyle(
                                                        fontSize: 10,
                                                        fontWeight: FontWeight.w600,
                                                        color: isDone ? AppTheme.brightGreen : AppTheme.brightOrange,
                                                      ),
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 2),
                                      _buildMorphingCheckbox(
                                        isDone: isDone,
                                        onToggle: () {
                                          _verifyAndToggleDuty(m, lKey, 'Laundry Turn', () {
                                            _toggleDuty(lKey, 'Laundry Turn', m);
                                          });
                                        },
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

                    const SizedBox(height: 14),

                    // 3. Weekly Bathroom Duties (Always show This Week's Cleaner Name; Tick ONLY on Friday/Sunday)
                    if (showB1 || showB2) ...[
                      if (showB1) ...[
                        _buildDutyCard(
                          dutyKey: 'bath1',
                          title: 'Bathroom 1 (This Week)',
                          subtitle: isFridayOrSunday
                              ? 'Weekly deep-clean on ${b1CleanerToday.offDay} off-day'
                              : 'Scheduled this week (${b1CleanerToday.offDay}) • Tick on Fri/Sun',
                          icon: Icons.bathtub_rounded,
                          iconColor: AppTheme.brightCyan,
                          member: b1CleanerToday,
                          isDone: bath1Done,
                          isBathroomDuty: true,
                          canToggle: isFridayOrSunday,
                          onToggle: () {
                            _verifyAndToggleDuty(b1CleanerToday, 'bath1', 'Bathroom 1 Cleaning', () {
                              _toggleDuty('bath1', 'Bathroom 1 Cleaning', b1CleanerToday);
                            });
                          },
                        ),
                        if (showB2) const SizedBox(height: 14),
                      ],
                      if (showB2) ...[
                        _buildDutyCard(
                          dutyKey: 'bath2',
                          title: 'Bathroom 2 (This Week)',
                          subtitle: isFridayOrSunday
                              ? 'Weekly deep-clean on ${b2CleanerToday.offDay} off-day'
                              : 'Scheduled this week (${b2CleanerToday.offDay}) • Tick on Fri/Sun',
                          icon: Icons.bathtub_rounded,
                          iconColor: AppTheme.brightCyan,
                          member: b2CleanerToday,
                          isDone: bath2Done,
                          isBathroomDuty: true,
                          canToggle: isFridayOrSunday,
                          onToggle: () {
                            _verifyAndToggleDuty(b2CleanerToday, 'bath2', 'Bathroom 2 Cleaning', () {
                              _toggleDuty('bath2', 'Bathroom 2 Cleaning', b2CleanerToday);
                            });
                          },
                        ),
                      ],
                    ],

                    const SizedBox(height: 14),

                    // 4. Weekly Room Cleaning Duties (Always show This Week's Room 1, 2, 3 Cleaners; Tick ONLY on Friday/Sunday)
                    if (r1Weekly != null || r2Weekly != null || r3Weekly != null) ...[
                      if (r1Weekly != null) ...[
                        _buildDutyCard(
                          dutyKey: 'room1',
                          title: 'Room 1 (This Week)',
                          subtitle: isFridayOrSunday
                              ? 'Weekly room clean on ${r1Weekly.offDay} off-day'
                              : 'Scheduled this week (${r1Weekly.offDay}) • Tick on Fri/Sun',
                          icon: Icons.bedroom_parent_rounded,
                          iconColor: AppTheme.royalBlue,
                          member: r1Weekly,
                          isDone: widget.storage.isWeeklyChoreDoneForWeek(_today, 'room1'),
                          canToggle: isFridayOrSunday,
                          onToggle: () {
                            _verifyAndToggleDuty(r1Weekly, 'room1', 'Room 1 Cleaning', () {
                              _toggleDuty('room1', 'Room 1 Cleaning', r1Weekly);
                            });
                          },
                        ),
                        if (r2Weekly != null || r3Weekly != null) const SizedBox(height: 14),
                      ],
                      if (r2Weekly != null) ...[
                        _buildDutyCard(
                          dutyKey: 'room2',
                          title: 'Room 2 (This Week)',
                          subtitle: isFridayOrSunday
                              ? 'Weekly room clean on ${r2Weekly.offDay} off-day'
                              : 'Scheduled this week (${r2Weekly.offDay}) • Tick on Fri/Sun',
                          icon: Icons.bedroom_parent_rounded,
                          iconColor: AppTheme.brightCyan,
                          member: r2Weekly,
                          isDone: widget.storage.isWeeklyChoreDoneForWeek(_today, 'room2'),
                          canToggle: isFridayOrSunday,
                          onToggle: () {
                            _verifyAndToggleDuty(r2Weekly, 'room2', 'Room 2 Cleaning', () {
                              _toggleDuty('room2', 'Room 2 Cleaning', r2Weekly);
                            });
                          },
                        ),
                        if (r3Weekly != null) const SizedBox(height: 14),
                      ],
                      if (r3Weekly != null) ...[
                        _buildDutyCard(
                          dutyKey: 'room3',
                          title: 'Room 3 (This Week)',
                          subtitle: isFridayOrSunday
                              ? 'Weekly room clean on ${r3Weekly.offDay} off-day'
                              : 'Scheduled this week (${r3Weekly.offDay}) • Tick on Fri/Sun',
                          icon: Icons.bedroom_parent_rounded,
                          iconColor: AppTheme.electricPurple,
                          member: r3Weekly,
                          isDone: widget.storage.isWeeklyChoreDoneForWeek(_today, 'room3'),
                          canToggle: isFridayOrSunday,
                          onToggle: () {
                            _verifyAndToggleDuty(r3Weekly, 'room3', 'Room 3 Cleaning', () {
                              _toggleDuty('room3', 'Room 3 Cleaning', r3Weekly);
                            });
                          },
                        ),
                      ],
                    ],
                  ],
                ),
              ),

              // ================= TAB 2: 7-DAY ROTA, HEATMAP & MONTHLY CALENDAR =================
              SingleChildScrollView(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Requirement 13: High-Contrast OLED Duty Heatmap
                    _buildOledDutyHeatmap(),

                    const SizedBox(height: 16),
                    _buildInteractiveMonthlyCalendar(isDark),

                    const SizedBox(height: 18),

                    const Text(
                      'Upcoming 7-Day Duty Schedule',
                      style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15),
                    ),
                    const SizedBox(height: 10),

                    // 7 Days List
                    ...List.generate(7, (index) {
                      final targetDate = _today.add(Duration(days: index));
                      final duties = RotationService.getDutiesForDate(targetDate, _members);
                      final dayStr = DateFormat('EEEE, MMM d').format(targetDate);
                      final dayName = DateFormat('EEEE').format(targetDate);
                      final targetDateKey = DateFormat('yyyy-MM-dd').format(targetDate);

                      final isTargetFri = dayName == 'Friday';
                      final isTargetSun = dayName == 'Sunday';

                      // Kitchen done check
                      final kMember = duties.kitchenMember;
                      final isKitchenDone = kMember != null && widget.storage.isChoreDone(targetDateKey, 'kitchen');

                      // Bathroom cleaner presence
                      final hasB1 = duties.bathroom1Cleaner != null;
                      final hasB2 = duties.bathroom2Cleaner != null;

                      return Container(
                        margin: const EdgeInsets.only(bottom: 10),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: AppTheme.surfaceColor(context),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: index == 0 ? AppTheme.brightOrange.withOpacity(0.5) : AppTheme.borderColor(context),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  flex: 3,
                                  child: Text(
                                    index == 0 ? 'Today ($dayStr)' : dayStr,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 13.5,
                                      color: index == 0 ? AppTheme.brightOrange : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                    ),
                                  ),
                                ),
                                if (isTargetFri || isTargetSun) ...[
                                  const SizedBox(width: 6),
                                  Flexible(
                                    flex: 2,
                                    child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.brightOrange.withOpacity(0.12),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: AppTheme.brightOrange.withOpacity(0.35)),
                                        ),
                                        child: Text(
                                          '$dayName Off / Deep Clean',
                                          maxLines: 1,
                                          style: const TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const Divider(height: 14),

                            // Requirement 1: Member name changes to bright green if duties done
                            Row(
                              children: [
                                const Icon(Icons.soup_kitchen_rounded, size: 15, color: AppTheme.brightRed),
                                const SizedBox(width: 6),
                                const Text('Kitchen: ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                                Flexible(
                                  child: Text(
                                    kMember?.name ?? '—',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: isKitchenDone ? FontWeight.bold : FontWeight.normal,
                                      color: isKitchenDone ? AppTheme.brightGreen : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                    ),
                                  ),
                                ),
                                if (isKitchenDone) ...[
                                  const SizedBox(width: 4),
                                  const Icon(Icons.check_circle_rounded, size: 13, color: AppTheme.brightGreen),
                                ],
                              ],
                            ),
                            const SizedBox(height: 4),

                            // Requirement 1: Laundry names change to bright green if done
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Icon(Icons.local_laundry_service_rounded, size: 15, color: AppTheme.brightGreen),
                                const SizedBox(width: 6),
                                const Text('Laundry: ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                                Expanded(
                                  child: Wrap(
                                    spacing: 4,
                                    crossAxisAlignment: WrapCrossAlignment.center,
                                    children: duties.laundryMembers.asMap().entries.map((entry) {
                                      final m = entry.value;
                                      final isLast = entry.key == duties.laundryMembers.length - 1;
                                      final isDone = widget.storage.isChoreDone(targetDateKey, 'laundry_${m.id}');
                                      return Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Flexible(
                                            child: Text(
                                              m.name,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: isDone ? FontWeight.bold : FontWeight.normal,
                                                color: isDone ? AppTheme.brightGreen : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                              ),
                                            ),
                                          ),
                                          if (isDone) ...[
                                            const SizedBox(width: 3),
                                            const Icon(Icons.check_circle_rounded, size: 12, color: AppTheme.brightGreen),
                                          ],
                                          if (!isLast)
                                            const Text(' & ', style: TextStyle(fontSize: 11.5, color: AppTheme.mutedSlate)),
                                        ],
                                      );
                                    }).toList(),
                                  ),
                                ),
                              ],
                            ),

                            // Requirement 2 & 3: 1 BATHROOM - 1 MEMBER - WEEKLY ONCE POLICY
                            // Only show particular day bathroom cleaning member (e.g. Friday only, not Sunday)
                            if (hasB1 || hasB2) ...[
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  const Icon(Icons.bathtub_rounded, size: 15, color: AppTheme.brightCyan),
                                  const SizedBox(width: 6),
                                  const Text('Bathrooms: ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                                  Expanded(
                                    child: Wrap(
                                      spacing: 6,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        if (hasB1) ...[
                                          Builder(builder: (context) {
                                            final b1 = duties.bathroom1Cleaner!;
                                            final isDone = widget.storage.isWeeklyChoreDoneForWeek(targetDate, 'bath1');
                                            return Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text('B1: ', style: TextStyle(fontSize: 11.5, color: AppTheme.brightCyan.withOpacity(0.8), fontWeight: FontWeight.w600)),
                                                Flexible(
                                                  child: Text(
                                                    b1.name,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight: isDone ? FontWeight.bold : FontWeight.normal,
                                                      color: isDone ? AppTheme.brightGreen : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                                    ),
                                                  ),
                                                ),
                                                if (isDone) ...[
                                                  const SizedBox(width: 3),
                                                  const Icon(Icons.check_circle_rounded, size: 12, color: AppTheme.brightGreen),
                                                ],
                                              ],
                                            );
                                          }),
                                        ],
                                        if (hasB1 && hasB2)
                                          const Text(' | ', style: TextStyle(fontSize: 11.5, color: AppTheme.mutedSlate)),
                                        if (hasB2) ...[
                                          Builder(builder: (context) {
                                            final b2 = duties.bathroom2Cleaner!;
                                            final isDone = widget.storage.isWeeklyChoreDoneForWeek(targetDate, 'bath2');
                                            return Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text('B2: ', style: TextStyle(fontSize: 11.5, color: AppTheme.brightCyan.withOpacity(0.8), fontWeight: FontWeight.w600)),
                                                Flexible(
                                                  child: Text(
                                                    b2.name,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight: isDone ? FontWeight.bold : FontWeight.normal,
                                                      color: isDone ? AppTheme.brightGreen : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                                    ),
                                                  ),
                                                ),
                                                if (isDone) ...[
                                                  const SizedBox(width: 3),
                                                  const Icon(Icons.check_circle_rounded, size: 12, color: AppTheme.brightGreen),
                                                ],
                                              ],
                                            );
                                          }),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (duties.room1Cleaner != null ||
                                duties.room2Cleaner != null ||
                                duties.room3Cleaner != null) ...[
                              const SizedBox(height: 4),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  const Icon(Icons.bedroom_parent_rounded, size: 15, color: AppTheme.electricPurple),
                                  const SizedBox(width: 6),
                                  const Text('Rooms: ', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                                  Expanded(
                                    child: Wrap(
                                      spacing: 6,
                                      runSpacing: 2,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        for (final entry in [
                                          if (duties.room1Cleaner != null) MapEntry('R1', MapEntry('room1', duties.room1Cleaner!)),
                                          if (duties.room2Cleaner != null) MapEntry('R2', MapEntry('room2', duties.room2Cleaner!)),
                                          if (duties.room3Cleaner != null) MapEntry('R3', MapEntry('room3', duties.room3Cleaner!)),
                                        ])
                                          Builder(builder: (context) {
                                            final label = entry.key;
                                            final keyName = entry.value.key;
                                            final rmMember = entry.value.value;
                                            final isRoomDone = widget.storage.isWeeklyChoreDoneForWeek(targetDate, keyName);
                                            return Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  '$label: ',
                                                  style: TextStyle(fontSize: 11.5, color: AppTheme.electricPurple.withOpacity(0.9), fontWeight: FontWeight.w600),
                                                ),
                                                Flexible(
                                                  child: Text(
                                                    rmMember.name,
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight: isRoomDone ? FontWeight.bold : FontWeight.normal,
                                                      color: isRoomDone
                                                          ? AppTheme.brightGreen
                                                          : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                                    ),
                                                  ),
                                                ),
                                                if (isRoomDone) ...[
                                                  const SizedBox(width: 3),
                                                  const Icon(Icons.check_circle_rounded, size: 12, color: AppTheme.brightGreen),
                                                ],
                                              ],
                                            );
                                          }),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ],
                        ),
                      );
                    }),
                  ],
                ),
              ),

              // ================= TAB 3: BATHROOMS (6+6) SPLIT CARDS =================
              ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  // Role notice for non-admin
                  if (!isAdmin)
                    Container(
                      margin: const EdgeInsets.only(bottom: 12),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.brightCyan.withOpacity(0.12),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.brightCyan.withOpacity(0.3)),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.info_outline_rounded, size: 16, color: AppTheme.brightCyan),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'You are assigned to Bathroom $myGroup. Only Admin can edit or swap bathroom rosters.',
                              style: const TextStyle(fontFamily: 'Inter', fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.brightCyan),
                            ),
                          ),
                        ],
                      ),
                    ),

                  // Requirement 10: Bathroom 1 Card (Blue Glow Border)
                  if (isAdmin || myGroup == 1)
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceColor(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.brightBlue.withOpacity(0.6), width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.brightBlue.withOpacity(0.08),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ],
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
                                    AppTheme.neonBadge(icon: Icons.bathtub_rounded, color: AppTheme.brightBlue),
                                    const SizedBox(width: 10),
                                    const Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Bathroom 1', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15.5)),
                                          Text('6 Members Team • Weekly Clean', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text('${bath1Members.length} Staff', style: const TextStyle(fontSize: 12, color: AppTheme.brightBlue, fontWeight: FontWeight.bold)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ...bath1Members.map((m) {
                            final b1Weekly = RotationService.getWeeklyBathroomCleaner(1, _today, _members);
                            final isThisWeek = m.id == b1Weekly?.id;
                            final isB1Done = widget.storage.isWeeklyChoreDoneForWeek(_today, 'bath1');
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: _buildAvatarWithNeonRing(m, isDone: isThisWeek && isB1Done, size: 32),
                              title: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                  if (isThisWeek)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppTheme.brightBlue.withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: AppTheme.brightBlue.withOpacity(0.4)),
                                      ),
                                      child: const Text('THIS WEEK', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightBlue)),
                                    ),
                                  if (isThisWeek && isB1Done)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppTheme.brightGreen.withOpacity(0.18),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: AppTheme.brightGreen.withOpacity(0.5)),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.check_circle_rounded, size: 11, color: AppTheme.brightGreen),
                                          SizedBox(width: 3),
                                          Text('DONE', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              subtitle: Text(
                                isThisWeek ? 'Assigned weekly cleaner • Off-Day: ${m.offDay}' : 'Shop Off-Day: ${m.offDay}',
                                style: TextStyle(fontSize: 11, color: isThisWeek ? AppTheme.brightBlue : AppTheme.mutedSlate),
                              ),
                              trailing: isAdmin
                                  ? IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                      icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.brightOrange),
                                      onPressed: () => _openOffDayWizard(m),
                                    )
                                  : const Icon(Icons.lock_outline_rounded, size: 16, color: AppTheme.mutedSlate),
                            );
                          }),
                        ],
                      ),
                    ),

                  const SizedBox(height: 16),

                  // Requirement 10: Bathroom 2 Card (Emerald Glow Border)
                  if (isAdmin || myGroup == 2)
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceColor(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.brightGreen.withOpacity(0.6), width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.brightGreen.withOpacity(0.08),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ],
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
                                    AppTheme.neonBadge(icon: Icons.bathtub_rounded, color: AppTheme.brightGreen),
                                    const SizedBox(width: 10),
                                    const Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Bathroom 2', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15.5)),
                                          Text('6 Members Team • Weekly Clean', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text('${bath2Members.length} Staff', style: const TextStyle(fontSize: 12, color: AppTheme.brightGreen, fontWeight: FontWeight.bold)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          ...bath2Members.map((m) {
                            final b2Weekly = RotationService.getWeeklyBathroomCleaner(2, _today, _members);
                            final isThisWeek = m.id == b2Weekly?.id;
                            final isB2Done = widget.storage.isWeeklyChoreDoneForWeek(_today, 'bath2');
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: _buildAvatarWithNeonRing(m, isDone: isThisWeek && isB2Done, size: 32),
                              title: Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                  if (isThisWeek)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppTheme.brightGreen.withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: AppTheme.brightGreen.withOpacity(0.4)),
                                      ),
                                      child: const Text('THIS WEEK', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                                    ),
                                  if (isThisWeek && isB2Done)
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                      decoration: BoxDecoration(
                                        color: AppTheme.brightGreen.withOpacity(0.18),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: AppTheme.brightGreen.withOpacity(0.5)),
                                      ),
                                      child: const Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(Icons.check_circle_rounded, size: 11, color: AppTheme.brightGreen),
                                          SizedBox(width: 3),
                                          Text('DONE', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                                        ],
                                      ),
                                    ),
                                ],
                              ),
                              subtitle: Text(
                                isThisWeek ? 'Assigned weekly cleaner • Off-Day: ${m.offDay}' : 'Shop Off-Day: ${m.offDay}',
                                style: TextStyle(fontSize: 11, color: isThisWeek ? AppTheme.brightGreen : AppTheme.mutedSlate),
                              ),
                              trailing: isAdmin
                                  ? IconButton(
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                      icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.brightOrange),
                                      onPressed: () => _openOffDayWizard(m),
                                    )
                                  : const Icon(Icons.lock_outline_rounded, size: 16, color: AppTheme.mutedSlate),
                            );
                          }),
                        ],
                      ),
                    ),

                  const SizedBox(height: 20),
                  Row(
                    children: [
                      const Icon(Icons.meeting_room_rounded, color: AppTheme.brightPurple, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Accommodation Rooms (3 Rooms)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),

                  // Room 1, Room 2, Room 3 Cards
                  ...[1, 2, 3].map((roomNum) {
                    final rMembers = _members.where((m) => !m.isViewer && m.roomNumber == roomNum).toList();
                    final weeklyCleaner = RotationService.getWeeklyRoomCleaner(roomNum, _today, _members);
                    final color = roomNum == 1 ? AppTheme.royalBlue : (roomNum == 2 ? AppTheme.brightCyan : AppTheme.brightPurple);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 16),
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceColor(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: color.withOpacity(0.6), width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: color.withOpacity(0.08),
                            blurRadius: 12,
                            spreadRadius: 1,
                          ),
                        ],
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
                                    AppTheme.neonBadge(icon: Icons.bedroom_parent_rounded, color: color),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text('Room $roomNum', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15.5)),
                                          Text('${rMembers.length} Members • Weekly Clean (Fri/Sun)', maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text('${rMembers.length} Flatmates', style: TextStyle(fontSize: 12, color: color, fontWeight: FontWeight.bold)),
                            ],
                          ),
                          const SizedBox(height: 12),
                          if (rMembers.isEmpty)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 8),
                              child: Text('No members currently assigned to this room.', style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate)),
                            )
                          else
                            ...rMembers.map((m) {
                              final isThisWeek = m.id == weeklyCleaner?.id;
                              final isRoomDone = widget.storage.isWeeklyChoreDoneForWeek(_today, 'room$roomNum');
                              return ListTile(
                                contentPadding: EdgeInsets.zero,
                                leading: _buildAvatarWithNeonRing(m, isDone: isThisWeek && isRoomDone, size: 32),
                                title: Wrap(
                                  spacing: 6,
                                  runSpacing: 4,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  children: [
                                    Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
                                    if (isThisWeek)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.brightGreen.withOpacity(0.15),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: AppTheme.brightGreen.withOpacity(0.4)),
                                        ),
                                        child: const Text('THIS WEEK', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                                      ),
                                    if (isThisWeek && isRoomDone)
                                      Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.brightGreen.withOpacity(0.18),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: AppTheme.brightGreen.withOpacity(0.5)),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.check_circle_rounded, size: 11, color: AppTheme.brightGreen),
                                            SizedBox(width: 3),
                                            Text('DONE', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                                subtitle: Text(
                                  isThisWeek ? 'Assigned weekly cleaner • Off-Day: ${m.offDay}' : 'Shop Off-Day: ${m.offDay}',
                                  style: TextStyle(fontSize: 11, color: isThisWeek ? AppTheme.brightGreen : AppTheme.mutedSlate),
                                ),
                                trailing: isAdmin
                                    ? IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                                        icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.brightOrange),
                                        onPressed: () => _openOffDayWizard(m),
                                      )
                                    : const Icon(Icons.lock_outline_rounded, size: 16, color: AppTheme.mutedSlate),
                              );
                            }),
                        ],
                      ),
                    );
                  }),
                ],
              ),

              // ================= TAB 4: SEARCHABLE DUTY LOGBOOK =================
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    // Search Bar
                    TextField(
                      onChanged: (val) => setState(() => _logSearchQuery = val.trim().toLowerCase()),
                      style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                      decoration: InputDecoration(
                        hintText: 'Search logbook by member or duty...',
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Filter Chips (Includes Room Cleaning)
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: ['All', 'Kitchen', 'Laundry', 'Bathroom', 'Room'].map((cat) {
                          final isSelected = _selectedLogFilter == cat;
                          return Padding(
                            padding: const EdgeInsets.only(right: 6),
                            child: ChoiceChip(
                              selected: isSelected,
                              label: Text(cat),
                              selectedColor: AppTheme.brightOrange,
                              backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                              labelStyle: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: isSelected ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                              ),
                              onSelected: (val) {
                                if (val) setState(() => _selectedLogFilter = cat);
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Logs List (From December 2026 onwards)
                    Expanded(
                      child: Builder(
                        builder: (context) {
                          final decCutoff = DateTime(2026, 12, 1);
                          final allLogs = widget.storage.getChoreLogs();
                          final filtered = allLogs.where((l) {
                            if (l.timestamp.isBefore(decCutoff)) return false;
                            if (_selectedLogFilter != 'All' && !l.dutyName.toLowerCase().contains(_selectedLogFilter.toLowerCase())) {
                              return false;
                            }
                            if (_logSearchQuery.isNotEmpty) {
                              final matchMember = l.memberName.toLowerCase().contains(_logSearchQuery);
                              final matchDuty = l.dutyName.toLowerCase().contains(_logSearchQuery);
                              final matchCover = l.coveredByName != null && l.coveredByName!.toLowerCase().contains(_logSearchQuery);
                              if (!matchMember && !matchDuty && !matchCover) return false;
                            }
                            return true;
                          }).toList();

                          if (filtered.isEmpty) {
                            return Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.history_toggle_off_rounded, size: 40, color: AppTheme.mutedSlate.withOpacity(0.5)),
                                  const SizedBox(height: 8),
                                  const Text('No chore activity logs found.', style: TextStyle(color: AppTheme.mutedSlate, fontSize: 13)),
                                ],
                              ),
                            );
                          }

                          return ListView.builder(
                            itemCount: filtered.length,
                            itemBuilder: (context, idx) {
                              final item = filtered[idx];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppTheme.surfaceColor(context),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(color: AppTheme.borderColor(context)),
                                ),
                                child: Row(
                                  children: [
                                    const Icon(Icons.check_circle_rounded, color: AppTheme.brightGreen, size: 20),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            item.dutyName,
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontWeight: FontWeight.bold,
                                              fontSize: 13,
                                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            item.isCovered
                                                ? 'Done by: ${item.memberName} (Covered by ${item.coveredByName})'
                                                : 'Done by: ${item.memberName}',
                                            style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      DateFormat('MMM d, hh:mm a').format(item.timestamp),
                                      style: const TextStyle(fontSize: 10.5, color: AppTheme.mutedSlate),
                                    ),
                                  ],
                                ),
                              );
                            },
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
