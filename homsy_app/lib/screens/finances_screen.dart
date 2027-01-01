import 'dart:async';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:path_provider/path_provider.dart';

import '../constants/expense_categories.dart';
import '../models/expense_item.dart';
import '../models/member.dart';
import '../models/company_settings.dart';
import '../services/storage_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/settlement_service.dart';
import '../theme/app_theme.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/global_expense_dialog.dart';
import '../widgets/member_avatar.dart';
import '../widgets/settings_animated_widgets.dart';
import '../widgets/universal_image.dart';

// --- Tactile Haptic Tap Wrapper (Requirement 26: 0.97x Scale Down) ---
class HapticScaleTap extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  const HapticScaleTap({
    super.key,
    required this.child,
    this.onTap,
    this.onLongPress,
  });

  @override
  State<HapticScaleTap> createState() => _HapticScaleTapState();
}

class _HapticScaleTapState extends State<HapticScaleTap> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) {
        HapticFeedback.lightImpact();
        setState(() => _isPressed = true);
      },
      onTapUp: (_) => setState(() => _isPressed = false),
      onTapCancel: () => setState(() => _isPressed = false),
      onTap: widget.onTap,
      onLongPress: widget.onLongPress,
      child: AnimatedScale(
        scale: _isPressed ? 0.97 : 1.0,
        duration: const Duration(milliseconds: 90),
        curve: Curves.easeInOut,
        child: widget.child,
      ),
    );
  }
}

class MemberOverspendStatus {
  final Member member;
  final String monthKey;
  final bool isOngoingCycle;
  final double openingBalance;
  final double outOfPocketPaid;
  final double overspendShare;
  final double forwardedBalance;
  final double? customPaidAmount;
  final double receivedFromMemberTotal;
  final double paidToMemberTotal;
  final double clearingFromLaterTotal;
  final List<Map<String, dynamic>> paymentHistory;
  final bool openingCleared;
  final double netAmountToPay;
  final bool isPaid;
  final int activeDays;
  final int totalDaysInMonth;

  MemberOverspendStatus({
    required this.member,
    this.monthKey = '',
    this.isOngoingCycle = false,
    this.openingBalance = 0.0,
    required this.outOfPocketPaid,
    required this.overspendShare,
    required this.forwardedBalance,
    this.customPaidAmount,
    this.receivedFromMemberTotal = 0.0,
    this.paidToMemberTotal = 0.0,
    this.clearingFromLaterTotal = 0.0,
    this.paymentHistory = const [],
    this.openingCleared = false,
    required this.netAmountToPay,
    required this.isPaid,
    this.activeDays = 0,
    this.totalDaysInMonth = 0,
  });
}

class FinancesScreen extends StatefulWidget {
  final StorageService storage;

  const FinancesScreen({super.key, required this.storage});

  @override
  State<FinancesScreen> createState() => FinancesScreenState();
}

class FinancesScreenState extends State<FinancesScreen> with TickerProviderStateMixin {
  late List<ExpenseItem> _expenses;
  late List<Member> _members;
  late CompanySettings _settings;
  Member? _currentMember;
  late TabController _tabController;
  late String _selectedMonthKey;

  // Search & Filter state
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  String? _selectedCategoryFilter;

  // Animation Controllers
  late AnimationController _countUpController;
  late Animation<double> _countUpAnimation;
  late AnimationController _donutSweepController;
  late Animation<double> _donutSweepAnimation;
  late AnimationController _alarmPulseController;
  late Animation<double> _alarmPulseAnimation;

  // Rubber-band stamp bounce tracking (Requirement 21)
  final Set<String> _rubberBandStampedMembers = {};

  void resetToFirstTab() {
    if (mounted && _tabController.index != 0) {
      _tabController.index = 0;
    }
  }

  void switchToTab(int index) {
    if (mounted && index >= 0 && index < _tabController.length) {
      _tabController.animateTo(index);
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(() {
      if (_tabController.index == 0 && !_tabController.indexIsChanging) {
        _countUpController.forward(from: 0.0);
        _donutSweepController.forward(from: 0.0);
      }
    });
    final now = DateTime.now();
    _selectedMonthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    // Requirement 19: Animated Number Count-Up (from 0 to 1 with smooth decrescendo)
    _countUpController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
    _countUpAnimation = CurvedAnimation(parent: _countUpController, curve: Curves.easeOutCubic);
    _countUpController.forward();

    // Requirement 20: SVG Donut Arc Drawing Animation (clockwise sweep)
    _donutSweepController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _donutSweepAnimation = CurvedAnimation(parent: _donutSweepController, curve: Curves.easeOutCubic);
    _donutSweepController.forward();

    // Requirement 22: Pulsing Overspend Alarm Glow
    _alarmPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat(reverse: true);
    _alarmPulseAnimation = Tween<double>(begin: 0.35, end: 1.0).animate(
      CurvedAnimation(parent: _alarmPulseController, curve: Curves.easeInOut),
    );

    _load();
    widget.storage.addListener(_load);
  }

  @override
  void dispose() {
    widget.storage.removeListener(_load);
    _tabController.dispose();
    _countUpController.dispose();
    _donutSweepController.dispose();
    _alarmPulseController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _expenses = widget.storage.getExpenses();
      _members = widget.storage.getMembers();
      _settings = widget.storage.getSettings();
      _currentMember = widget.storage.getLoggedInMember();
    });
  }

  String get _displaySelectedMonth {
    final dt = DateTime.tryParse('$_selectedMonthKey-01');
    if (dt != null) {
      return DateFormat('MMMM yyyy').format(dt);
    }
    return _selectedMonthKey;
  }

  String get _shortSelectedMonth {
    final dt = DateTime.tryParse('$_selectedMonthKey-01');
    if (dt != null) {
      return DateFormat('MMM yyyy').format(dt);
    }
    return _selectedMonthKey;
  }

  void _showMonthSelectorDialog() {
    final now = DateTime.now();
    final isDark = AppTheme.isDark(context);

    // Generate list of the past 12 months starting from current month
    final List<DateTime> monthList = [];
    for (int i = 0; i < 12; i++) {
      monthList.add(DateTime(now.year, now.month - i, 1));
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        return Container(
          height: MediaQuery.of(context).size.height * 0.65,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF111018) : Colors.white,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            border: Border.all(color: AppTheme.brightRed.withOpacity(0.35)),
          ),
          child: Column(
            children: [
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
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.calendar_month_rounded, color: AppTheme.brightRed, size: 22),
                        const SizedBox(width: 8),
                        Text(
                          'Select Billing Month',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                          ),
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
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: monthList.length,
                  itemBuilder: (context, idx) {
                    final m = monthList[idx];
                    final key = '${m.year}-${m.month.toString().padLeft(2, '0')}';
                    final isSelected = key == _selectedMonthKey;
                    final isCurrentMonth = m.year == now.year && m.month == now.month;
                    final monthName = DateFormat('MMMM yyyy').format(m);

                    // Calculate expenses strictly for this calendar month (1st to 30/31st)
                    final monthExpenses = _expenses
                        .where((e) => SettlementService.monthKeyForDate(e.date) == key)
                        .toList();
                    final totalMonthSpent = monthExpenses.fold(0.0, (sum, e) => sum + e.amount);

                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? AppTheme.brightRed.withOpacity(0.12)
                            : (isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC)),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isSelected
                              ? AppTheme.brightRed
                              : (isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                          width: isSelected ? 1.5 : 1.0,
                        ),
                      ),
                      child: ListTile(
                        onTap: () {
                          setState(() {
                            _selectedMonthKey = key;
                          });
                          Navigator.pop(ctx);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('📅 Switched to $monthName'),
                              duration: const Duration(seconds: 2),
                              behavior: SnackBarBehavior.floating,
                              backgroundColor: AppTheme.brightRed,
                            ),
                          );
                        },
                        leading: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: (isSelected ? AppTheme.brightRed : AppTheme.mutedSlate).withOpacity(0.15),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.calendar_today_rounded,
                            size: 18,
                            color: isSelected ? AppTheme.brightRed : AppTheme.mutedSlate,
                          ),
                        ),
                        title: Row(
                          children: [
                            Text(
                              monthName,
                              style: TextStyle(
                                fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                                fontSize: 13.5,
                                color: isSelected
                                    ? AppTheme.brightRed
                                    : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                              ),
                            ),
                            if (isCurrentMonth) ...[
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                decoration: BoxDecoration(
                                  color: AppTheme.brightGreen.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Text(
                                  'ACTIVE',
                                  style: TextStyle(fontSize: 9, fontWeight: FontWeight.bold, color: AppTheme.brightGreen),
                                ),
                              ),
                            ],
                          ],
                        ),
                        subtitle: Text(
                          monthExpenses.isEmpty
                              ? '0 expenses recorded'
                              : '${monthExpenses.length} records • AED ${totalMonthSpent.toStringAsFixed(2)}',
                          style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                        ),
                        trailing: isSelected
                            ? const Icon(Icons.check_circle_rounded, color: AppTheme.brightRed, size: 20)
                            : const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: AppTheme.mutedSlate),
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
  }

  List<Member> get _financeMembers => _members.where((m) => !m.isViewer).toList();
  int get _budgetMemberCount => SettlementService.budgetMemberCountForMonth(_members, _selectedMonthKey);
  double get _baseBudget => _settings.allowancePerMember * _budgetMemberCount;
  double get _extraBudget => widget.storage.getTotalExtraBudget(_selectedMonthKey);
  double get _totalBudget => _baseBudget + _extraBudget;

  List<ExpenseItem> get _monthExpenses {
    return SettlementService.expensesForMonth(_expenses, _selectedMonthKey);
  }

  double get _usedCompanyCard {
    return _monthExpenses
        .where((e) => e.isCompanyCard)
        .fold(0.0, (sum, e) => sum + e.amount);
  }

  double get _memberOutofPocket {
    return _monthExpenses
        .where((e) => !e.isCompanyCard)
        .fold(0.0, (sum, e) => sum + e.amount);
  }

  double get _totalSpentMonth => _usedCompanyCard + _memberOutofPocket;

  double get _totalOverspend => _totalSpentMonth > _totalBudget ? (_totalSpentMonth - _totalBudget) : 0.0;
  double get _overspendPerMember => _getCycleSummary().overspendPerMember;

  Map<String, double> _getCategoryBreakdown() {
    final Map<String, double> map = {};
    for (final c in ExpenseCategories.all) {
      map[c] = 0.0;
    }
    for (final exp in _monthExpenses) {
      final cat = ExpenseCategories.normalize(exp.category);
      map[cat] = (map[cat] ?? 0.0) + exp.amount;
    }
    return map;
  }

  CycleSettlementSummary _getCycleSummary({bool forceCloseTargetMonth = false}) {
    return SettlementService.calculate(
      targetMonthKey: _selectedMonthKey,
      members: _members,
      settings: _settings,
      expenses: _expenses,
      extraBudgets: widget.storage.getExtraBudgets(),
      overspendPaymentsByMonth: widget.storage.getAllOverspendPaymentsByMonth(),
      customPaymentsByMonth: widget.storage.getAllCustomPaymentsByMonth(),
      forwardedBalancesByMonth: widget.storage.getAllForwardedBalancesByMonth(),
      memberPaymentHistory: widget.storage.getMemberPaymentHistory(),
      archivedSettlements: widget.storage.getArchivedSettlements(),
      openingClearedMemberIds: widget.storage.getOpeningClearedMemberIds(),
      forceCloseTargetMonth: forceCloseTargetMonth,
    );
  }

  // --- Strict Calendar Cycle Separation, FIFO Cross-Month Clearing & Reimbursables ---
  List<MemberOverspendStatus> _getOverspendStatuses() {
    final summary = _getCycleSummary();
    return summary.memberCalculations
        .map(
          (c) => MemberOverspendStatus(
            member: c.member,
            monthKey: c.monthKey,
            isOngoingCycle: c.isOngoingCycle,
            openingBalance: c.openingBalance,
            outOfPocketPaid: c.outOfPocketPaid,
            overspendShare: c.overspendShare,
            forwardedBalance: c.forwardedBalance,
            customPaidAmount: c.customPaidAmount,
            receivedFromMemberTotal: c.receivedFromMemberTotal,
            paidToMemberTotal: c.paidToMemberTotal,
            clearingFromLaterTotal: c.clearingFromLaterTotal,
            paymentHistory: c.paymentHistory,
            openingCleared: c.openingCleared,
            netAmountToPay: c.netAmountToPay,
            isPaid: c.isPaid,
            activeDays: c.activeDays,
            totalDaysInMonth: c.totalDaysInMonth,
          ),
        )
        .toList();
  }

  // --- Requirement 14: Payday Countdown Clock Widget (5th of each month) ---
  int _getDaysUntilPayday() {
    final now = DateTime.now();
    DateTime payday;
    if (now.day <= 5) {
      payday = DateTime(now.year, now.month, 5);
    } else {
      payday = (now.month == 12)
          ? DateTime(now.year + 1, 1, 5)
          : DateTime(now.year, now.month + 1, 5);
    }
    final diff = payday.difference(DateTime(now.year, now.month, now.day)).inDays;
    return diff < 0 ? 0 : diff;
  }

  // --- Requirement 30: Only Admin Can Change Company Allowance ---
  void _openChangeAllowanceDialog() {
    final isAdmin = _currentMember?.isAdmin ?? false;
    if (!isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can change the company allowance!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final isDark = AppTheme.isDark(context);
    final controller = TextEditingController(text: _settings.allowancePerMember.toStringAsFixed(0));

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceColor(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Change Company Allowance',
          style: TextStyle(
            fontFamily: 'Poppins',
            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Company allocated amount per member:',
              style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: AppTheme.mutedSlate),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              style: TextStyle(
                fontFamily: 'Poppins',
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
              ),
              decoration: InputDecoration(
                prefixText: '${_settings.currency} ',
                filled: true,
                fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'Total flat budget: ${_settings.currency} New × ${_financeMembers.length} members',
              style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
            ),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightRed),
            onPressed: () async {
              final newAmount = double.tryParse(controller.text.trim());
              if (newAmount != null && newAmount > 0) {
                await widget.storage.updateCompanyAllowance(newAmount);
                _load();
                if (ctx.mounted) Navigator.pop(ctx);
              }
            },
            child: const Text('Save', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // --- Add Extra Custom Budget Top-Up with Description (Admin Only) ---
  void _openAddExtraBudgetDialog() {
    final isAdmin = _currentMember?.isAdmin ?? false;
    if (!isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can add extra custom budget top-ups!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final isDark = AppTheme.isDark(context);
    final amountController = TextEditingController();
    final descController = TextEditingController();

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceColor(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.add_card_rounded, color: AppTheme.brightGreen),
            const SizedBox(width: 10),
            Text(
              'Add Extra Budget Top-Up',
              style: TextStyle(
                fontFamily: 'Poppins',
                fontWeight: FontWeight.bold,
                fontSize: 16,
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
              Text(
                'Add custom top-up for month: $_selectedMonthKey',
                style: const TextStyle(fontFamily: 'Inter', fontSize: 12.5, color: AppTheme.mutedSlate),
              ),
              const SizedBox(height: 14),
              const Text('Extra Amount:', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, fontSize: 12)),
              const SizedBox(height: 6),
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                style: TextStyle(
                  fontFamily: 'Poppins',
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                ),
                decoration: InputDecoration(
                  prefixText: '${_settings.currency} ',
                  hintText: 'e.g. 500',
                  filled: true,
                  fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                ),
              ),
              const SizedBox(height: 14),
              const Text('Description / Note:', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w600, fontSize: 12)),
              const SizedBox(height: 6),
              TextField(
                controller: descController,
                style: TextStyle(fontFamily: 'Inter', fontSize: 13, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                decoration: InputDecoration(
                  hintText: 'e.g. Ramadan bonus, Sponsor deposit',
                  filled: true,
                  fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.brightGreen,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () async {
              final amt = double.tryParse(amountController.text.trim());
              final desc = descController.text.trim();
              if (amt == null || amt <= 0) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a valid amount!'), backgroundColor: AppTheme.brightRed),
                );
                return;
              }
              if (desc.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Please enter a description!'), backgroundColor: AppTheme.brightRed),
                );
                return;
              }

              await widget.storage.addExtraBudget(
                monthKey: _selectedMonthKey,
                amount: amt,
                description: desc,
                createdBy: _currentMember?.name ?? 'Admin',
              );
              CloudSyncService().syncNow(widget.storage, pushFirst: true);
              _load();
              if (ctx.mounted) Navigator.pop(ctx);
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text('✅ Added ${_settings.currency} ${amt.toStringAsFixed(2)} extra budget for $_selectedMonthKey!'),
                    backgroundColor: AppTheme.brightGreen,
                  ),
                );
              }
            },
            child: const Text('Add Top-Up', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );
  }

  // --- Requirement 1 & 2: AANI Mobile / UAE Bank QR Code Display Modal (Protected by Privacy Shield) ---
  void _openAaniQrModal() async {
    if (_settings.privacyShieldEnabled) {
      final verified = await PrivacyShieldDialog.verify(
        context,
        expectedPin: _settings.privacyPin,
        reason: 'Biometric authorization to view personal bank QR codes & IBANs',
      );
      if (!verified) return;
      if (!mounted) return;
    }

    final isDark = AppTheme.isDark(context);
    String selectedTab = 'company'; // 'company' or 'member'
    String selectedMemberId = _currentMember?.id ?? (_members.isNotEmpty ? _members.first.id : 'm1');

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (bCtx) => StatefulBuilder(
        builder: (context, setModalState) {
          final isCompany = selectedTab == 'company';
          final member = _members.firstWhere((m) => m.id == selectedMemberId, orElse: () => _members.first);
          
          final beneficiaryName = isCompany ? _settings.companyBankHolder : member.name;
          final iban = isCompany ? _settings.companyBankIban : (member.iban ?? 'AE070331234567890123456');
          final aani = isCompany ? _settings.companyBankAani : (member.aaniMobile ?? '+971 50 123 4567');
          final qrPayload = 'AANI:MOBILE=$aani;IBAN=$iban;NAME=$beneficiaryName;PAYEE=MAXWIN 104';

          return SafeArea(
            top: false,
            child: Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 24,
                bottom: MediaQuery.of(context).viewInsets.bottom + MediaQuery.of(context).padding.bottom + 20,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Row(
                          children: [
                            Icon(Icons.qr_code_2_rounded, color: AppTheme.brightRed, size: 24),
                            SizedBox(width: 8),
                            Text(
                              'AANI & UAE Bank QR Repay',
                              style: TextStyle(fontFamily: 'Poppins', fontSize: 16, fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                        IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(bCtx)),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Segmented Toggle between Company Card & Flatmates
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
                              onTap: () => setModalState(() => selectedTab = 'company'),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: isCompany ? AppTheme.brightRed : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Center(
                                  child: Text(
                                    '🏢 Company Account (${_settings.companyBankHolder})',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: isCompany ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Expanded(
                            child: InkWell(
                              onTap: () => setModalState(() => selectedTab = 'member'),
                              borderRadius: BorderRadius.circular(10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(vertical: 8),
                                decoration: BoxDecoration(
                                  color: !isCompany ? AppTheme.brightRed : Colors.transparent,
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Center(
                                  child: Text(
                                    '👤 Flatmate Personal QR',
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.bold,
                                      color: !isCompany ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),

                    // If Flatmates Tab: Member Chip Selector (Clean pills without tiny avatar)
                    if (!isCompany) ...[
                      SizedBox(
                        height: 44,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: _members.map((m) {
                            final sel = m.id == selectedMemberId;
                            return Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                selected: sel,
                                showCheckmark: false,
                                label: Text(m.name),
                                selectedColor: AppTheme.brightRed,
                                backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                labelStyle: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: sel ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                  side: BorderSide(
                                    color: sel ? AppTheme.brightRed : (isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                                  ),
                                ),
                                onSelected: (val) {
                                  if (val) setModalState(() => selectedMemberId = m.id);
                                },
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                      const SizedBox(height: 12),

                      // Prominent Large Flatmate Profile Card
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: AppTheme.brightRed.withOpacity(0.35)),
                        ),
                        child: Row(
                          children: [
                            Container(
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                border: Border.all(color: AppTheme.brightRed, width: 2.5),
                                boxShadow: [
                                  BoxShadow(color: AppTheme.brightRed.withOpacity(0.4), blurRadius: 12, spreadRadius: 2),
                                ],
                              ),
                              child: MemberAvatar(member: member, size: 72),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        member.name,
                                        style: TextStyle(
                                          fontFamily: 'Poppins',
                                          fontSize: 16,
                                          fontWeight: FontWeight.bold,
                                          color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                        ),
                                      ),
                                      if (member.isAdmin) ...[
                                        const SizedBox(width: 6),
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                          decoration: BoxDecoration(
                                            color: AppTheme.emeraldGreen.withOpacity(0.15),
                                            borderRadius: BorderRadius.circular(6),
                                            border: Border.all(color: AppTheme.emeraldGreen.withOpacity(0.35)),
                                          ),
                                          child: const Text('ADMIN', style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: AppTheme.emeraldGreen)),
                                        ),
                                      ],
                                    ],
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Bathroom ${member.bathroomGroup}',
                                    style: const TextStyle(fontSize: 11.5, color: AppTheme.mutedSlate, fontWeight: FontWeight.w500),
                                  ),
                                  Text(
                                    'Off-Day: ${member.offDay.toUpperCase()}',
                                    style: const TextStyle(fontSize: 11, color: AppTheme.brightOrange, fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    // QR Code Image (via qr_flutter)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(color: AppTheme.brightRed.withOpacity(0.25), blurRadius: 18, spreadRadius: 2),
                        ],
                      ),
                      child: QrImageView(
                        data: qrPayload,
                        version: QrVersions.auto,
                        size: 165,
                      ),
                    ),
                    const SizedBox(height: 12),

                    Text(
                      isCompany
                          ? 'Scan to transfer overspend repayment to ${_settings.companyBankHolder} (MAXWIN 104)'
                          : 'Scan with UAE Banking App / AANI Pay for 1-click personal repayment to ${member.name}',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 11.5, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark, fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 12),

                    // IBAN & AANI Copy Badges
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Column(
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isCompany ? 'Company IBAN (${_settings.companyBankHolder}):' : 'IBAN (${member.name}):',
                                    style: const TextStyle(fontSize: 10, color: AppTheme.mutedSlate),
                                  ),
                                  Text(iban, style: const TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.bold)),
                                ],
                              ),
                              IconButton(
                                icon: const Icon(Icons.copy_rounded, size: 18, color: AppTheme.brightGreen),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: iban));
                                  HapticFeedback.lightImpact();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('IBAN copied to clipboard!'), duration: Duration(seconds: 1), backgroundColor: AppTheme.brightGreen),
                                  );
                                },
                              ),
                            ],
                          ),
                          const Divider(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    isCompany ? 'AANI Registered Mobile (${_settings.companyBankHolder}):' : 'AANI Registered Mobile (${member.name}):',
                                    style: const TextStyle(fontSize: 10, color: AppTheme.mutedSlate),
                                  ),
                                  Text(aani, style: const TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.bold)),
                                ],
                              ),
                              IconButton(
                                icon: const Icon(Icons.copy_rounded, size: 18, color: AppTheme.brightGreen),
                                onPressed: () {
                                  Clipboard.setData(ClipboardData(text: aani));
                                  HapticFeedback.lightImpact();
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(content: Text('AANI Mobile copied to clipboard!'), duration: Duration(seconds: 1), backgroundColor: AppTheme.brightGreen),
                                  );
                                },
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Requirement: Bank details only managed through "Manage Accommodation Members"
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.brightOrange.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        children: [
                          Icon(Icons.info_outline_rounded, size: 15, color: AppTheme.brightOrange),
                          SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Bank and AANI details can only be managed in Settings > Manage Accommodation Members.',
                              style: TextStyle(fontFamily: 'Inter', fontSize: 10.5, color: AppTheme.brightOrange, fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // --- Requirement 3 & 4: Automated WhatsApp Debt Reminder ---
  Future<void> _sendWhatsAppDebtReminder() async {
    final overspends = _getOverspendStatuses();
    final unsettled = overspends.where((s) => s.netAmountToPay > 0.01 && !s.isPaid).toList();

    if (unsettled.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🎉 All flatmates are fully settled! No pending debts.'),
          backgroundColor: AppTheme.brightGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final selectedDate = DateTime.tryParse('$_selectedMonthKey-01') ?? DateTime.now();
    final monthName = DateFormat('MMMM yyyy').format(selectedDate);
    final buffer = StringBuffer();
    buffer.writeln('📋 *MAXWIN 104 - Monthly Expense Settlement Reminder*');
    buffer.writeln('📅 Month: $monthName');
    buffer.writeln('💰 Total Flat Spend: ${_settings.currency} ${_totalSpentMonth.toStringAsFixed(2)}');
    buffer.writeln('⚠️ Total Overspend: ${_settings.currency} ${_totalOverspend.toStringAsFixed(2)}');
    buffer.writeln('👥 Equal Share Per Member: ${_settings.currency} ${_overspendPerMember.toStringAsFixed(2)}');
    buffer.writeln('');
    buffer.writeln('*Member Settlement Breakdown:*');
    for (final u in overspends) {
      if (u.isPaid) {
        buffer.writeln('• ${u.member.name}: PAID (Settled) ✅');
      } else {
        final paidForPurchases = u.outOfPocketPaid;
        buffer.writeln('• ${u.member.name}: Paid for Purchases: ${_settings.currency} ${paidForPurchases.toStringAsFixed(2)} | Balance to Pay: *${_settings.currency} ${u.netAmountToPay.toStringAsFixed(2)}*');
      }
    }
    buffer.writeln('');
    buffer.writeln('Please settle your balance via AANI (${_settings.companyBankAani}) or Bank Transfer (IBAN: ${_settings.companyBankIban}) to ${_settings.companyBankHolder}.');
    buffer.writeln('Thanks in Advance! 🙏');

    await WhatsAppHelper.openChat(message: buffer.toString(), context: context);
  }

  void _openIndividualPaymentReminderCard(MemberOverspendStatus status) {
    final isDark = AppTheme.isDark(context);
    final selectedDate = DateTime.tryParse('$_selectedMonthKey-01') ?? DateTime.now();
    final monthName = DateFormat('MMMM yyyy').format(selectedDate);
    final owes = status.netAmountToPay > 0.01;
    final isOwedBack = status.netAmountToPay < -0.01;

    final buffer = StringBuffer();
    buffer.writeln('Hi ${status.member.name} 👋,');
    buffer.writeln('');
    buffer.writeln('💳 *MAXWIN 104 - Payment Statement ($monthName)*');
    final dayNote = (status.totalDaysInMonth > 0 && status.activeDays < status.totalDaysInMonth)
        ? ' (${status.activeDays}/${status.totalDaysInMonth} days)'
        : '';
    buffer.writeln('• Overspend Share$dayNote: ${_settings.currency} ${status.overspendShare.toStringAsFixed(2)}');
    if (status.outOfPocketPaid > 0) {
      buffer.writeln('• Out-of-Pocket Paid: ${_settings.currency} ${status.outOfPocketPaid.toStringAsFixed(2)}');
    }
    if (status.forwardedBalance.abs() > 0.01) {
      buffer.writeln('• Prev Month Forwarded: ${_settings.currency} ${status.forwardedBalance.toStringAsFixed(2)}');
    }
    if (status.member.outstandingBalance.abs() > 0.01 && !status.isPaid) {
      buffer.writeln('• Opening Balance: ${_settings.currency} ${status.member.outstandingBalance.toStringAsFixed(2)}');
    }
    if (status.receivedFromMemberTotal > 0) {
      buffer.writeln('• Payments Received: ${_settings.currency} ${status.receivedFromMemberTotal.toStringAsFixed(2)}');
    }
    if (status.paidToMemberTotal > 0) {
      buffer.writeln('• Company Reimbursed: ${_settings.currency} ${status.paidToMemberTotal.toStringAsFixed(2)}');
    }
    buffer.writeln('');
    if (status.isPaid) {
      buffer.writeln('✅ *Status: PAID / SETTLED*');
    } else if (owes) {
      buffer.writeln('⚠️ *Balance to Pay: ${_settings.currency} ${status.netAmountToPay.toStringAsFixed(2)}*');
      buffer.writeln('');
      buffer.writeln('Pay via AANI: *${_settings.companyBankAani}*');
      buffer.writeln('Bank IBAN: *${_settings.companyBankIban}* (${_settings.companyBankHolder})');
    } else if (isOwedBack) {
      buffer.writeln('💚 *Company Owes You: ${_settings.currency} ${(-status.netAmountToPay).toStringAsFixed(2)}*');
    }
    final reminderMsg = buffer.toString();

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: AppTheme.surfaceColor(context),
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      MemberAvatar(member: status.member, size: 34),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Reminder Card: ${status.member.name}',
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontFamily: 'Poppins', fontSize: 15, fontWeight: FontWeight.bold),
                            ),
                            Text(monthName, style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.borderColor(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          (status.totalDaysInMonth > 0 && status.activeDays < status.totalDaysInMonth)
                              ? 'Mess Share (${status.activeDays}/${status.totalDaysInMonth} days): ${_settings.currency} ${status.overspendShare.toStringAsFixed(2)}'
                              : 'Equal Share: ${_settings.currency} ${status.overspendShare.toStringAsFixed(2)}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        if (status.outOfPocketPaid > 0)
                          Text('Out-of-Pocket Paid: ${_settings.currency} ${status.outOfPocketPaid.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12, color: AppTheme.emeraldGreen)),
                        if (status.forwardedBalance.abs() > 0.01)
                          Text('Prev Forwarded: ${_settings.currency} ${status.forwardedBalance.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12, color: AppTheme.brightOrange)),
                        if (status.member.outstandingBalance.abs() > 0.01 && !status.isPaid)
                          Text('Opening Balance: ${_settings.currency} ${status.member.outstandingBalance.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12, color: AppTheme.brightOrange)),
                        if (status.receivedFromMemberTotal > 0)
                          Text('Received So Far: ${_settings.currency} ${status.receivedFromMemberTotal.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12, color: AppTheme.brightGreen)),
                        if (status.paidToMemberTotal > 0)
                          Text('Company Paid: ${_settings.currency} ${status.paidToMemberTotal.toStringAsFixed(2)}', style: const TextStyle(fontSize: 12, color: AppTheme.brightCyan)),
                        const Divider(height: 14),
                        Text(
                          status.isPaid
                              ? 'PAID / SETTLED ✨'
                              : isOwedBack
                                  ? 'Reimbursable: ${_settings.currency} ${(-status.netAmountToPay).toStringAsFixed(2)}'
                                  : 'Net Balance Owed: ${_settings.currency} ${status.netAmountToPay.toStringAsFixed(2)}',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontWeight: FontWeight.bold,
                            fontSize: 13.5,
                            color: status.isPaid
                                ? AppTheme.brightGreen
                                : isOwedBack
                                    ? AppTheme.emeraldGreen
                                    : AppTheme.brightRed,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (owes && !status.isPaid) ...[
                    const SizedBox(height: 12),
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                        child: SizedBox(
                          width: 118,
                          height: 118,
                          child: QrImageView(
                            data: 'AANI:${_settings.companyBankAani}|IBAN:${_settings.companyBankIban}|AMT:${status.netAmountToPay.toStringAsFixed(2)}',
                            version: QrVersions.auto,
                            size: 118,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Center(
                      child: Text(
                        'AANI: ${_settings.companyBankAani}\nIBAN: ${_settings.companyBankIban} (${_settings.companyBankHolder})',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 10.5, color: AppTheme.mutedSlate),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Wrap(
                    alignment: WrapAlignment.end,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF25D366), foregroundColor: Colors.white),
                        icon: const Icon(Icons.send_rounded, size: 16),
                        label: const Text('Send WhatsApp', style: TextStyle(fontWeight: FontWeight.bold)),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await WhatsAppHelper.openChat(
                            phone: status.member.phoneNumber,
                            message: reminderMsg,
                            context: context,
                          );
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _openReceiptFullViewDialog(String receiptPath, String title) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(10),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        child: SafeArea(
          child: Stack(
            children: [
              Positioned.fill(
                child: InteractiveViewer(
                  minScale: 0.8,
                  maxScale: 5.0,
                  child: Center(
                    child: UniversalImage(
                      imagePath: receiptPath,
                      fit: BoxFit.contain,
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 10,
                left: 14,
                right: 54,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(10)),
                  child: Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white, fontSize: 12.5, fontWeight: FontWeight.bold),
                  ),
                ),
              ),
              Positioned(
                top: 8,
                right: 8,
                child: IconButton(
                  style: IconButton.styleFrom(backgroundColor: Colors.black54),
                  icon: const Icon(Icons.close_rounded, color: Colors.white),
                  onPressed: () => Navigator.pop(ctx),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openTrashBinSheet() {
    if (_currentMember?.isAdmin != true) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can inspect or restore Trash items!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final trash = widget.storage.getTrashItems();
          final isDark = AppTheme.isDark(context);
          final bottomPad = MediaQuery.viewPaddingOf(ctx).bottom;

          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.82),
              child: Padding(
                padding: EdgeInsets.fromLTRB(18, 16, 18, bottomPad + 18),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppTheme.neonBadge(icon: Icons.delete_sweep_rounded, color: AppTheme.brightOrange, size: 38, iconSize: 20),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('7-Day Admin Trash Bin', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15)),
                              Text('${trash.length} recoverable item(s) • Auto-purged after 7 days', style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                            ],
                          ),
                        ),
                        IconButton(icon: const Icon(Icons.close_rounded, size: 20), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (trash.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text('Trash bin is empty.', style: TextStyle(color: AppTheme.mutedSlate)),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: trash.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final t = trash[idx];
                            final tid = t['trashId']?.toString() ?? '';
                            final title = t['title']?.toString() ?? 'Deleted Record';
                            final sub = t['subtitle']?.toString() ?? '';
                            final amt = (t['amount'] as num?)?.toDouble() ?? 0.0;
                            final delAt = DateTime.tryParse(t['deletedAt'] as String? ?? '');
                            final daysLeft = delAt != null ? (7 - DateTime.now().difference(delAt).inDays).clamp(0, 7) : 7;

                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppTheme.borderColor(context)),
                              ),
                              child: Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                        Text(
                                          '$sub • ${_settings.currency} ${amt.toStringAsFixed(2)} • ${daysLeft}d left',
                                          style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                        ),
                                      ],
                                    ),
                                  ),
                                  TextButton.icon(
                                    icon: const Icon(Icons.restore_from_trash_rounded, size: 17, color: AppTheme.brightGreen),
                                    label: const Text('Restore', style: TextStyle(color: AppTheme.brightGreen, fontWeight: FontWeight.bold, fontSize: 11.5)),
                                    onPressed: () async {
                                      await widget.storage.restoreTrashItem(tid);
                                      CloudSyncService().syncNow(widget.storage, pushFirst: true);
                                      _load();
                                      setSheetState(() {});
                                    },
                                  ),
                                  IconButton(
                                    tooltip: 'Delete Forever',
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                    icon: const Icon(Icons.delete_forever_rounded, size: 18, color: AppTheme.brightRed),
                                    onPressed: () async {
                                      await widget.storage.permanentlyDeleteTrashItem(tid);
                                      setSheetState(() {});
                                    },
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
      ),
    );
  }

  // --- Requirement 6: Monthly PDF & CSV Expense Statement Export ---
  Future<void> _exportPdfStatement() async {
    try {
      final pdf = pw.Document();
      final fontBold = pw.Font.helveticaBold();
      final fontNormal = pw.Font.helvetica();
      final overspends = _getOverspendStatuses();
      final categoryMap = _getCategoryBreakdown();

      pdf.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          margin: const pw.EdgeInsets.all(32),
          build: (pw.Context ctx) => [
            pw.Header(
              level: 0,
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
                children: [
                  pw.Column(
                    crossAxisAlignment: pw.CrossAxisAlignment.start,
                    children: [
                      pw.Text('MAXWIN 104 ACCOMMODATION', style: pw.TextStyle(font: fontBold, fontSize: 18, color: PdfColors.deepPurple900)),
                      pw.Text('Monthly Expense Statement • Month: $_selectedMonthKey', style: pw.TextStyle(font: fontNormal, fontSize: 11, color: PdfColors.grey700)),
                    ],
                  ),
                  pw.Text(DateFormat('dd MMM yyyy').format(DateTime.now()), style: pw.TextStyle(font: fontNormal, fontSize: 10, color: PdfColors.grey600)),
                ],
              ),
            ),
            pw.SizedBox(height: 12),
            pw.Container(
              padding: const pw.EdgeInsets.all(12),
              decoration: pw.BoxDecoration(
                color: PdfColors.grey100,
                borderRadius: pw.BorderRadius.circular(8),
                border: pw.Border.all(color: PdfColors.grey300),
              ),
              child: pw.Row(
                mainAxisAlignment: pw.MainAxisAlignment.spaceAround,
                children: [
                  pw.Column(children: [
                    pw.Text('Company Allowance', style: pw.TextStyle(font: fontNormal, fontSize: 9, color: PdfColors.grey700)),
                    pw.Text('${_settings.currency} ${_totalBudget.toStringAsFixed(0)}', style: pw.TextStyle(font: fontBold, fontSize: 12)),
                  ]),
                  pw.Column(children: [
                    pw.Text('Total Spent', style: pw.TextStyle(font: fontNormal, fontSize: 9, color: PdfColors.grey700)),
                    pw.Text('${_settings.currency} ${_totalSpentMonth.toStringAsFixed(2)}', style: pw.TextStyle(font: fontBold, fontSize: 12)),
                  ]),
                  pw.Column(children: [
                    pw.Text('Total Overspend', style: pw.TextStyle(font: fontNormal, fontSize: 9, color: PdfColors.grey700)),
                    pw.Text('${_settings.currency} ${_totalOverspend.toStringAsFixed(2)}', style: pw.TextStyle(font: fontBold, fontSize: 12, color: PdfColors.red700)),
                  ]),
                  pw.Column(children: [
                    pw.Text('Equal Share', style: pw.TextStyle(font: fontNormal, fontSize: 9, color: PdfColors.grey700)),
                    pw.Text('${_settings.currency} ${_overspendPerMember.toStringAsFixed(2)}', style: pw.TextStyle(font: fontBold, fontSize: 12)),
                  ]),
                ],
              ),
            ),
            pw.SizedBox(height: 16),
            pw.Text('Category Breakdown', style: pw.TextStyle(font: fontBold, fontSize: 13, color: PdfColors.deepPurple700)),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: ['Category', 'Amount (${_settings.currency})'],
              data: categoryMap.entries.where((e) => e.value > 0).map((e) => [e.key, e.value.toStringAsFixed(2)]).toList(),
              headerStyle: pw.TextStyle(font: fontBold, color: PdfColors.white, fontSize: 10),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.deepPurple700),
              cellStyle: pw.TextStyle(font: fontNormal, fontSize: 9),
            ),
            pw.SizedBox(height: 16),
            pw.Text('Recorded Transactions', style: pw.TextStyle(font: fontBold, fontSize: 13, color: PdfColors.deepPurple700)),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: ['Date', 'Title', 'Category', 'Payer', 'Amount (${_settings.currency})'],
              data: _monthExpenses.map((e) {
                final payer = e.isCompanyCard ? 'Company Card' : _members.firstWhere((m) => m.id == e.paidByMemberId, orElse: () => _members.first).name;
                return [DateFormat('dd MMM').format(e.date), e.title, e.category, payer, e.amount.toStringAsFixed(2)];
              }).toList(),
              headerStyle: pw.TextStyle(font: fontBold, color: PdfColors.white, fontSize: 10),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.deepPurple700),
              cellStyle: pw.TextStyle(font: fontNormal, fontSize: 9),
            ),
            pw.SizedBox(height: 16),
            pw.Text('Member Settlement Summary', style: pw.TextStyle(font: fontBold, fontSize: 13, color: PdfColors.deepPurple700)),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: ['Member', 'Out of Pocket', 'Previous Forward', 'Net Share', 'Status'],
              data: overspends.map((s) {
                final statusStr = s.isPaid ? 'PAID / SETTLED' : (s.netAmountToPay > 0.01 ? 'OWES ${_settings.currency} ${s.netAmountToPay.toStringAsFixed(2)}' : 'CREDIT ${_settings.currency} ${(-s.netAmountToPay).toStringAsFixed(2)}');
                return [s.member.name, s.outOfPocketPaid.toStringAsFixed(2), s.forwardedBalance.toStringAsFixed(2), s.netAmountToPay.toStringAsFixed(2), statusStr];
              }).toList(),
              headerStyle: pw.TextStyle(font: fontBold, color: PdfColors.white, fontSize: 10),
              headerDecoration: const pw.BoxDecoration(color: PdfColors.deepPurple700),
              cellStyle: pw.TextStyle(font: fontNormal, fontSize: 9),
            ),
          ],
        ),
      );

      Directory targetDir = Directory('/storage/emulated/0/Download');
      if (!await targetDir.exists()) {
        try {
          await targetDir.create(recursive: true);
        } catch (_) {
          targetDir = await getApplicationDocumentsDirectory();
        }
      }
      final file = File('${targetDir.path}/MAXWIN_104_Statement_$_selectedMonthKey.pdf');
      await file.writeAsBytes(await pdf.save());

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('📄 PDF statement saved: ${file.path}'),
            backgroundColor: AppTheme.brightGreen,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export PDF: $e'), backgroundColor: AppTheme.brightRed),
        );
      }
    }
  }

  Future<void> _exportCsvStatement() async {
    try {
      final buffer = StringBuffer();
      buffer.writeln('Date,Title,Category,Payment Method,Payer,Amount (${_settings.currency})');
      for (final e in _monthExpenses) {
        final payer = e.isCompanyCard ? 'Company Card' : _members.firstWhere((m) => m.id == e.paidByMemberId, orElse: () => _members.first).name;
        buffer.writeln('${DateFormat('yyyy-MM-dd').format(e.date)},"${e.title}","${e.category}","${e.paymentMethod}","$payer",${e.amount}');
      }

      Directory targetDir = Directory('/storage/emulated/0/Download');
      if (!await targetDir.exists()) {
        try {
          await targetDir.create(recursive: true);
        } catch (_) {
          targetDir = await getApplicationDocumentsDirectory();
        }
      }
      final file = File('${targetDir.path}/MAXWIN_104_Expenses_$_selectedMonthKey.csv');
      await file.writeAsString(buffer.toString());

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('📊 CSV statement saved: ${file.path}'),
            backgroundColor: AppTheme.brightGreen,
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to export CSV: $e'), backgroundColor: AppTheme.brightRed),
        );
      }
    }
  }

  // --- Requirement 5 & 31: 1-Tap Settle All & Cycle Reset (Admin Only) ---
  Future<void> _performMonthlySettlement() async {
    final isAdmin = _currentMember?.isAdmin ?? false;
    if (!isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can settle monthly expenses!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (_settings.privacyShieldEnabled) {
      final verified = await PrivacyShieldDialog.verify(
        context,
        expectedPin: _settings.privacyPin,
        reason: 'Biometric authorization to Settle All Flat 104 Debts',
      );
      if (!verified) return;
      if (!mounted) return;
    }

    final overspends = _getOverspendStatuses();
    final unpaid = overspends.where((o) => o.netAmountToPay > 0.01 && !o.isPaid).toList();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceColor(context),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Confirm Monthly Settlement', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Are you sure you want to finalize and archive the spending cycle for $_selectedMonthKey?',
              style: const TextStyle(fontSize: 13, height: 1.4),
            ),
            if (unpaid.isNotEmpty) ...[
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppTheme.brightOrange.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '⚠️ ${unpaid.length} member(s) have unpaid balances! Their remaining amounts will be automatically forwarded to next month\'s balance.',
                  style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.brightOrange),
                ),
              ),
            ],
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightRed),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('1-Tap Settle & Reset', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    // Forward closed-cycle (old + new) balances to the month following _selectedMonthKey
    final nextMonthKey = SettlementService.nextMonthKey(_selectedMonthKey);
    final closedSummary = _getCycleSummary(forceCloseTargetMonth: true);

    final Map<String, double> nextForwarded = {};
    final Map<String, double> openingSnapshot = {};
    for (final c in closedSummary.memberCalculations) {
      if (c.openingBalance.abs() > 0.01) {
        openingSnapshot[c.member.id] = c.openingBalance;
      }
      if (!c.isPaid && c.endOfCycleCarryOut.abs() > 0.01) {
        nextForwarded[c.member.id] = c.endOfCycleCarryOut;
      }
    }
    await widget.storage.saveForwardedBalances(nextMonthKey, nextForwarded);

    // Clear opening balances after settlement so next month is clean (preserved inside snapshot/history)
    if (openingSnapshot.isNotEmpty) {
      final clearedMembers = _members
          .map((m) => m.outstandingBalance.abs() > 0.01 ? m.copyWith(outstandingBalance: 0.0) : m)
          .toList();
      await widget.storage.saveMembers(clearedMembers);
      for (final id in openingSnapshot.keys) {
        await widget.storage.markOpeningBalanceCleared(id);
      }
    }

    // Archive current month settlement
    await widget.storage.archiveMonthSettlement({
      'monthKey': _selectedMonthKey,
      'date': DateTime.now().toIso8601String(),
      'totalBudget': _totalBudget,
      'totalSpent': _totalSpentMonth,
      'totalOverspend': _totalOverspend,
      'sharePerMember': closedSummary.overspendPerMember,
      'memberShares': {for (final c in closedSummary.memberCalculations) c.member.id: c.overspendShare},
      'forwardedToNext': nextForwarded,
      if (openingSnapshot.isNotEmpty) 'openingBalances': openingSnapshot,
      'archivedBy': _currentMember?.name ?? 'Admin',
    });

    // Mark all expenses for this month as settled -> dashboard live unsettled spend updates cleanly
    final updated = _expenses.map((e) {
      if (SettlementService.monthKeyForDate(e.date) == _selectedMonthKey) {
        return e.copyWith(isSettled: true);
      }
      return e;
    }).toList();
    await widget.storage.saveExpenses(updated);
    CloudSyncService().syncNow(widget.storage, pushFirst: true);

    _load();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('🎉 Cycle $_selectedMonthKey settled! Balances forwarded to $nextMonthKey.'),
          backgroundColor: AppTheme.brightGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  // --- Requirement 27: Only Admin Can Delete Transactions ---
  Future<void> _deleteExpense(ExpenseItem item) async {
    final isAdmin = _currentMember?.isAdmin ?? false;
    if (!isAdmin) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can delete transactions!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final confirmed = await AppTheme.confirmDelete(
      context,
      title: 'Delete Expense',
      message: 'Are you sure you want to delete "${item.title}" (AED ${item.amount.toStringAsFixed(2)})?',
    );
    if (!confirmed) return;

    await widget.storage.moveExpenseToTrash(item, deletedBy: _currentMember?.name ?? 'Admin');
    CloudSyncService().syncNow(widget.storage, pushFirst: true);
    _load();

    final isGas = item.category == 'Gas & Cooking Cylinder' ||
        item.title.toLowerCase().contains('gas') ||
        item.title.toLowerCase().contains('cylinder');
    final isInternet = item.category == 'Internet & WiFi' ||
        item.title.toLowerCase().contains('etisalat') ||
        item.title.toLowerCase().contains('internet') ||
        item.title.toLowerCase().contains('wifi');

    if (mounted) {
      String msg = 'Moved "${item.title}" to 7-day Trash Bin.';
      if (isGas) {
        msg = 'Moved gas expense to Trash: Gas tracker reset to previous refill date!';
      } else if (isInternet) {
        msg = 'Moved internet bill to Trash: Etisalat WiFi status reset!';
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: AppTheme.brightOrange,
          behavior: SnackBarBehavior.floating,
          action: SnackBarAction(
            label: 'UNDO',
            textColor: Colors.white,
            onPressed: () async {
              await widget.storage.restoreTrashItem('exp_${item.id}');
              CloudSyncService().syncNow(widget.storage, pushFirst: true);
              _load();
            },
          ),
        ),
      );
    }
  }

  // --- Settlement Management + Individual Payment History Modal ---
  void _openMemberSettlementOptionsDialog(MemberOverspendStatus status) {
    final isAdmin = _currentMember?.isAdmin == true;
    final isDark = AppTheme.isDark(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (bCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            final currentStatus = _getOverspendStatuses().firstWhere(
              (s) => s.member.id == status.member.id,
              orElse: () => status,
            );
            final history = currentStatus.paymentHistory;
            final owes = currentStatus.netAmountToPay > 0.01;
            final isOwedBack = currentStatus.netAmountToPay < -0.01;
            final hasSettledOrPaid =
                currentStatus.isPaid || history.isNotEmpty || (currentStatus.customPaidAmount != null && currentStatus.customPaidAmount! > 0);
            final bottomInset = MediaQuery.viewPaddingOf(ctx).bottom;

            return SafeArea(
              top: false,
              bottom: false,
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.88),
                child: Padding(
                  padding: EdgeInsets.fromLTRB(20, 14, 20, bottomInset + 20),
                  child: SingleChildScrollView(
                    physics: const ClampingScrollPhysics(),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              color: AppTheme.mutedSlate.withOpacity(0.35),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        Row(
                          children: [
                            MemberAvatar(member: currentStatus.member, size: 36),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'Settlement: ${currentStatus.member.name}',
                                    style: const TextStyle(fontFamily: 'Poppins', fontSize: 16, fontWeight: FontWeight.bold),
                                  ),
                                  Text(
                                    'Cycle $_selectedMonthKey • Payment Ledger & History',
                                    style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              icon: const Icon(Icons.close_rounded, size: 20),
                              onPressed: () => Navigator.pop(bCtx),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppTheme.borderColor(context)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (currentStatus.totalDaysInMonth > 0 &&
                                        currentStatus.activeDays < currentStatus.totalDaysInMonth)
                                    ? 'Mess Share (${currentStatus.activeDays}/${currentStatus.totalDaysInMonth} days): ${_settings.currency} ${currentStatus.overspendShare.toStringAsFixed(2)}'
                                    : 'Equal Share: ${_settings.currency} ${currentStatus.overspendShare.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
                              ),
                              if (currentStatus.outOfPocketPaid > 0)
                                Text(
                                  currentStatus.isOngoingCycle
                                      ? '$_selectedMonthKey Out-of-Pocket: ${_settings.currency} ${currentStatus.outOfPocketPaid.toStringAsFixed(2)} (Applies after month end)'
                                      : 'Paid Out-of-Pocket: ${_settings.currency} ${currentStatus.outOfPocketPaid.toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: currentStatus.isOngoingCycle ? AppTheme.brightCyan : AppTheme.emeraldGreen,
                                  ),
                                ),
                              if (currentStatus.forwardedBalance.abs() > 0.01)
                                Text(
                                  'Previous Month Forwarded: ${_settings.currency} ${currentStatus.forwardedBalance.toStringAsFixed(2)}',
                                  style: const TextStyle(fontSize: 12, color: AppTheme.brightOrange),
                                ),
                              if (currentStatus.openingBalance.abs() > 0.01)
                                Text(
                                  'Opening Balance: ${_settings.currency} ${currentStatus.openingBalance > 0 ? "+" : ""}${currentStatus.openingBalance.toStringAsFixed(2)}',
                                  style: TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: currentStatus.openingBalance > 0 ? AppTheme.brightOrange : AppTheme.emeraldGreen,
                                  ),
                                ),
                              if (currentStatus.receivedFromMemberTotal > 0)
                                Text(
                                  'Received from ${currentStatus.member.name}: ${_settings.currency} ${currentStatus.receivedFromMemberTotal.toStringAsFixed(2)}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.brightGreen),
                                ),
                              if (currentStatus.paidToMemberTotal > 0)
                                Text(
                                  'Paid to ${currentStatus.member.name}: ${_settings.currency} ${currentStatus.paidToMemberTotal.toStringAsFixed(2)}',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.brightCyan),
                                ),
                              const Divider(height: 16),
                              Text(
                                currentStatus.isPaid
                                    ? 'Status: Fully Paid / Settled ✨'
                                    : isOwedBack
                                        ? 'Company Owes ${currentStatus.member.name}: ${_settings.currency} ${(-currentStatus.netAmountToPay).toStringAsFixed(2)}'
                                        : owes
                                            ? 'Member Owes Company: ${_settings.currency} ${currentStatus.netAmountToPay.toStringAsFixed(2)}'
                                            : 'Balanced / Zero Pending ✨',
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                  color: currentStatus.isPaid
                                      ? AppTheme.brightGreen
                                      : isOwedBack
                                          ? AppTheme.emeraldGreen
                                          : owes
                                              ? AppTheme.brightRed
                                              : AppTheme.brightGreen,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (isAdmin) ...[
                          const SizedBox(height: 12),
                          Row(
                            children: [
                              Expanded(
                                child: ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AppTheme.brightCyan,
                                    foregroundColor: Colors.black,
                                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                    padding: const EdgeInsets.symmetric(vertical: 11),
                                  ),
                                  icon: const Icon(Icons.add_card_rounded, size: 17),
                                  label: const Text('Add Paid / Received', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                  onPressed: () {
                                    Navigator.pop(bCtx);
                                    _openCustomPaymentDialog(currentStatus);
                                  },
                                ),
                              ),
                              if (!currentStatus.isPaid && (owes || isOwedBack)) ...[
                                const SizedBox(width: 8),
                                Expanded(
                                  child: ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppTheme.brightGreen,
                                      foregroundColor: Colors.white,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                      padding: const EdgeInsets.symmetric(vertical: 11),
                                    ),
                                    icon: const Icon(Icons.check_circle_rounded, size: 17),
                                    label: const Text('Settle in Full', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                    onPressed: () async {
                                      final remaining = currentStatus.netAmountToPay;
                                      if (remaining.abs() > 0.01) {
                                        await widget.storage.addMemberPaymentEntry(
                                          monthKey: _selectedMonthKey,
                                          memberId: currentStatus.member.id,
                                          memberName: currentStatus.member.name,
                                          type: remaining < 0 ? 'paid_to_member' : 'received_from_member',
                                          amount: remaining.abs(),
                                          date: DateTime.now(),
                                          note: 'Full settlement',
                                          recordedBy: _currentMember?.name ?? 'Admin',
                                        );
                                      }
                                      await widget.storage.saveOverspendPayment(_selectedMonthKey, currentStatus.member.id, true);
                                      CloudSyncService().syncNow(widget.storage, pushFirst: true);
                                      if (mounted) {
                                        setState(() => _rubberBandStampedMembers.add(currentStatus.member.id));
                                        _load();
                                      }
                                      if (bCtx.mounted) Navigator.pop(bCtx);
                                    },
                                  ),
                                ),
                              ],
                            ],
                          ),
                          const SizedBox(height: 8),
                          SizedBox(
                            width: double.infinity,
                            child: OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: const Color(0xFF25D366),
                                side: const BorderSide(color: Color(0xFF25D366)),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                              ),
                              icon: const Icon(Icons.notifications_active_rounded, size: 17),
                              label: const Text('Ping Payment Reminder (WhatsApp + QR)', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                              onPressed: () {
                                Navigator.pop(bCtx);
                                _openIndividualPaymentReminderCard(currentStatus);
                              },
                            ),
                          ),
                          if (hasSettledOrPaid) ...[
                            const SizedBox(height: 8),
                            SizedBox(
                              width: double.infinity,
                              child: OutlinedButton.icon(
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: AppTheme.brightRed,
                                  side: const BorderSide(color: AppTheme.brightRed),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                                ),
                                icon: const Icon(Icons.undo_rounded, size: 17),
                                label: const Text('Revoke / Reset All Cycle Payments', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                                onPressed: () async {
                                  final confirmed = await AppTheme.confirmDelete(
                                    context,
                                    title: 'Reset Payments?',
                                    message: 'Remove all recorded payments for ${currentStatus.member.name} in $_selectedMonthKey?',
                                  );
                                  if (!confirmed) return;
                                  await widget.storage.revokeMemberPayment(_selectedMonthKey, currentStatus.member.id);
                                  CloudSyncService().syncNow(widget.storage, pushFirst: true);
                                  _load();
                                  if (bCtx.mounted) Navigator.pop(bCtx);
                                },
                              ),
                            ),
                          ],
                        ],
                        const SizedBox(height: 16),
                        Text(
                          'Payment History (${history.length})',
                          style: const TextStyle(fontFamily: 'Poppins', fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 8),
                        if (history.isEmpty && currentStatus.member.outstandingBalance.abs() <= 0.01)
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Text(
                              'No partial or full payment records logged yet.',
                              style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
                            ),
                          )
                        else ...[
                          ...history.map((entry) => _buildPaymentHistoryEntryRow(
                                entry,
                                isDark: isDark,
                                onChanged: () {
                                  _load();
                                  if (ctx.mounted) setSheetState(() {});
                                },
                              )),
                          if (currentStatus.openingBalance.abs() > 0.01)
                            Container(
                              margin: const EdgeInsets.only(top: 4),
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: AppTheme.brightOrange.withOpacity(0.08),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppTheme.brightOrange.withOpacity(0.25)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.account_balance_rounded, size: 16, color: AppTheme.brightOrange),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: Text(
                                      'Opening Balance Recorded: ${_settings.currency} ${currentStatus.openingBalance > 0 ? "+" : ""}${currentStatus.openingBalance.toStringAsFixed(2)}${currentStatus.isPaid ? " (Settled)" : ""}',
                                      style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.brightOrange),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildPaymentHistoryEntryRow(
    Map<String, dynamic> entry, {
    required bool isDark,
    required VoidCallback onChanged,
  }) {
    final isAdmin = _currentMember?.isAdmin == true;
    final type = entry['type'] as String? ?? 'received_from_member';
    final isPaidToMember = type == 'paid_to_member';
    final amount = (entry['amount'] as num?)?.toDouble() ?? 0.0;
    final date = DateTime.tryParse(entry['date'] as String? ?? '') ?? DateTime.now();
    final note = (entry['note'] as String? ?? '').trim();
    final memberName = entry['memberName'] as String? ?? '';
    final color = isPaidToMember ? AppTheme.brightCyan : AppTheme.brightGreen;

    final isCrossMonth = entry['isCrossMonthClearing'] == true;
    final sourceMonth = entry['sourceMonthKey']?.toString() ?? '';
    final appliedAmount = (entry['appliedAmount'] as num?)?.toDouble();
    final displayAmount = (isCrossMonth && appliedAmount != null) ? appliedAmount : amount;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(7),
            decoration: BoxDecoration(
              color: color.withOpacity(0.14),
              borderRadius: BorderRadius.circular(9),
            ),
            child: Icon(
              isPaidToMember ? Icons.call_made_rounded : Icons.call_received_rounded,
              size: 16,
              color: color,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isPaidToMember
                      ? 'Company Paid${memberName.isNotEmpty ? " $memberName" : ""}'
                      : 'Received${memberName.isNotEmpty ? " from $memberName" : ""}',
                  style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                ),
                Text(
                  '${DateFormat('dd MMM yyyy').format(date)}${note.isNotEmpty ? " • $note" : ""}${isCrossMonth && sourceMonth.isNotEmpty ? " • Cleared via $sourceMonth" : ""}',
                  style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                ),
              ],
            ),
          ),
          Text(
            '${_settings.currency} ${displayAmount.toStringAsFixed(2)}',
            style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 13, color: color),
          ),
          if (isAdmin) ...[
            IconButton(
              tooltip: 'Edit Payment',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              icon: const Icon(Icons.edit_outlined, size: 17, color: AppTheme.brightCyan),
              onPressed: () {
                final memberId = entry['memberId'] as String? ?? '';
                final matchedStatus = _getOverspendStatuses().firstWhere(
                  (s) => s.member.id == memberId,
                  orElse: () => MemberOverspendStatus(
                    member: Member(
                      id: memberId,
                      name: memberName,
                      role: 'Member',
                      colorValue: 0xFF6B7280,
                      phoneNumber: '',
                      pin: '',
                      offDay: 'Friday',
                      bathroomGroup: 1,
                    ),
                    outOfPocketPaid: 0,
                    overspendShare: 0,
                    forwardedBalance: 0,
                    netAmountToPay: 0,
                    isPaid: false,
                  ),
                );
                _openCustomPaymentDialog(
                  matchedStatus,
                  existingEntry: entry,
                  onDone: onChanged,
                );
              },
            ),
            IconButton(
              tooltip: 'Delete Payment',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              icon: const Icon(Icons.delete_outline_rounded, size: 17, color: AppTheme.brightRed),
              onPressed: () async {
                final id = entry['id'] as String? ?? '';
                if (id.isEmpty) return;
                final confirmed = await AppTheme.confirmDelete(
                  context,
                  title: 'Delete Payment Entry?',
                  message: 'Delete ${_settings.currency} ${amount.toStringAsFixed(2)} payment record?',
                );
                if (!confirmed) return;
                await widget.storage.movePaymentEntryToTrash(entry, deletedBy: _currentMember?.name ?? 'Admin');
                CloudSyncService().syncNow(widget.storage, pushFirst: true);
                onChanged();
              },
            ),
          ],
        ],
      ),
    );
  }

  // --- Add or Edit Dated Member Paid/Received Entry Dialog (Admin Only) ---
  void _openCustomPaymentDialog(
    MemberOverspendStatus status, {
    Map<String, dynamic>? existingEntry,
    VoidCallback? onDone,
  }) {
    final bool isEditing = existingEntry != null;
    String paymentType = existingEntry != null
        ? (existingEntry['type'] as String? ?? 'received_from_member')
        : (status.netAmountToPay < -0.01 ? 'paid_to_member' : 'received_from_member');
    final defaultAmt = existingEntry != null
        ? ((existingEntry['amount'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2)
        : status.netAmountToPay.abs().toStringAsFixed(2);
    final controller = TextEditingController(text: defaultAmt);
    final noteController = TextEditingController(text: existingEntry?['note'] as String? ?? '');
    DateTime selectedDate = existingEntry != null
        ? (DateTime.tryParse(existingEntry['date'] as String? ?? '') ?? DateTime.now())
        : DateTime.now();
    final isDark = AppTheme.isDark(context);

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) {
          return AlertDialog(
            backgroundColor: AppTheme.surfaceColor(context),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            title: Text(
              isEditing ? 'Edit Payment (${status.member.name})' : 'Record Payment (${status.member.name})',
              style: const TextStyle(fontFamily: 'Poppins', fontSize: 16, fontWeight: FontWeight.bold),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    status.netAmountToPay < -0.01
                        ? 'Company owes member: ${_settings.currency} ${(-status.netAmountToPay).toStringAsFixed(2)}'
                        : 'Current Net Balance: ${_settings.currency} ${status.netAmountToPay.toStringAsFixed(2)}',
                    style: const TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
                  ),
                  if (status.member.outstandingBalance.abs() > 0.01)
                    Text(
                      '(Includes opening balance ${_settings.currency} ${status.member.outstandingBalance > 0 ? "+" : ""}${status.member.outstandingBalance.toStringAsFixed(2)})',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: status.member.outstandingBalance > 0 ? AppTheme.brightOrange : AppTheme.emeraldGreen,
                      ),
                    ),
                  const SizedBox(height: 10),
                  const Text('Payment Direction', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 6),
                  Row(
                    children: [
                      Expanded(
                        child: ChoiceChip(
                          selected: paymentType == 'received_from_member',
                          label: const Text('Member Paid', style: TextStyle(fontSize: 11)),
                          selectedColor: AppTheme.brightGreen,
                          labelStyle: TextStyle(
                            color: paymentType == 'received_from_member' ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (v) {
                            if (v) setDlgState(() => paymentType = 'received_from_member');
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: ChoiceChip(
                          selected: paymentType == 'paid_to_member',
                          label: const Text('Company Paid', style: TextStyle(fontSize: 11)),
                          selectedColor: AppTheme.brightCyan,
                          labelStyle: TextStyle(
                            color: paymentType == 'paid_to_member' ? Colors.black : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                            fontWeight: FontWeight.bold,
                          ),
                          onSelected: (v) {
                            if (v) setDlgState(() => paymentType = 'paid_to_member');
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: controller,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                    decoration: InputDecoration(
                      labelText: 'Amount (${_settings.currency})',
                      filled: true,
                      fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                  const SizedBox(height: 10),
                  InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: ctx,
                        initialDate: selectedDate,
                        firstDate: DateTime(2024),
                        lastDate: DateTime(2030),
                      );
                      if (picked != null) setDlgState(() => selectedDate = picked);
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_today_rounded, size: 16, color: AppTheme.brightCyan),
                          const SizedBox(width: 8),
                          Text('Date: ${DateFormat('dd MMM yyyy').format(selectedDate)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: noteController,
                    decoration: InputDecoration(
                      labelText: 'Note / Reference (optional)',
                      hintText: 'e.g. Cash, Bank Transfer, Salary Advance',
                      filled: true,
                      fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
              ElevatedButton(
                style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightGreen),
                onPressed: () async {
                  final amt = double.tryParse(controller.text.trim());
                  if (amt == null || amt <= 0) return;
                  if (isEditing) {
                    await widget.storage.updateMemberPaymentEntry({
                      ...existingEntry,
                      'type': paymentType,
                      'amount': amt,
                      'date': selectedDate.toIso8601String(),
                      'note': noteController.text.trim(),
                    });
                  } else {
                    await widget.storage.addMemberPaymentEntry(
                      monthKey: _selectedMonthKey,
                      memberId: status.member.id,
                      memberName: status.member.name,
                      type: paymentType,
                      amount: amt,
                      date: selectedDate,
                      note: noteController.text.trim(),
                      recordedBy: _currentMember?.name ?? 'Admin',
                    );
                  }
                  CloudSyncService().syncNow(widget.storage, pushFirst: true);
                  if (mounted) {
                    setState(() => _rubberBandStampedMembers.add(status.member.id));
                    _load();
                  }
                  onDone?.call();
                  if (ctx.mounted) Navigator.pop(ctx);
                },
                child: Text(isEditing ? 'Save Changes' : 'Save Payment', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ],
          );
        },
      ),
    );
  }

  void _openEditArchivedSettlementDialog(Map<String, dynamic> record) {
    final monthKey = record['monthKey'] as String? ?? '';
    final isDark = AppTheme.isDark(context);
    final totalSpentCtrl = TextEditingController(
      text: ((record['totalSpent'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2),
    );
    final overspendCtrl = TextEditingController(
      text: ((record['totalOverspend'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2),
    );
    final shareCtrl = TextEditingController(
      text: ((record['sharePerMember'] as num?)?.toDouble() ?? 0.0).toStringAsFixed(2),
    );
    DateTime settledDate = DateTime.tryParse(record['date'] as String? ?? '') ?? DateTime.now();

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDlgState) => AlertDialog(
          backgroundColor: AppTheme.surfaceColor(context),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text('Edit Settlement ($monthKey)', style: const TextStyle(fontFamily: 'Poppins', fontSize: 16, fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: settledDate,
                      firstDate: DateTime(2024),
                      lastDate: DateTime(2030),
                    );
                    if (picked != null) setDlgState(() => settledDate = picked);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.calendar_today_rounded, size: 16, color: AppTheme.brightCyan),
                        const SizedBox(width: 8),
                        Text('Settled Date: ${DateFormat('dd MMM yyyy').format(settledDate)}', style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: totalSpentCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Total Spent (${_settings.currency})',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: overspendCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Total Overspend (${_settings.currency})',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: shareCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: InputDecoration(
                    labelText: 'Share / Member (${_settings.currency})',
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppTheme.brightCyan, foregroundColor: Colors.black),
              onPressed: () async {
                final spent = double.tryParse(totalSpentCtrl.text.trim()) ?? (record['totalSpent'] as num?)?.toDouble() ?? 0.0;
                final over = double.tryParse(overspendCtrl.text.trim()) ?? (record['totalOverspend'] as num?)?.toDouble() ?? 0.0;
                final share = double.tryParse(shareCtrl.text.trim()) ?? (record['sharePerMember'] as num?)?.toDouble() ?? 0.0;
                await widget.storage.updateArchivedSettlement({
                  ...record,
                  'date': settledDate.toIso8601String(),
                  'totalSpent': spent,
                  'totalOverspend': over,
                  'sharePerMember': share,
                });
                CloudSyncService().syncNow(widget.storage, pushFirst: true);
                _load();
                if (ctx.mounted) Navigator.pop(ctx);
              },
              child: const Text('Save Settlement', style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSettlementAndPaymentHistorySection(bool isDark) {
    final isAdmin = _currentMember?.isAdmin == true;
    final cyclePayments = _getCycleSummary().cyclePaymentHistory;
    final archivedCycles = widget.storage.getArchivedSettlements().reversed.toList();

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
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Row(
                  children: [
                    Icon(Icons.history_rounded, size: 18, color: AppTheme.brightCyan),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Settlement & Payment History',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'Poppins', fontSize: 14.5, fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${cyclePayments.length + archivedCycles.length} records',
                style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 1. Individual Member Paid/Received Entries for selected cycle
          Text(
            'Member Payments ($_selectedMonthKey)',
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.mutedSlate),
          ),
          const SizedBox(height: 8),
          if (cyclePayments.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Text(
                'Tap any member card above to log a Paid / Received payment with date.',
                style: TextStyle(fontSize: 11.5, color: AppTheme.mutedSlate),
              ),
            )
          else
            ...cyclePayments.map((entry) => _buildPaymentHistoryEntryRow(
                  entry,
                  isDark: isDark,
                  onChanged: _load,
                )),

          // 2. Archived Monthly Cycle Settlements
          if (archivedCycles.isNotEmpty) ...[
            const SizedBox(height: 14),
            const Text(
              'Archived Cycle Settlements',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppTheme.mutedSlate),
            ),
            const SizedBox(height: 8),
            ...archivedCycles.map((rec) {
              final mKey = rec['monthKey'] as String? ?? '';
              final settledAt = DateTime.tryParse(rec['date'] as String? ?? '');
              final dateText = settledAt != null ? DateFormat('dd MMM yyyy').format(settledAt) : mKey;
              final totalSpent = (rec['totalSpent'] as num?)?.toDouble() ?? 0.0;
              final overspend = (rec['totalOverspend'] as num?)?.toDouble() ?? 0.0;
              final archivedBy = rec['archivedBy'] as String? ?? 'Admin';

              return Container(
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.brightPurple.withOpacity(0.35)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: AppTheme.brightPurple.withOpacity(0.14),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(Icons.event_available_rounded, size: 16, color: AppTheme.brightPurple),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Cycle $mKey • Settled $dateText',
                            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                          ),
                          Text(
                            'Spent: ${_settings.currency} ${totalSpent.toStringAsFixed(2)} • Over: ${_settings.currency} ${overspend.toStringAsFixed(2)} • By $archivedBy',
                            style: const TextStyle(fontSize: 10.5, color: AppTheme.mutedSlate),
                          ),
                        ],
                      ),
                    ),
                    if (isAdmin) ...[
                      IconButton(
                        tooltip: 'Edit Cycle Settlement',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                        icon: const Icon(Icons.edit_outlined, size: 17, color: AppTheme.brightCyan),
                        onPressed: () => _openEditArchivedSettlementDialog(rec),
                      ),
                      IconButton(
                        tooltip: 'Delete Cycle Settlement',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                        icon: const Icon(Icons.delete_outline_rounded, size: 17, color: AppTheme.brightRed),
                        onPressed: () async {
                          final confirmed = await AppTheme.confirmDelete(
                            context,
                            title: 'Delete Archived Settlement?',
                            message: 'Remove settlement archive for cycle $mKey?',
                          );
                          if (!confirmed) return;
                          await widget.storage.moveArchivedSettlementToTrash(rec, deletedBy: _currentMember?.name ?? 'Admin');
                          CloudSyncService().syncNow(widget.storage, pushFirst: true);
                          _load();
                        },
                      ),
                    ],
                  ],
                ),
              );
            }),
          ],
        ],
      ),
    );
  }

  // --- Requirement 16: Transaction Detail Bottom Sheet ---
  void _showTransactionDetails(ExpenseItem exp) {
    final isDark = AppTheme.isDark(context);
    final payer = exp.isCompanyCard ? 'Company Card' : _members.firstWhere((m) => m.id == exp.paidByMemberId, orElse: () => _members.first).name;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (bCtx) => SafeArea(
        top: false,
        bottom: true,
        minimum: const EdgeInsets.only(bottom: 40),
        child: Padding(
          padding: EdgeInsets.only(
            left: 20,
            right: 20,
            top: 20,
            bottom: MediaQuery.of(bCtx).padding.bottom + 24,
          ),
          child: SingleChildScrollView(
            physics: const ClampingScrollPhysics(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        AppTheme.neonBadge(
                          icon: ExpenseCategories.iconFor(exp.category),
                          color: ExpenseCategories.colorFor(exp.category),
                          size: 38,
                          iconSize: 20,
                        ),
                        const SizedBox(width: 12),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(exp.title, style: const TextStyle(fontFamily: 'Poppins', fontSize: 16, fontWeight: FontWeight.bold)),
                            Text('${_settings.currency} ${exp.amount.toStringAsFixed(2)} • ${DateFormat("dd MMMM yyyy").format(exp.date)}', style: const TextStyle(fontSize: 12, color: AppTheme.mutedSlate)),
                          ],
                        ),
                      ],
                    ),
                    IconButton(icon: const Icon(Icons.close_rounded), onPressed: () => Navigator.pop(bCtx)),
                  ],
                ),
                const SizedBox(height: 16),
                const Divider(height: 1),
                const SizedBox(height: 12),

                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: exp.isCompanyCard ? AppTheme.brightRed.withOpacity(0.15) : AppTheme.emeraldGreen.withOpacity(0.15),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        exp.isCompanyCard ? 'Company Credit Card' : 'Personal Out-of-Pocket',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: exp.isCompanyCard ? AppTheme.brightRed : AppTheme.emeraldGreen),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text('Payer: $payer', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                  ],
                ),
                if (exp.notes != null && exp.notes!.trim().isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.borderColor(context)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Description',
                          style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.brightCyan),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          exp.notes!.trim(),
                          style: TextStyle(
                            fontSize: 12.5,
                            height: 1.35,
                            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 14),

                // Requirement 13: Glassmorphic Receipt Attachment Card (Tap for Full Interactive Zoom)
                if (exp.receiptPath != null && exp.receiptPath!.isNotEmpty) ...[
                  const Text('Receipt Attachment (Digital Vault):', style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate, fontWeight: FontWeight.w600)),
                  const SizedBox(height: 8),
                  InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: () => _openReceiptFullViewDialog(exp.receiptPath!, exp.title),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Stack(
                        alignment: Alignment.bottomRight,
                        children: [
                          UniversalImage(imagePath: exp.receiptPath!, width: double.infinity, height: 180, fit: BoxFit.cover),
                          Container(
                            margin: const EdgeInsets.all(8),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.75),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.zoom_in_rounded, color: Colors.white, size: 16),
                                SizedBox(width: 4),
                                Text('Full View', style: TextStyle(color: Colors.white, fontSize: 11, fontWeight: FontWeight.bold)),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                if (exp.ocrText != null && exp.ocrText!.isNotEmpty) ...[
                  const Text('OCR Keyword Extract:', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      exp.ocrText!,
                      maxLines: 4,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontFamily: 'Courier', fontSize: 10, color: AppTheme.mutedSlate),
                    ),
                  ),
                  const SizedBox(height: 14),
                ],

                // Admin Edit & Delete Buttons
                if (_currentMember?.isAdmin == true) ...[
                  Row(
                    children: [
                      Expanded(
                        child: ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.brightCyan,
                            foregroundColor: Colors.black,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          icon: const Icon(Icons.edit_rounded, size: 18),
                          label: const Text('Edit Expense', style: TextStyle(fontWeight: FontWeight.bold)),
                          onPressed: () {
                            Navigator.pop(bCtx);
                            _openAddExpenseModal(existingExpense: exp);
                          },
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: AppTheme.brightRed,
                            side: const BorderSide(color: AppTheme.brightRed),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          label: const Text('Delete', style: TextStyle(fontWeight: FontWeight.bold)),
                          onPressed: () {
                            Navigator.pop(bCtx);
                            _deleteExpense(exp);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                ],
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --- Global Expense Modal (Add & Admin Edit) ---
  void _openAddExpenseModal({ExpenseItem? existingExpense}) {
    showGlobalExpenseDialog(
      context: context,
      storage: widget.storage,
      existingExpense: existingExpense,
      defaultMonthKey: _selectedMonthKey,
      onSaved: _load,
    );
  }

  // --- Requirement 9: Pitch-Black OLED Glow Donut Painter ---
  Widget _buildOledDonutChart() {
    final isDark = AppTheme.isDark(context);
    final categoryMap = _getCategoryBreakdown();
    final totalSpent = _totalSpentMonth;
    final ratio = _totalBudget > 0 ? (totalSpent / _totalBudget).clamp(0.0, 1.0) : 0.0;
    final percent = (ratio * 100).toInt();

    return AnimatedBuilder(
      animation: Listenable.merge([_donutSweepAnimation, _countUpAnimation]),
      builder: (context, _) {
        return Column(
          children: [
            SizedBox(
              width: 190,
              height: 190,
              child: CustomPaint(
                painter: _PitchBlackOledDonutPainter(
                  categoryMap: categoryMap,
                  categoryColors: ExpenseCategories.colors,
                  totalSpent: totalSpent,
                  sweepProgress: _donutSweepAnimation.value,
                  isDark: isDark,
                  selectedCategory: _selectedCategoryFilter,
                ),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        '${(percent * _countUpAnimation.value).toInt()}%',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontSize: 32,
                          fontWeight: FontWeight.bold,
                          color: _totalOverspend > 0 ? AppTheme.neonRose : AppTheme.emeraldGreen,
                        ),
                      ),
                      Text(
                        _selectedCategoryFilter ?? 'Budget Used',
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 11,
                          color: isDark ? AppTheme.mutedSlate : const Color(0xFF526D5E),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Requirement 10: Dual-Gauge "Budget vs. Overspend" Segmented Bar
            _buildDualGaugeBar(),
          ],
        );
      },
    );
  }

  // --- Requirement 10: Dual-Gauge "Budget vs. Overspend" Bar ---
  Widget _buildDualGaugeBar() {
    final isDark = AppTheme.isDark(context);
    final budgetPortion = _totalBudget > 0 ? (_usedCompanyCard / _totalBudget).clamp(0.0, 1.0) : 0.0;
    final overspendRatio = _totalBudget > 0 ? (_totalOverspend / _totalBudget).clamp(0.0, 1.0) : 0.0;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0F0E14) : const Color(0xFFF1F5F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderColor(context)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Dual Gauge: Allowance vs. Overspend',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.mutedSlate),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                _totalOverspend > 0 ? 'OVER BUDGET' : 'WITHIN ALLOWANCE',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w900,
                  color: _totalOverspend > 0 ? AppTheme.neonRose : AppTheme.brightGreen,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              height: 10,
              child: Row(
                children: [
                  // Green Allowance Port
                  Expanded(
                    flex: (budgetPortion * 100).toInt().clamp(1, 100),
                    child: Container(color: AppTheme.emeraldGreen),
                  ),
                  if (overspendRatio > 0.01)
                    Expanded(
                      flex: (overspendRatio * 100).toInt().clamp(1, 100),
                      child: Container(color: AppTheme.neonRose),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text('Green: Card Spend (${_settings.currency} ${_usedCompanyCard.toStringAsFixed(0)})', style: const TextStyle(fontSize: 10, color: AppTheme.emeraldGreen)),
              if (_totalOverspend > 0)
                Text('Red: Flat Overspend (${_settings.currency} ${_totalOverspend.toStringAsFixed(0)})', style: const TextStyle(fontSize: 10, color: AppTheme.neonRose, fontWeight: FontWeight.bold)),
            ],
          ),
        ],
      ),
    );
  }

  // --- Monthly Budget vs Actual Trend Chart & Per-Category Variance Alerts (75% / 90%) ---
  Widget _buildHistoricalComparisonSparklines() {
    final now = DateTime.now();
    final months = [
      DateTime(now.year, now.month - 3, 1),
      DateTime(now.year, now.month - 2, 1),
      DateTime(now.year, now.month - 1, 1),
      DateTime(now.year, now.month, 1),
    ];

    final spendData = months.map((m) {
      final key = '${m.year}-${m.month.toString().padLeft(2, '0')}';
      final spent = _expenses
          .where((e) => SettlementService.monthKeyForDate(e.date) == key)
          .fold(0.0, (sum, e) => sum + e.amount);
      final monthBudgetCount = SettlementService.budgetMemberCountForMonth(_members, key);
      final budgetForMonth = (_settings.allowancePerMember * monthBudgetCount) + widget.storage.getTotalExtraBudget(key);
      return {
        'key': key,
        'month': DateFormat('MMM').format(m),
        'spent': spent,
        'budget': budgetForMonth,
      };
    }).toList();

    final maxVal = spendData.fold(1.0, (m, item) {
      final s = item['spent'] as double;
      final b = item['budget'] as double;
      final hi = s > b ? s : b;
      return hi > m ? hi : m;
    });
    final isDark = AppTheme.isDark(context);

    final totalRatioPct = _totalBudget > 0 ? (_totalSpentMonth / _totalBudget) * 100.0 : 0.0;
    final bool is90Alert = totalRatioPct >= 90.0;
    final bool is75Alert = totalRatioPct >= 75.0 && !is90Alert;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfaceColor(context),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: is90Alert
              ? AppTheme.brightRed.withOpacity(0.55)
              : is75Alert
                  ? AppTheme.warmAmber.withOpacity(0.55)
                  : AppTheme.borderColor(context),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Expanded(
                child: Text(
                  'Budget vs Actual Trend',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 13.5),
                ),
              ),
              const SizedBox(width: 6),
              if (is90Alert || is75Alert)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                  decoration: BoxDecoration(
                    color: (is90Alert ? AppTheme.brightRed : AppTheme.warmAmber).withOpacity(0.16),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: is90Alert ? AppTheme.brightRed : AppTheme.warmAmber),
                  ),
                  child: Text(
                    is90Alert
                        ? '🚨 ${totalRatioPct.toStringAsFixed(0)}% Critical'
                        : '⚠️ ${totalRatioPct.toStringAsFixed(0)}% Alert',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      color: is90Alert ? AppTheme.brightRed : AppTheme.warmAmber,
                    ),
                  ),
                )
              else
                const Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text('Budget (Gray) vs Actual (Red)', maxLines: 1, style: TextStyle(fontSize: 10, color: AppTheme.mutedSlate)),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: spendData.map((data) {
              final spent = data['spent'] as double;
              final budget = data['budget'] as double;
              final isCurrent = data['key'] == _selectedMonthKey;
              final spentH = ((spent / maxVal) * 68).clamp(8.0, 68.0);
              final budgetH = ((budget / maxVal) * 68).clamp(8.0, 68.0);
              final overBudget = budget > 0 && spent > budget;

              return Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  child: Column(
                    children: [
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          '${_settings.currency} ${spent.toStringAsFixed(0)}',
                          maxLines: 1,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: FontWeight.bold,
                            color: overBudget ? AppTheme.neonRose : (isCurrent ? AppTheme.brightCyan : AppTheme.mutedSlate),
                          ),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Container(
                            width: 12,
                            height: budgetH,
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF282638) : const Color(0xFFCBD5E1),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          const SizedBox(width: 2),
                          Container(
                            width: 12,
                            height: spentH,
                            decoration: BoxDecoration(
                              color: overBudget
                                  ? AppTheme.brightRed
                                  : (isCurrent ? AppTheme.brightGreen : AppTheme.brightCyan.withOpacity(0.8)),
                              borderRadius: BorderRadius.circular(4),
                              boxShadow: isCurrent
                                  ? [BoxShadow(color: (overBudget ? AppTheme.brightRed : AppTheme.brightGreen).withOpacity(0.35), blurRadius: 5)]
                                  : null,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        data['month'] as String,
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: isCurrent ? FontWeight.bold : FontWeight.normal,
                          color: isCurrent ? AppTheme.brightCyan : AppTheme.mutedSlate,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final categoryMap = _getCategoryBreakdown();
    final overspends = _getOverspendStatuses();
    final isDark = AppTheme.isDark(context);
    final now = DateTime.now();

    // Requirement 2: Threshold Overspend Early Warning (80% before 20th of the month)
    final bool isEarlyWarning = now.day < 20 && _totalBudget > 0 && (_usedCompanyCard >= 0.80 * _totalBudget);
    final int daysUntilPayday = _getDaysUntilPayday();

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        titleSpacing: 8,
        backgroundColor: AppTheme.bg(context),
        title: Row(
          children: [
            Expanded(
              flex: 3,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'MAXWIN 104',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w700,
                      fontSize: 13.5,
                      letterSpacing: 0.2,
                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const Text(
                    'Finances & Vault',
                    style: TextStyle(fontFamily: 'Inter', fontSize: 9.5, color: AppTheme.mutedSlate),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 4),
            // Requirement 3: Month selector button with calendar icon & month name
            Flexible(
              flex: 2,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: InkWell(
                  onTap: _showMonthSelectorDialog,
                  borderRadius: BorderRadius.circular(10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppTheme.brightRed.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: AppTheme.brightRed.withOpacity(0.4)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.calendar_month_rounded, size: 12, color: AppTheme.brightRed),
                        const SizedBox(width: 2),
                        Text(
                          _shortSelectedMonth,
                          style: const TextStyle(
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.bold,
                            fontSize: 10,
                            color: AppTheme.brightRed,
                          ),
                        ),
                        const Icon(Icons.arrow_drop_down_rounded, size: 14, color: AppTheme.brightRed),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Live Cloud Sync Button
                ListenableBuilder(
                  listenable: CloudSyncService(),
                  builder: (context, _) {
                    final isSyncing = CloudSyncService().state == CloudSyncState.syncing;
                    return SizedBox(
                      width: 28,
                      height: 34,
                      child: IconButton(
                        tooltip: 'Live Cloud Sync',
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                        splashRadius: 16,
                        icon: isSyncing
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(strokeWidth: 2.0, color: AppTheme.brightCyan),
                              )
                            : const Icon(Icons.sync_rounded, color: AppTheme.brightCyan, size: 18),
                        onPressed: () async {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('🔄 Syncing live with Firebase...'), duration: Duration(milliseconds: 900)),
                          );
                          final ok = await CloudSyncService().syncNow(widget.storage);
                          _load();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(ok ? '✅ Live Cloud Sync complete!' : '⚠️ Sync error. Check internet connection.'),
                                backgroundColor: ok ? AppTheme.brightGreen : AppTheme.brightRed,
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                      ),
                    );
                  },
                ),
                // Add Expense Button (Includes Manual & OCR Scanner)
                SizedBox(
                  width: 28,
                  height: 34,
                  child: IconButton(
                    tooltip: 'Add Expense & Scan Receipt',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    splashRadius: 16,
                    icon: const Icon(Icons.add_circle_outline_rounded, color: AppTheme.brightGreen, size: 18),
                    onPressed: () => _openAddExpenseModal(),
                  ),
                ),
                // AANI & UAE Bank QR Button
                SizedBox(
                  width: 28,
                  height: 34,
                  child: IconButton(
                    tooltip: 'AANI & Bank QR Repay',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    splashRadius: 16,
                    icon: const Icon(Icons.qr_code_2_rounded, color: AppTheme.brightRed, size: 18),
                    onPressed: _openAaniQrModal,
                  ),
                ),
                // Export Statement (PDF & CSV)
                SizedBox(
                  width: 28,
                  height: 34,
                  child: PopupMenuButton<String>(
                    tooltip: 'Export Statement',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    splashRadius: 16,
                    icon: const Icon(Icons.file_download_outlined, color: AppTheme.brightGreen, size: 18),
                    onSelected: (val) {
                      if (val == 'pdf') _exportPdfStatement();
                      if (val == 'csv') _exportCsvStatement();
                    },
                    itemBuilder: (ctx) => [
                      const PopupMenuItem(value: 'pdf', child: Row(children: [Icon(Icons.picture_as_pdf_rounded, color: AppTheme.neonRose, size: 16), SizedBox(width: 8), Text('Export PDF Statement')])),
                      const PopupMenuItem(value: 'csv', child: Row(children: [Icon(Icons.table_chart_rounded, color: AppTheme.brightGreen, size: 16), SizedBox(width: 8), Text('Export CSV Spreadsheet')])),
                    ],
                  ),
                ),
                if (_currentMember?.isAdmin == true) ...[
                  SizedBox(
                    width: 28,
                    height: 34,
                    child: IconButton(
                      tooltip: '7-Day Trash Bin (${widget.storage.getTrashItems().length})',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      splashRadius: 16,
                      icon: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          const Icon(Icons.delete_sweep_outlined, color: AppTheme.brightOrange, size: 18),
                          if (widget.storage.getTrashItems().isNotEmpty)
                            Positioned(
                              right: -4,
                              top: -4,
                              child: Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(color: AppTheme.brightOrange, shape: BoxShape.circle),
                              ),
                            ),
                        ],
                      ),
                      onPressed: _openTrashBinSheet,
                    ),
                  ),
                  SizedBox(
                    width: 28,
                    height: 34,
                    child: IconButton(
                      tooltip: 'Edit Allowance (Admin Only)',
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                      splashRadius: 16,
                      icon: Icon(Icons.tune_rounded, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark, size: 18),
                      onPressed: _openChangeAllowanceDialog,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        // Requirement 25: Tab Switch Parallax
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppTheme.brightRed,
          unselectedLabelColor: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
          indicatorColor: AppTheme.brightRed,
          indicatorWeight: 3,
          labelPadding: const EdgeInsets.symmetric(horizontal: 4),
          labelStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 13),
          tabs: const [
            Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text('Budget & Graphs', maxLines: 1))),
            Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text('Transactions', maxLines: 1))),
            Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text('Settlement', maxLines: 1))),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          // ================= TAB 1: BUDGET & GRAPHS =================
          RefreshIndicator(
            onRefresh: () async {
              await CloudSyncService().syncNow(widget.storage);
              _load();
            },
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Requirement 8: Live Cloud Sync Badge
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: ListenableBuilder(
                          listenable: CloudSyncService(),
                          builder: (context, _) {
                            final isSyncing = CloudSyncService().state == CloudSyncState.syncing;
                            final isOffline = CloudSyncService().state == CloudSyncState.offline;
                            final badgeColor = isSyncing ? AppTheme.brightCyan : (isOffline ? AppTheme.brightOrange : AppTheme.brightGreen);
                            final badgeText = isSyncing ? 'Syncing with Cloud...' : (isOffline ? 'Offline Staged' : 'Live Cloud Synced');
                            final badgeIcon = isSyncing ? Icons.sync_rounded : (isOffline ? Icons.cloud_off_rounded : Icons.cloud_done_rounded);

                            return InkWell(
                              onTap: () async {
                                await CloudSyncService().syncNow(widget.storage);
                                _load();
                              },
                              borderRadius: BorderRadius.circular(8),
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: badgeColor.withOpacity(0.12),
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(color: badgeColor.withOpacity(0.3)),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(badgeIcon, size: 13, color: badgeColor),
                                    const SizedBox(width: 4),
                                    Flexible(
                                      child: Text(
                                        badgeText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.bold, color: badgeColor),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                      const SizedBox(width: 6),
                      InkWell(
                        onTap: _showMonthSelectorDialog,
                        borderRadius: BorderRadius.circular(8),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppTheme.brightRed.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppTheme.brightRed.withOpacity(0.35)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.calendar_month_rounded, size: 12, color: AppTheme.brightRed),
                            const SizedBox(width: 4),
                            Text(
                              _displaySelectedMonth,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.brightRed),
                            ),
                            const SizedBox(width: 2),
                            const Icon(Icons.arrow_drop_down_rounded, size: 14, color: AppTheme.brightRed),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Requirement 2: Threshold Overspend Early Warning Banner (80% before 20th)
                if (isEarlyWarning) ...[
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.brightOrange.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: AppTheme.brightOrange.withOpacity(0.5)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded, color: AppTheme.brightOrange, size: 22),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '⚠️ Early Warning: Spent over 80% of company allowance on Day ${now.day} (before 20th)! Flat burn rate is high.',
                            style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Requirement 14: Payday Countdown Clock Widget
                Container(
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppTheme.vividPurple.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.vividPurple.withOpacity(0.35)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const Icon(Icons.timer_outlined, color: AppTheme.vividPurple, size: 20),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                daysUntilPayday == 0 ? '🎉 Today is Settlement Payday!' : '$daysUntilPayday Days Until 5th Settlement',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 13, color: AppTheme.vividPurple),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Monthly Payday',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                      ),
                    ],
                  ),
                ),

                // Top Budget Card with Pitch-Black OLED Donut & Overspend Alarm
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceColor(context),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AppTheme.borderColor(context)),
                  ),
                  child: Column(
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Accommodation Budget',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                  ),
                                ),
                                Text(
                                  () {
                                    final vacCount = _financeMembers.length - _budgetMemberCount;
                                    final vacNote = vacCount > 0 ? ' ($vacCount on vacation)' : '';
                                    return _extraBudget > 0
                                        ? '${_settings.currency} ${_settings.allowancePerMember.toStringAsFixed(0)} × $_budgetMemberCount members$vacNote + ${_settings.currency} ${_extraBudget.toStringAsFixed(0)} extra'
                                        : '${_settings.currency} ${_settings.allowancePerMember.toStringAsFixed(0)} × $_budgetMemberCount members$vacNote';
                                  }(),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          // Count-up total
                          AnimatedBuilder(
                            animation: _countUpAnimation,
                            builder: (context, _) => Text(
                              '${_settings.currency} ${(_totalBudget * _countUpAnimation.value).toStringAsFixed(0)}',
                              style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15, color: AppTheme.brightRed),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),

                      // Requirement 9 & 20: OLED Donut Chart with Clockwise Sweep
                      _buildOledDonutChart(),

                      // Requirement 22: Pulsing Overspend Alarm Glow
                      if (_totalOverspend > 0) ...[
                        const SizedBox(height: 16),
                        AnimatedBuilder(
                          animation: _alarmPulseAnimation,
                          builder: (context, child) {
                            return Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: AppTheme.neonRose.withOpacity(0.12),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: AppTheme.neonRose.withOpacity(0.4)),
                                boxShadow: [
                                  BoxShadow(
                                    color: AppTheme.neonRose.withOpacity(0.25 * _alarmPulseAnimation.value),
                                    blurRadius: 10 * _alarmPulseAnimation.value,
                                    spreadRadius: 1,
                                  ),
                                ],
                              ),
                              child: child,
                            );
                          },
                          child: Row(
                            children: [
                              const Icon(Icons.warning_amber_rounded, color: AppTheme.neonRose, size: 22),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'Budget exceeded by ${_settings.currency} ${_totalOverspend.toStringAsFixed(2)}! '
                                  'Each member equal share is ${_settings.currency} ${_overspendPerMember.toStringAsFixed(2)}.',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontFamily: 'Inter',
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.neonRose,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],

                      // Extra Top-Up Breakdown & Admin Actions
                      Builder(
                        builder: (context) {
                          final extraList = widget.storage.getExtraBudgets(_selectedMonthKey);
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              if (extraList.isNotEmpty) ...[
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.all(12),
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          const Icon(Icons.stars_rounded, size: 16, color: AppTheme.brightGreen),
                                          const SizedBox(width: 6),
                                          Expanded(
                                            child: Text(
                                              'Extra Budget Top-Ups (+${_settings.currency} ${_extraBudget.toStringAsFixed(2)})',
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 12, color: AppTheme.brightGreen),
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      ...extraList.map((item) {
                                        final amt = (item['amount'] as num?)?.toDouble() ?? 0.0;
                                        final desc = item['description']?.toString() ?? 'Extra top-up';
                                        final by = item['createdBy']?.toString() ?? 'Admin';
                                        return Padding(
                                          padding: const EdgeInsets.only(bottom: 6),
                                          child: Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  children: [
                                                    Text(desc, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w600)),
                                                    Text('Added by $by', maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10, color: AppTheme.mutedSlate)),
                                                  ],
                                                ),
                                              ),
                                              const SizedBox(width: 4),
                                              Flexible(
                                                flex: 0,
                                                child: FittedBox(
                                                  fit: BoxFit.scaleDown,
                                                  child: Text(
                                                    '+${_settings.currency} ${amt.toStringAsFixed(2)}',
                                                    style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 12.5, color: AppTheme.brightGreen),
                                                  ),
                                                ),
                                              ),
                                              if (_currentMember?.isAdmin == true)
                                                IconButton(
                                                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: AppTheme.brightRed),
                                                  padding: EdgeInsets.zero,
                                                  constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
                                                  visualDensity: VisualDensity.compact,
                                                  style: IconButton.styleFrom(tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                                                  onPressed: () async {
                                                    await widget.storage.deleteExtraBudget(item['id'].toString());
                                                    CloudSyncService().syncNow(widget.storage, pushFirst: true);
                                                    _load();
                                                  },
                                                ),
                                            ],
                                          ),
                                        );
                                      }),
                                    ],
                                  ),
                                ),
                              ],
                              const SizedBox(height: 14),
                              Wrap(
                                alignment: WrapAlignment.end,
                                spacing: 8,
                                runSpacing: 8,
                                children: [
                                  if (_currentMember?.isAdmin == true) ...[
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppTheme.brightGreen,
                                        side: const BorderSide(color: AppTheme.brightGreen),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        minimumSize: Size.zero,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      icon: const Icon(Icons.add_rounded, size: 16),
                                      label: const Text('+ Extra Top-Up', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                                      onPressed: _openAddExtraBudgetDialog,
                                    ),
                                    OutlinedButton.icon(
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: AppTheme.brightOrange,
                                        side: const BorderSide(color: AppTheme.brightOrange),
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        minimumSize: Size.zero,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      icon: const Icon(Icons.tune_rounded, size: 16),
                                      label: const Text('Change Allowance', style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                                      onPressed: _openChangeAllowanceDialog,
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          );
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Requirement 12: Interactive Horizontal Category Carousel
                const Text('Category Expense Carousel', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 14)),
                const SizedBox(height: 8),
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    children: ExpenseCategories.all.map((cat) {
                      final spent = categoryMap[cat] ?? 0.0;
                      final isSelected = _selectedCategoryFilter == cat;
                      final color = ExpenseCategories.colorFor(cat);

                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: HapticScaleTap(
                          onTap: () {
                            setState(() {
                              _selectedCategoryFilter = isSelected ? null : cat;
                            });
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                            decoration: BoxDecoration(
                              color: isSelected ? color.withOpacity(0.2) : (isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2)),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: isSelected ? color : AppTheme.borderColor(context), width: isSelected ? 1.5 : 1),
                            ),
                            child: Row(
                              children: [
                                Icon(ExpenseCategories.iconFor(cat), size: 16, color: color),
                                const SizedBox(width: 6),
                                Text(
                                  cat,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: isSelected ? color : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: color.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text('${_settings.currency} ${spent.toStringAsFixed(0)}', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: color)),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    }).toList(),
                  ),
                ),

                const SizedBox(height: 16),

                // Requirement 18: Historical Month Comparison Sparklines
                _buildHistoricalComparisonSparklines(),
                const SizedBox(height: 16),

                // Category Spending Breakdown Bars
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceColor(context),
                    borderRadius: BorderRadius.circular(22),
                    border: Border.all(color: AppTheme.borderColor(context)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Category Spending Breakdown',
                        style: TextStyle(fontFamily: 'Poppins', fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 14),
                      ...ExpenseCategories.all.map((cat) {
                        final amt = categoryMap[cat] ?? 0.0;
                        final ratio = _totalBudget > 0 ? (amt / _totalBudget).clamp(0.0, 1.0) : 0.0;
                        // Variance thresholds vs category share benchmark (equal share of total budget across active categories or 75%/90% budget pressure)
                        final catCap = _totalBudget > 0 ? (_totalBudget * 0.35) : 0.0;
                        final catPct = catCap > 0 ? (amt / catCap) * 100.0 : 0.0;
                        final isCat90 = catPct >= 90.0 && amt > 0;
                        final isCat75 = catPct >= 75.0 && !isCat90 && amt > 0;
                        final catColor = ExpenseCategories.colorFor(cat);

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  AppTheme.neonBadge(
                                    icon: ExpenseCategories.iconFor(cat),
                                    color: catColor,
                                    size: 24,
                                    iconSize: 13,
                                    borderRadius: 7,
                                  ),
                                  const SizedBox(width: 6),
                                  Expanded(
                                    child: Wrap(
                                      spacing: 5,
                                      runSpacing: 2,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          cat,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 12.5,
                                            fontWeight: FontWeight.w600,
                                            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                          ),
                                        ),
                                        if (isCat90 || isCat75)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                                            decoration: BoxDecoration(
                                              color: (isCat90 ? AppTheme.brightRed : AppTheme.warmAmber).withOpacity(0.16),
                                              borderRadius: BorderRadius.circular(5),
                                              border: Border.all(color: isCat90 ? AppTheme.brightRed : AppTheme.warmAmber),
                                            ),
                                            child: Text(
                                              isCat90 ? '90%+' : '75%+',
                                              style: TextStyle(
                                                fontSize: 8.5,
                                                fontWeight: FontWeight.bold,
                                                color: isCat90 ? AppTheme.brightRed : AppTheme.warmAmber,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    '${_settings.currency} ${amt.toStringAsFixed(2)}',
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              // Requirement 12 & 24: Smooth Animated Category Progress Fill
                              ClipRRect(
                                borderRadius: BorderRadius.circular(6),
                                child: TweenAnimationBuilder<double>(
                                  tween: Tween<double>(begin: 0.0, end: ratio),
                                  duration: const Duration(milliseconds: 900),
                                  curve: Curves.easeOutCubic,
                                  builder: (context, animatedRatio, child) {
                                    return LinearProgressIndicator(
                                      value: animatedRatio,
                                      minHeight: 6,
                                      backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                      valueColor: AlwaysStoppedAnimation<Color>(catColor),
                                    );
                                  },
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // ================= TAB 2: TRANSACTIONS & DIGITAL RECEIPT VAULT =================
          Column(
            children: [
              // Requirement 4: Digital Receipt Vault with OCR Search Bar
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                color: AppTheme.surfaceColor(context),
                child: TextField(
                  controller: _searchController,
                  onChanged: (val) => setState(() => _searchQuery = val.trim().toLowerCase()),
                  decoration: InputDecoration(
                    hintText: 'Search receipts & OCR text (e.g. Harpic, Nesto)...',
                    hintStyle: const TextStyle(fontSize: 12.5),
                    prefixIcon: const Icon(Icons.search_rounded, size: 20),
                    suffixIcon: _searchQuery.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded, size: 18),
                            onPressed: () {
                              _searchController.clear();
                              setState(() => _searchQuery = '');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                  ),
                ),
              ),

              // Filter Category Chip (if active)
              if (_selectedCategoryFilter != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  color: AppTheme.surfaceColor(context),
                  child: Row(
                    children: [
                      Text('Filtered by: ${_selectedCategoryFilter!}', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppTheme.brightRed)),
                      const SizedBox(width: 8),
                      InkWell(
                        onTap: () => setState(() => _selectedCategoryFilter = null),
                        child: const Icon(Icons.close_rounded, size: 16, color: AppTheme.mutedSlate),
                      ),
                    ],
                  ),
                ),

              Expanded(
                child: Builder(builder: (context) {
                  final filtered = _monthExpenses.where((exp) {
                    final matchesCat = _selectedCategoryFilter == null || exp.category == _selectedCategoryFilter;
                    final matchesQuery = _searchQuery.isEmpty ||
                        exp.title.toLowerCase().contains(_searchQuery) ||
                        exp.category.toLowerCase().contains(_searchQuery) ||
                        (exp.notes?.toLowerCase().contains(_searchQuery) == true) ||
                        (exp.ocrText?.toLowerCase().contains(_searchQuery) == true);
                    return matchesCat && matchesQuery;
                  }).toList();

                  return RefreshIndicator(
                    onRefresh: () async {
                      await CloudSyncService().syncNow(widget.storage);
                      _load();
                    },
                    child: ListView(
                      padding: const EdgeInsets.all(16),
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                'Transactions (${filtered.length})',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            ElevatedButton.icon(
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppTheme.brightRed,
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              ),
                              icon: const Icon(Icons.add, size: 16, color: Colors.white),
                              label: const Text('Add Expense', style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: Colors.white, fontWeight: FontWeight.bold)),
                              onPressed: () => _openAddExpenseModal(),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),

                        if (filtered.isEmpty)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.all(40),
                              child: Text(
                                _searchQuery.isNotEmpty ? 'No receipts or expenses match "$_searchQuery".' : 'No expenses recorded for $_selectedMonthKey.',
                                style: const TextStyle(color: AppTheme.mutedSlate),
                              ),
                            ),
                          )
                        else
                          ...filtered.map((exp) {
                            final isCompany = exp.isCompanyCard;
                            final catColor = ExpenseCategories.colorFor(exp.category);
                            final payerMember = _members.firstWhere((m) => m.id == exp.paidByMemberId, orElse: () => _members.first);
                            final bool hasOcrMatch = _searchQuery.isNotEmpty && (exp.ocrText?.toLowerCase().contains(_searchQuery) == true);

                            return HapticScaleTap(
                              onTap: () => _showTransactionDetails(exp),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppTheme.surfaceColor(context),
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(
                                    color: hasOcrMatch ? AppTheme.brightGreen : AppTheme.borderColor(context),
                                    width: hasOcrMatch ? 1.5 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    AppTheme.neonBadge(
                                      icon: ExpenseCategories.iconFor(exp.category),
                                      color: catColor,
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            exp.title,
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            isCompany
                                                ? 'Company Card • ${DateFormat("MMM dd").format(exp.date)}'
                                                : 'Paid by: ${payerMember.name} • ${DateFormat("MMM dd").format(exp.date)}',
                                            style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.mutedSlate),
                                          ),
                                          if (exp.notes != null && exp.notes!.trim().isNotEmpty) ...[
                                            const SizedBox(height: 3),
                                            Text(
                                              exp.notes!.trim(),
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 11,
                                                color: isDark ? const Color(0xFFB8B8C8) : const Color(0xFF475569),
                                              ),
                                            ),
                                          ],
                                          if (hasOcrMatch) ...[
                                            const SizedBox(height: 4),
                                            Container(
                                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                              decoration: BoxDecoration(
                                                color: AppTheme.brightGreen.withOpacity(0.15),
                                                borderRadius: BorderRadius.circular(6),
                                              ),
                                              child: const Text('Matched OCR Text', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightGreen)),
                                            ),
                                          ],
                                          if (exp.receiptPath != null && exp.receiptPath!.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            const Row(
                                              children: [
                                                Icon(Icons.attachment_rounded, size: 12, color: AppTheme.brightRed),
                                                SizedBox(width: 4),
                                                Text('Receipt in Vault', style: TextStyle(fontSize: 10, fontWeight: FontWeight.bold, color: AppTheme.brightRed)),
                                              ],
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    Column(
                                      crossAxisAlignment: CrossAxisAlignment.end,
                                      children: [
                                        Text(
                                          '${_settings.currency} ${exp.amount.toStringAsFixed(2)}',
                                          style: TextStyle(
                                            fontFamily: 'Poppins',
                                            fontSize: 14,
                                            fontWeight: FontWeight.bold,
                                            color: isCompany ? AppTheme.emeraldGreen : AppTheme.warmAmber,
                                          ),
                                        ),
                                        // Requirement 27 & Edit Transaction: Only Admin can edit or delete transactions
                                        if (_currentMember?.isAdmin == true)
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              IconButton(
                                                tooltip: 'Edit Expense',
                                                padding: EdgeInsets.zero,
                                                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                                icon: const Icon(Icons.edit_outlined, size: 18, color: AppTheme.brightCyan),
                                                onPressed: () => _openAddExpenseModal(existingExpense: exp),
                                              ),
                                              IconButton(
                                                tooltip: 'Delete Expense',
                                                padding: EdgeInsets.zero,
                                                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                                icon: const Icon(Icons.delete_outline_rounded, size: 18, color: AppTheme.mutedSlate),
                                                onPressed: () => _deleteExpense(exp),
                                              ),
                                            ],
                                          ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            );
                          }),
                      ],
                    ),
                  );
                }),
              ),
            ],
          ),

          // ================= TAB 3: SETTLEMENT & MEMBER DEBT CARDS =================
          Stack(
            children: [
              RefreshIndicator(
                onRefresh: () async {
                  await CloudSyncService().syncNow(widget.storage);
                  _load();
                },
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 90), // Bottom padding for sticky summary bar
                  children: [
                    // Settlement Summary Card
                    Container(
                      padding: const EdgeInsets.all(18),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceColor(context),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.borderColor(context)),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Monthly Cycle Settlement',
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
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: (overspends.isNotEmpty && overspends.first.isOngoingCycle
                                          ? AppTheme.brightCyan
                                          : AppTheme.brightRed)
                                      .withOpacity(0.14),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  overspends.isNotEmpty && overspends.first.isOngoingCycle
                                      ? '$_selectedMonthKey • ONGOING'
                                      : '$_selectedMonthKey • CLOSED',
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: overspends.isNotEmpty && overspends.first.isOngoingCycle
                                        ? AppTheme.brightCyan
                                        : AppTheme.brightRed,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (overspends.any((s) => s.isOngoingCycle && s.outOfPocketPaid > 0)) ...[
                            const SizedBox(height: 8),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                              decoration: BoxDecoration(
                                color: AppTheme.brightCyan.withOpacity(0.1),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(color: AppTheme.brightCyan.withOpacity(0.3)),
                              ),
                              child: const Text(
                                'Ongoing month out-of-pocket & overspend are tracked separately and adjust balances after month end.',
                                style: TextStyle(fontSize: 10.5, color: AppTheme.brightCyan, fontWeight: FontWeight.w500),
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Expanded(
                                child: Text('Total Budget:', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate)),
                              ),
                              const SizedBox(width: 8),
                              Text('${_settings.currency} ${_totalBudget.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Expanded(
                                child: Text('Total Spent (Company + Out-of-pocket):', maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate)),
                              ),
                              const SizedBox(width: 8),
                              Text('${_settings.currency} ${_totalSpentMonth.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.w600)),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Expanded(
                                child: Text('Total Overspend:', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate)),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${_settings.currency} ${_totalOverspend.toStringAsFixed(2)}',
                                style: TextStyle(fontWeight: FontWeight.bold, color: _totalOverspend > 0 ? AppTheme.neonRose : AppTheme.emeraldGreen),
                              ),
                            ],
                          ),
                          const Divider(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              const Expanded(
                                child: Text('Each Member Equal Share:', maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold)),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${_settings.currency} ${_overspendPerMember.toStringAsFixed(2)}',
                                style: const TextStyle(fontSize: 15, fontFamily: 'Poppins', fontWeight: FontWeight.bold, color: AppTheme.brightRed),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    const SizedBox(height: 14),

                    // WhatsApp Debt Reminder & Export Action Bar
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: AppTheme.brightGreen,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            icon: const Icon(Icons.share_rounded, size: 16, color: Colors.black),
                            label: const Text('WhatsApp Debts', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.black)),
                            onPressed: _sendWhatsAppDebtReminder,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.brightRed,
                              side: const BorderSide(color: AppTheme.brightRed),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                            ),
                            icon: const Icon(Icons.qr_code_2_rounded, size: 16),
                            label: const Text('AANI / Bank QR', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                            onPressed: _openAaniQrModal,
                          ),
                        ),
                      ],
                    ),

                    const SizedBox(height: 16),

                    Text(
                      'Member Debt & Credit Status',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Requirement 11 & 21: Member Debt Card with Status Chips & Rubber-Band Slam
                    ...overspends.map((status) {
                      final owes = status.netAmountToPay > 0.01;
                      final isOwedBack = status.netAmountToPay < -0.01;
                      final isRubberBandStamped = _rubberBandStampedMembers.contains(status.member.id);

                      return HapticScaleTap(
                        onTap: () => _openMemberSettlementOptionsDialog(status),
                        child: Container(
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: AppTheme.surfaceColor(context),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: status.isPaid ? AppTheme.brightGreen.withOpacity(0.4) : (owes ? AppTheme.brightRed.withOpacity(0.4) : AppTheme.borderColor(context)),
                            ),
                          ),
                          child: Row(
                            children: [
                              MemberAvatar(member: status.member, size: 36),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 3,
                                      crossAxisAlignment: WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          status.member.name,
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                          ),
                                        ),
                                        if (status.totalDaysInMonth > 0 && status.activeDays < status.totalDaysInMonth)
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                                            decoration: BoxDecoration(
                                              color: AppTheme.brightOrange.withOpacity(0.15),
                                              borderRadius: BorderRadius.circular(6),
                                              border: Border.all(color: AppTheme.brightOrange.withOpacity(0.4)),
                                            ),
                                            child: Text(
                                              status.activeDays == 0
                                                  ? '🏖️ 0/${status.totalDaysInMonth}d'
                                                  : '🏖️ ${status.activeDays}/${status.totalDaysInMonth}d',
                                              style: const TextStyle(
                                                fontSize: 9,
                                                fontWeight: FontWeight.bold,
                                                color: AppTheme.brightOrange,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                    if (status.outOfPocketPaid > 0)
                                      Text(
                                        status.isOngoingCycle
                                            ? '${status.monthKey} out-of-pocket: ${_settings.currency} ${status.outOfPocketPaid.toStringAsFixed(2)} (Applies after month end)'
                                            : 'Paid ${_settings.currency} ${status.outOfPocketPaid.toStringAsFixed(2)} out-of-pocket',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: status.isOngoingCycle ? AppTheme.brightCyan : AppTheme.emeraldGreen,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    if ((status.isOngoingCycle && status.overspendShare > 0.01) ||
                                        (status.totalDaysInMonth > 0 &&
                                            status.activeDays < status.totalDaysInMonth &&
                                            status.overspendShare > 0.01))
                                      Text(
                                        (status.totalDaysInMonth > 0 && status.activeDays < status.totalDaysInMonth)
                                            ? '${status.monthKey} mess share (${status.activeDays}/${status.totalDaysInMonth} days): ${_settings.currency} ${status.overspendShare.toStringAsFixed(2)}${status.isOngoingCycle ? " (After month end)" : ""}'
                                            : '${status.monthKey} est. overspend share: ${_settings.currency} ${status.overspendShare.toStringAsFixed(2)} (After month end)',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          color: (status.totalDaysInMonth > 0 && status.activeDays < status.totalDaysInMonth)
                                              ? AppTheme.brightOrange
                                              : AppTheme.mutedSlate,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    // Requirement 28: Forwarded / previous unpaid balance breakdown
                                    if (status.forwardedBalance.abs() > 0.01 &&
                                        (!status.isPaid || status.netAmountToPay.abs() > 0.01))
                                      Text(
                                        'Previous month balance: ${_settings.currency} ${status.forwardedBalance > 0 ? "+" : ""}${status.forwardedBalance.toStringAsFixed(2)}',
                                        style: const TextStyle(fontSize: 10.5, color: AppTheme.brightOrange, fontWeight: FontWeight.w600),
                                      ),
                                    if (status.openingBalance.abs() > 0.01 &&
                                        status.forwardedBalance.abs() <= 0.01 &&
                                        !status.isPaid &&
                                        !status.openingCleared &&
                                        status.netAmountToPay.abs() > 0.01)
                                      Text(
                                        'Opening balance: ${_settings.currency} ${status.openingBalance > 0 ? "+" : ""}${status.openingBalance.toStringAsFixed(2)}',
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w600,
                                          color: status.openingBalance > 0 ? AppTheme.brightOrange : AppTheme.emeraldGreen,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  if (status.receivedFromMemberTotal > 0 && status.netAmountToPay > 0.01) ...[
                                    Text(
                                      'Paid ${_settings.currency} ${status.receivedFromMemberTotal.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 12, fontFamily: 'Poppins', fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                                    ),
                                    const SizedBox(height: 3),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppTheme.brightOrange.withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: AppTheme.brightOrange.withOpacity(0.4)),
                                      ),
                                      child: const Text('PARTIALLY', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange)),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Owes ${_settings.currency} ${status.netAmountToPay.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 11.5, fontFamily: 'Poppins', fontWeight: FontWeight.bold, color: AppTheme.brightRed),
                                    ),
                                  ] else if (status.paidToMemberTotal > 0 && status.netAmountToPay < -0.01) ...[
                                    Text(
                                      'Company Paid ${_settings.currency} ${status.paidToMemberTotal.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 11.5, fontFamily: 'Poppins', fontWeight: FontWeight.bold, color: AppTheme.brightCyan),
                                    ),
                                    const SizedBox(height: 3),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppTheme.brightCyan.withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: AppTheme.brightCyan.withOpacity(0.4)),
                                      ),
                                      child: const Text('PARTIAL', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightCyan)),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Get back ${_settings.currency} ${(-status.netAmountToPay).toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 11.5, fontFamily: 'Poppins', fontWeight: FontWeight.bold, color: AppTheme.emeraldGreen),
                                    ),
                                  ] else if (status.customPaidAmount != null && status.customPaidAmount! > 0 && status.netAmountToPay > 0.01) ...[
                                    Text(
                                      'Paid ${_settings.currency} ${status.customPaidAmount!.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 12, fontFamily: 'Poppins', fontWeight: FontWeight.bold, color: AppTheme.brightOrange),
                                    ),
                                    const SizedBox(height: 3),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppTheme.brightOrange.withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: AppTheme.brightOrange.withOpacity(0.4)),
                                      ),
                                      child: const Text('PARTIALLY', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightOrange)),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Owes ${_settings.currency} ${status.netAmountToPay.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 11.5, fontFamily: 'Poppins', fontWeight: FontWeight.bold, color: AppTheme.brightRed),
                                    ),
                                  ] else if (owes && !status.isPaid) ...[
                                    Text(
                                      'Owes ${_settings.currency} ${status.netAmountToPay.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 13, fontFamily: 'Poppins', fontWeight: FontWeight.bold, color: AppTheme.brightRed),
                                    ),
                                    const SizedBox(height: 4),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppTheme.brightRed.withOpacity(0.12),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: const Text('PENDING', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightRed)),
                                    ),
                                  ] else if (isOwedBack && !status.isPaid) ...[
                                    Text(
                                      'Get back ${_settings.currency} ${(-status.netAmountToPay).toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 13, fontFamily: 'Poppins', fontWeight: FontWeight.bold, color: AppTheme.emeraldGreen),
                                    ),
                                    const Text('Reimbursable', style: TextStyle(fontSize: 10, color: AppTheme.emeraldGreen, fontWeight: FontWeight.bold)),
                                  ] else if (!status.isPaid && status.isOngoingCycle && status.outOfPocketPaid > 0.01) ...[
                                    Text(
                                      'Credit ${_settings.currency} ${status.outOfPocketPaid.toStringAsFixed(2)}',
                                      style: const TextStyle(fontSize: 12, fontFamily: 'Poppins', fontWeight: FontWeight.bold, color: AppTheme.brightCyan),
                                    ),
                                    const SizedBox(height: 3),
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                      decoration: BoxDecoration(
                                        color: AppTheme.brightCyan.withOpacity(0.15),
                                        borderRadius: BorderRadius.circular(6),
                                        border: Border.all(color: AppTheme.brightCyan.withOpacity(0.4)),
                                      ),
                                      child: const Text('MONTH-END', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: AppTheme.brightCyan)),
                                    ),
                                  ] else ...[
                                    // Requirement 21: Rubber-Band "PAID" Slam Stamp
                                    AnimatedScale(
                                      scale: isRubberBandStamped ? 1.05 : 1.0,
                                      duration: const Duration(milliseconds: 300),
                                      curve: Curves.elasticOut,
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: AppTheme.brightGreen.withOpacity(0.15),
                                          borderRadius: BorderRadius.circular(6),
                                          border: Border.all(color: AppTheme.brightGreen, width: 1.2),
                                        ),
                                        child: const Text('PAID ✨', style: TextStyle(fontSize: 10, fontWeight: FontWeight.w900, color: AppTheme.brightGreen, letterSpacing: 0.8)),
                                      ),
                                    ),
                                  ],
                                  if (!status.isPaid && (owes || isOwedBack)) ...[
                                    const SizedBox(height: 5),
                                    InkWell(
                                      borderRadius: BorderRadius.circular(8),
                                      onTap: () => _openIndividualPaymentReminderCard(status),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF25D366).withOpacity(0.14),
                                          borderRadius: BorderRadius.circular(8),
                                          border: Border.all(color: const Color(0xFF25D366).withOpacity(0.45)),
                                        ),
                                        child: const Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Icon(Icons.notifications_active_rounded, size: 11, color: Color(0xFF25D366)),
                                            SizedBox(width: 4),
                                            Text('Ping', style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.bold, color: Color(0xFF25D366))),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),

                    const SizedBox(height: 18),
                    _buildSettlementAndPaymentHistorySection(isDark),
                    const SizedBox(height: 90),
                  ],
                ),
              ),

              // Requirement 17: Sticky Floating Settlement Summary Bar
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: SafeArea(
                  top: false,
                  child: Container(
                    padding: EdgeInsets.only(
                      left: 16,
                      right: 16,
                      top: 12,
                      bottom: MediaQuery.of(context).padding.bottom + 8,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfaceColor(context),
                      boxShadow: [
                        BoxShadow(color: Colors.black.withOpacity(0.35), blurRadius: 16, offset: const Offset(0, -4)),
                      ],
                      border: Border(top: BorderSide(color: AppTheme.borderColor(context))),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Total Overspend:', style: TextStyle(fontSize: 10.5, color: AppTheme.mutedSlate)),
                              Text(
                                '${_settings.currency} ${_totalOverspend.toStringAsFixed(2)}',
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: _totalOverspend > 0 ? AppTheme.neonRose : AppTheme.emeraldGreen,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Expanded(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Equal Share / Member:', style: TextStyle(fontSize: 10.5, color: AppTheme.mutedSlate)),
                              Text(
                                '${_settings.currency} ${_overspendPerMember.toStringAsFixed(2)}',
                                style: const TextStyle(fontFamily: 'Poppins', fontSize: 14, fontWeight: FontWeight.bold, color: AppTheme.brightRed),
                              ),
                            ],
                          ),
                        ),
                        // Requirement 31: Only Admin Can Settle
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.brightRed,
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          ),
                          onPressed: _performMonthlySettlement,
                          child: const Text('Settle All', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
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
  }
}

// --- Custom Pitch-Black OLED Glow Donut Painter (Requirement 9 & 20) ---
class _PitchBlackOledDonutPainter extends CustomPainter {
  final Map<String, double> categoryMap;
  final Map<String, Color> categoryColors;
  final double totalSpent;
  final double sweepProgress;
  final bool isDark;
  final String? selectedCategory;

  _PitchBlackOledDonutPainter({
    required this.categoryMap,
    required this.categoryColors,
    required this.totalSpent,
    required this.sweepProgress,
    required this.isDark,
    this.selectedCategory,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (size.width - 24) / 2;
    const strokeWidth = 18.0;

    // Background track (pitch-black track)
    final bgPaint = Paint()
      ..color = isDark ? const Color(0xFF0C0B12) : const Color(0xFFE2EBE5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth;

    canvas.drawCircle(center, radius, bgPaint);

    if (totalSpent <= 0.01) return;

    double startAngle = -1.57079632679; // Top (-pi/2)
    final maxSweep = 6.28318530718 * sweepProgress; // Clockwise sweep

    double cumulativeAngle = 0.0;

    for (final entry in categoryMap.entries) {
      if (entry.value <= 0) continue;
      final sweep = (entry.value / totalSpent) * 6.28318530718;

      final actualSweep = (cumulativeAngle + sweep <= maxSweep)
          ? sweep
          : (maxSweep - cumulativeAngle).clamp(0.0, sweep);

      if (actualSweep > 0) {
        final color = categoryColors[entry.key] ?? AppTheme.electricPurple;
        final isHighlighted = selectedCategory == null || selectedCategory == entry.key;

        final arcPaint = Paint()
          ..color = isHighlighted ? color : color.withOpacity(0.3)
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.butt
          ..strokeWidth = isHighlighted ? strokeWidth : strokeWidth - 4;

        // Glow shadow
        if (isHighlighted && isDark) {
          final glowPaint = Paint()
            ..color = color.withOpacity(0.4)
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.butt
            ..strokeWidth = strokeWidth + 6
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6);
          canvas.drawArc(
            Rect.fromCircle(center: center, radius: radius),
            startAngle + cumulativeAngle,
            actualSweep,
            false,
            glowPaint,
          );
        }

        canvas.drawArc(
          Rect.fromCircle(center: center, radius: radius),
          startAngle + cumulativeAngle,
          actualSweep,
          false,
          arcPaint,
        );
      }

      cumulativeAngle += sweep;
      if (cumulativeAngle >= maxSweep) break;
    }
  }

  @override
  bool shouldRepaint(covariant _PitchBlackOledDonutPainter oldDelegate) {
    return oldDelegate.sweepProgress != sweepProgress ||
        oldDelegate.totalSpent != totalSpent ||
        oldDelegate.selectedCategory != selectedCategory;
  }
}

// --- Animated Laser Receipt Preview Widget (Sweeping Green Neon Laser) ---
class AnimatedLaserReceiptPreview extends StatefulWidget {
  final String imagePath;
  final VoidCallback? onTap;

  const AnimatedLaserReceiptPreview({
    super.key,
    required this.imagePath,
    this.onTap,
  });

  @override
  State<AnimatedLaserReceiptPreview> createState() => _AnimatedLaserReceiptPreviewState();
}

class _AnimatedLaserReceiptPreviewState extends State<AnimatedLaserReceiptPreview> with SingleTickerProviderStateMixin {
  late AnimationController _laserController;
  late Animation<double> _laserAnimation;

  @override
  void initState() {
    super.initState();
    _laserController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
    _laserAnimation = Tween<double>(begin: 0.08, end: 0.92).animate(
      CurvedAnimation(parent: _laserController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _laserController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: widget.onTap,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          width: 64,
          height: 64,
          child: Stack(
            fit: StackFit.expand,
            children: [
              UniversalImage(imagePath: widget.imagePath, fit: BoxFit.cover),
              // Subtle dark gradient
              Container(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.black.withOpacity(0.15),
                      Colors.black.withOpacity(0.35),
                    ],
                  ),
                ),
              ),
              // Continuous Animated Green Laser Sweep Line
              AnimatedBuilder(
                animation: _laserAnimation,
                builder: (context, child) {
                  return Align(
                    alignment: Alignment(0.0, (_laserAnimation.value * 2) - 1.0),
                    child: Container(
                      width: double.infinity,
                      height: 3,
                      decoration: BoxDecoration(
                        color: AppTheme.brightGreen,
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.brightGreen.withOpacity(0.9),
                            blurRadius: 8,
                            spreadRadius: 2,
                          ),
                          BoxShadow(
                            color: AppTheme.brightGreen.withOpacity(0.5),
                            blurRadius: 14,
                            spreadRadius: 3,
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
              // OCR tag
              Positioned(
                bottom: 3,
                right: 3,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: Colors.black.withOpacity(0.75),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: const Text(
                    'SCAN',
                    style: TextStyle(
                      fontSize: 7.5,
                      fontWeight: FontWeight.w900,
                      color: AppTheme.brightGreen,
                      letterSpacing: 0.5,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
