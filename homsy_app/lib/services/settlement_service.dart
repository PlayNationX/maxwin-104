import '../models/company_settings.dart';
import '../models/expense_item.dart';
import '../models/member.dart';

/// Per-member financial calculation result for a specific calendar month cycle.
class MemberCycleCalculation {
  final Member member;
  final String monthKey;
  final bool isOngoingCycle;
  final double openingBalance;
  final double openingAppliedHere;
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
  final double endOfCycleCarryOut;
  final int activeDays;
  final int totalDaysInMonth;

  const MemberCycleCalculation({
    required this.member,
    required this.monthKey,
    required this.isOngoingCycle,
    required this.openingBalance,
    this.openingAppliedHere = 0.0,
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
    required this.endOfCycleCarryOut,
    this.activeDays = 0,
    this.totalDaysInMonth = 0,
  });
}

/// Complete cycle summary and per-member breakdown for a billing month (`YYYY-MM`).
class CycleSettlementSummary {
  final String monthKey;
  final bool isClosed;
  final bool isArchived;
  final double totalBudget;
  final double usedCompanyCard;
  final double memberOutOfPocket;
  final double totalSpent;
  final double totalOverspend;
  final double overspendPerMember;
  final List<MemberCycleCalculation> memberCalculations;
  final List<Map<String, dynamic>> cyclePaymentHistory;

  const CycleSettlementSummary({
    required this.monthKey,
    required this.isClosed,
    required this.isArchived,
    required this.totalBudget,
    required this.usedCompanyCard,
    required this.memberOutOfPocket,
    required this.totalSpent,
    required this.totalOverspend,
    required this.overspendPerMember,
    required this.memberCalculations,
    required this.cyclePaymentHistory,
  });

  bool get isOngoing => !isClosed;
}

/// Pure, deterministic monthly cycle & settlement engine.
///
/// Enforces:
/// 1. Strict calendar-month expense filtering (1st to 30/31st by `expense.date`).
/// 2. Cycle separation during ongoing months: current-month out-of-pocket
///    purchases and overspend wait until the month closes rather than reducing
///    prior unpaid balances mid-month. Once the month closes, out-of-pocket credit
///    and overspend combine with unpaid prior debt (old + new).
/// 3. FIFO cross-month clearing: payments recorded in a later cycle (e.g., Dec)
///    for a member's prior balance also clear the unpaid balance on that prior
///    month's statement (e.g., Nov) without double-counting into subsequent cycles.
class SettlementService {
  static String monthKeyForDate(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}';
  }

  static String nextMonthKey(String monthKey) {
    final parts = monthKey.split('-');
    if (parts.length == 2) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (y != null && m != null && m >= 1 && m <= 12) {
        final next = (m == 12) ? DateTime(y + 1, 1, 1) : DateTime(y, m + 1, 1);
        return monthKeyForDate(next);
      }
    }
    final now = DateTime.now();
    final next = (now.month == 12) ? DateTime(now.year + 1, 1, 1) : DateTime(now.year, now.month + 1, 1);
    return monthKeyForDate(next);
  }

  static String prevMonthKey(String monthKey) {
    final parts = monthKey.split('-');
    if (parts.length == 2) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (y != null && m != null && m >= 1 && m <= 12) {
        final prev = (m == 1) ? DateTime(y - 1, 12, 1) : DateTime(y, m - 1, 1);
        return monthKeyForDate(prev);
      }
    }
    final now = DateTime.now();
    final prev = (now.month == 1) ? DateTime(now.year - 1, 12, 1) : DateTime(now.year, now.month - 1, 1);
    return monthKeyForDate(prev);
  }

  static List<ExpenseItem> expensesForMonth(List<ExpenseItem> expenses, String monthKey) {
    return expenses.where((e) => monthKeyForDate(e.date) == monthKey).toList();
  }

  static int daysInMonthKey(String monthKey) {
    final parts = monthKey.split('-');
    if (parts.length == 2) {
      final y = int.tryParse(parts[0]);
      final m = int.tryParse(parts[1]);
      if (y != null && m != null && m >= 1 && m <= 12) {
        return DateTime(y, m + 1, 0).day;
      }
    }
    return 30;
  }

  static List<({DateTime start, DateTime? end})> _vacationIntervalsForMember(Member m) {
    final intervals = <({DateTime start, DateTime? end})>[];

    for (final h in m.vacationHistory) {
      final s = DateTime.tryParse(h['start'] ?? '');
      final e = DateTime.tryParse(h['end'] ?? '');
      if (s != null) {
        intervals.add((
          start: DateTime(s.year, s.month, s.day),
          end: e != null ? DateTime(e.year, e.month, e.day) : null,
        ));
      }
    }

    if (m.vacationStartDate != null && m.vacationStartDate!.isNotEmpty) {
      final s = DateTime.tryParse(m.vacationStartDate!);
      final e = (m.vacationEndDate != null && m.vacationEndDate!.isNotEmpty)
          ? DateTime.tryParse(m.vacationEndDate!)
          : null;
      if (s != null) {
        intervals.add((
          start: DateTime(s.year, s.month, s.day),
          end: m.isOnVacation ? null : (e != null ? DateTime(e.year, e.month, e.day) : null),
        ));
      }
    }
    return intervals;
  }

  /// Counts how many calendar days in [monthKey] member [m] used the mess
  /// (i.e. NOT inside any vacation interval `[start, end)`).
  ///
  /// Example: went on vacation `2026-12-21` -> days Dec 1..20 are active (20 days),
  /// Dec 21..31 are vacation days (0 mess charge).
  static int activeMessDaysInMonth(Member m, String monthKey) {
    if (m.isViewer) return 0;
    final parts = monthKey.split('-');
    if (parts.length != 2) return m.isOnVacation ? 0 : 30;
    final y = int.tryParse(parts[0]);
    final mo = int.tryParse(parts[1]);
    if (y == null || mo == null || mo < 1 || mo > 12) return m.isOnVacation ? 0 : 30;

    final totalDays = DateTime(y, mo + 1, 0).day;
    final intervals = _vacationIntervalsForMember(m);

    if (intervals.isEmpty) {
      return m.isOnVacation ? 0 : totalDays;
    }

    int activeCount = 0;
    for (int d = 1; d <= totalDays; d++) {
      final dayDate = DateTime(y, mo, d);
      bool onLeaveToday = false;
      for (final iv in intervals) {
        final afterOrOnStart = !dayDate.isBefore(iv.start);
        final beforeEnd = iv.end == null || dayDate.isBefore(iv.end!);
        if (afterOrOnStart && beforeEnd) {
          onLeaveToday = true;
          break;
        }
      }
      if (!onLeaveToday) activeCount++;
    }
    return activeCount;
  }

  /// Whether [m] is included in the company mess allowance budget for [monthKey]:
  /// - In the month a member *starts* vacation (e.g. leaves Dec 21), the ongoing month
  ///   keeps the full budget (`true`).
  /// - In any subsequent month where they are away for the entire month (still hasn't
  ///   returned / 0 active days, and didn't start vacation in [monthKey]), their budget
  ///   allowance is reduced (`false`) until the month they return (`activeDays > 0`).
  static bool isMemberIncludedInMonthBudget(Member m, String monthKey) {
    if (m.isViewer) return false;
    final activeDays = activeMessDaysInMonth(m, monthKey);
    if (activeDays > 0) return true;

    final intervals = _vacationIntervalsForMember(m);
    for (final iv in intervals) {
      if (monthKeyForDate(iv.start) == monthKey) {
        return true;
      }
    }
    return false;
  }

  static int budgetMemberCountForMonth(List<Member> members, String monthKey) {
    return members.where((m) => isMemberIncludedInMonthBudget(m, monthKey)).length;
  }

  static bool isCycleClosed({
    required String monthKey,
    required DateTime now,
    required Set<String> archivedMonthKeys,
  }) {
    final currentKey = monthKeyForDate(now);
    return monthKey.compareTo(currentKey) < 0 || archivedMonthKeys.contains(monthKey);
  }

  static CycleSettlementSummary calculate({
    required String targetMonthKey,
    required List<Member> members,
    required CompanySettings settings,
    required List<ExpenseItem> expenses,
    required List<Map<String, dynamic>> extraBudgets,
    required Map<String, Map<String, bool>> overspendPaymentsByMonth,
    required Map<String, Map<String, double>> customPaymentsByMonth,
    required Map<String, Map<String, double>> forwardedBalancesByMonth,
    required List<Map<String, dynamic>> memberPaymentHistory,
    required List<Map<String, dynamic>> archivedSettlements,
    required Set<String> openingClearedMemberIds,
    DateTime? now,
    bool forceCloseTargetMonth = false,
  }) {
    final refNow = now ?? DateTime.now();
    final currentKey = monthKeyForDate(refNow);
    // Exclude Viewer-only members from all financial budget, overspend & settlement math
    final participantMembers = members.where((m) => !m.isViewer).toList();

    // Index archived records by monthKey
    final Map<String, Map<String, dynamic>> archivedByMonth = {};
    for (final rec in archivedSettlements) {
      final mk = rec['monthKey']?.toString();
      if (mk != null && mk.isNotEmpty) {
        archivedByMonth[mk] = rec;
      }
    }
    final archivedKeys = archivedByMonth.keys.toSet();

    // Recover earliest archived openingBalances snapshot (used if 1-Tap Settle already zeroed Member.outstandingBalance)
    final sortedArchiveKeys = archivedByMonth.keys.toList()..sort();
    String? earliestOpeningArchiveMonth;
    final Map<String, double> archivedOpeningBalances = {};
    for (final ak in sortedArchiveKeys) {
      final ob = archivedByMonth[ak]?['openingBalances'];
      if (ob is Map && ob.isNotEmpty) {
        earliestOpeningArchiveMonth = ak;
        ob.forEach((k, v) {
          if (v is num) archivedOpeningBalances[k.toString()] = v.toDouble();
        });
        break;
      }
    }

    // Extra budgets summed by monthKey
    final Map<String, double> extraByMonth = {};
    for (final eb in extraBudgets) {
      final mk = eb['monthKey']?.toString();
      if (mk == null || mk.isEmpty) continue;
      extraByMonth[mk] = (extraByMonth[mk] ?? 0.0) + ((eb['amount'] as num?)?.toDouble() ?? 0.0);
    }

    // Group expenses strictly by calendar month of e.date (1st to 30/31st)
    final Map<String, List<ExpenseItem>> expensesByMonth = {};
    for (final e in expenses) {
      final mk = monthKeyForDate(e.date);
      expensesByMonth.putIfAbsent(mk, () => []).add(e);
    }

    // Group payment history by monthKey
    final Map<String, List<Map<String, dynamic>>> paymentsByMonth = {};
    for (final p in memberPaymentHistory) {
      final mk = p['monthKey']?.toString();
      if (mk == null || mk.isEmpty) continue;
      paymentsByMonth.putIfAbsent(mk, () => []).add(p);
    }

    // Build chronological timeline of all relevant months
    final Set<String> monthSet = {
      ...expensesByMonth.keys,
      ...paymentsByMonth.keys,
      ...overspendPaymentsByMonth.keys,
      ...customPaymentsByMonth.keys,
      ...forwardedBalancesByMonth.keys,
      ...archivedByMonth.keys,
      ...extraByMonth.keys,
      targetMonthKey,
      currentKey,
    };
    final sortedMonths = monthSet.toList()..sort();

    // Determine initial opening balance and entry month for each member
    final Map<String, double> initialOpeningByMember = {};
    final Map<String, String> openingEntryMonthByMember = {};
    for (final m in participantMembers) {
      if (m.outstandingBalance.abs() > 0.01) {
        initialOpeningByMember[m.id] = m.outstandingBalance;
        openingEntryMonthByMember[m.id] = sortedMonths.first;
      } else if (archivedOpeningBalances.containsKey(m.id)) {
        initialOpeningByMember[m.id] = archivedOpeningBalances[m.id]!;
        openingEntryMonthByMember[m.id] = earliestOpeningArchiveMonth ?? sortedMonths.first;
      } else {
        initialOpeningByMember[m.id] = 0.0;
        openingEntryMonthByMember[m.id] = sortedMonths.first;
      }
    }

    // Precompute monthly purchase metrics with day-weighted vacation pro-rating
    final Map<String, _MonthMetrics> metricsByMonth = {};
    final Map<String, Map<String, int>> activeDaysByMonthMember = {};
    final Map<String, int> daysInMonthMap = {};
    for (final mk in sortedMonths) {
      final mExps = expensesByMonth[mk] ?? const <ExpenseItem>[];
      final compCard = mExps.where((e) => e.isCompanyCard).fold(0.0, (s, e) => s + e.amount);
      final oopTotal = mExps.where((e) => !e.isCompanyCard).fold(0.0, (s, e) => s + e.amount);
      final totalSpent = compCard + oopTotal;
      final budgetCount = budgetMemberCountForMonth(members, mk);
      final baseBudget = settings.allowancePerMember * budgetCount;
      final extra = extraByMonth[mk] ?? 0.0;
      final totalBudget = baseBudget + extra;
      final totalOverspend = totalSpent > totalBudget ? (totalSpent - totalBudget) : 0.0;

      final daysInMo = daysInMonthKey(mk);
      daysInMonthMap[mk] = daysInMo;
      final memberDaysMap = <String, int>{};
      int totalActiveMemberDays = 0;
      for (final m in participantMembers) {
        final d = activeMessDaysInMonth(m, mk);
        memberDaysMap[m.id] = d;
        totalActiveMemberDays += d;
      }
      activeDaysByMonthMember[mk] = memberDaysMap;

      // Full-month equal share per member (vacationers pay activeDays / totalDaysInMonth of this rate)
      final rawFullMonthShare = totalActiveMemberDays > 0
          ? totalOverspend * (daysInMo / totalActiveMemberDays)
          : 0.0;

      final archivedRec = archivedByMonth[mk];
      final sharePerMember = (archivedRec != null && archivedRec['sharePerMember'] is num)
          ? (archivedRec['sharePerMember'] as num).toDouble()
          : rawFullMonthShare;

      metricsByMonth[mk] = _MonthMetrics(
        monthKey: mk,
        totalBudget: totalBudget,
        usedCompanyCard: compCard,
        memberOutOfPocket: oopTotal,
        totalSpent: totalSpent,
        totalOverspend: totalOverspend,
        overspendPerMember: sharePerMember,
        totalActiveMemberDays: totalActiveMemberDays,
      );
    }

    // Pre-pass: record per-month raw values during forward simulation so closed
    // past months can apply FIFO clearing from subsequent months cleanly.
    final Map<String, double> carryBeforeTarget = {};
    final Map<String, _MemberMonthSnapshot> targetSnapshots = {};
    final Map<String, List<_MemberMonthSnapshot>> snapshotsByMember = {
      for (final m in participantMembers) m.id: [],
    };

    final Map<String, double> runningCarryByMember = {
      for (final m in participantMembers) m.id: 0.0,
    };
    final Map<String, bool> priorActivityByMember = {
      for (final m in participantMembers) m.id: false,
    };

    for (final mk in sortedMonths) {
      final mm = metricsByMonth[mk]!;
      final mExps = expensesByMonth[mk] ?? const <ExpenseItem>[];
      final mPayments = paymentsByMonth[mk] ?? const <Map<String, dynamic>>[];
      final opMap = overspendPaymentsByMonth[mk] ?? const <String, bool>{};
      final custMap = customPaymentsByMonth[mk] ?? const <String, double>{};
      final fwdMap = forwardedBalancesByMonth[mk] ?? const <String, double>{};

      final closed = (mk == targetMonthKey && forceCloseTargetMonth) ||
          isCycleClosed(monthKey: mk, now: refNow, archivedMonthKeys: archivedKeys);

      for (final m in participantMembers) {
        double forwardedIn = runningCarryByMember[m.id] ?? 0.0;
        double openingHere = 0.0;

        // Inject member's opening balance at its entry month
        if (openingEntryMonthByMember[m.id] == mk) {
          final ob = initialOpeningByMember[m.id] ?? 0.0;
          if (ob.abs() > 0.01) {
            openingHere = ob;
            priorActivityByMember[m.id] = true;
          }
        }

        // Inject manual/standalone forwardedBalances[mk] if no prior simulated activity already produced it
        final explicitFwd = fwdMap[m.id] ?? 0.0;
        if (explicitFwd.abs() > 0.01 && priorActivityByMember[m.id] != true) {
          forwardedIn += explicitFwd;
          priorActivityByMember[m.id] = true;
        }

        final double priorCarry = forwardedIn + openingHere;

        final memberOOP = mExps
            .where((e) => !e.isCompanyCard && e.paidByMemberId == m.id)
            .fold(0.0, (s, e) => s + e.amount);
        final memberDays = activeDaysByMonthMember[mk]?[m.id] ?? 0;
        final daysInMo = daysInMonthMap[mk] ?? 30;
        final archivedRec = archivedByMonth[mk];
        final archivedMemberShares = archivedRec?['memberShares'];
        final double memberShare;
        if (archivedMemberShares is Map && archivedMemberShares[m.id] is num) {
          memberShare = (archivedMemberShares[m.id] as num).toDouble();
        } else if (archivedRec != null && archivedRec['sharePerMember'] is num) {
          memberShare = daysInMo > 0 ? mm.overspendPerMember * (memberDays / daysInMo) : 0.0;
        } else {
          memberShare = mm.totalActiveMemberDays > 0
              ? mm.totalOverspend * (memberDays / mm.totalActiveMemberDays)
              : 0.0;
        }

        final memberHistory = mPayments
            .where((p) => p['memberId'] == m.id)
            .toList()
          ..sort((a, b) => (b['date']?.toString() ?? '').compareTo(a['date']?.toString() ?? ''));

        double directReceived = memberHistory
            .where((p) => p['type'] == 'received_from_member')
            .fold(0.0, (s, p) => s + ((p['amount'] as num?)?.toDouble() ?? 0.0));
        final directPaidTo = memberHistory
            .where((p) => p['type'] == 'paid_to_member')
            .fold(0.0, (s, p) => s + ((p['amount'] as num?)?.toDouble() ?? 0.0));

        final customPaid = custMap[m.id];
        if (memberHistory.isEmpty && customPaid != null && customPaid > 0) {
          directReceived = customPaid;
        }

        final isMarkedPaidDirect = opMap[m.id] == true;
        final hasLegacyPaidFlag = isMarkedPaidDirect &&
            memberHistory.isEmpty &&
            directReceived == 0.0 &&
            directPaidTo == 0.0;

        if (memberOOP > 0.01 ||
            memberShare > 0.01 ||
            directReceived > 0.01 ||
            directPaidTo > 0.01 ||
            isMarkedPaidDirect ||
            archivedByMonth.containsKey(mk)) {
          priorActivityByMember[m.id] = true;
        }

        // Closed cycle math merges old + new; ongoing cycle keeps prior due separate from new OOP/share
        final double endOfCycleCarryOut = hasLegacyPaidFlag
            ? 0.0
            : ((priorCarry + memberShare - memberOOP) - directReceived + directPaidTo);

        final double dueInMonth = closed
            ? endOfCycleCarryOut
            : (hasLegacyPaidFlag ? 0.0 : (priorCarry - directReceived + directPaidTo));

        final snap = _MemberMonthSnapshot(
          monthKey: mk,
          closed: closed,
          forwardedFromPrev: forwardedIn,
          openingAppliedHere: openingHere,
          priorCarry: priorCarry,
          memberOOP: memberOOP,
          memberShare: memberShare,
          customPaid: customPaid,
          directHistory: memberHistory,
          directReceived: directReceived,
          directPaidTo: directPaidTo,
          isMarkedPaidDirect: isMarkedPaidDirect,
          hasLegacyPaidFlag: hasLegacyPaidFlag,
          dueInMonth: dueInMonth,
          endOfCycleCarryOut: endOfCycleCarryOut,
        );

        snapshotsByMember[m.id]!.add(snap);
        if (mk == targetMonthKey) {
          carryBeforeTarget[m.id] = priorCarry;
          targetSnapshots[m.id] = snap;
        }

        runningCarryByMember[m.id] = endOfCycleCarryOut;
      }
    }

    // Build final MemberCycleCalculation + apply FIFO cross-month clearing for closed targetMonthKey
    final List<MemberCycleCalculation> memberCalcs = [];
    final List<Map<String, dynamic>> combinedCycleHistory = List<Map<String, dynamic>>.from(
      paymentsByMonth[targetMonthKey] ?? const <Map<String, dynamic>>[],
    );

    final targetIndex = sortedMonths.indexOf(targetMonthKey);
    final targetClosed = (forceCloseTargetMonth) ||
        isCycleClosed(monthKey: targetMonthKey, now: refNow, archivedMonthKeys: archivedKeys);

    for (final m in participantMembers) {
      final snap = targetSnapshots[m.id]!;
      final memberSnaps = snapshotsByMember[m.id]!;
      double netToPay = snap.dueInMonth;
      double receivedTotal = snap.directReceived;
      double paidToTotal = snap.directPaidTo;
      double clearingFromLater = 0.0;
      final List<Map<String, dynamic>> effectiveHistory = List<Map<String, dynamic>>.from(snap.directHistory);

      // Apply FIFO clearing from later months (mk2 > targetMonthKey) onto closed targetMonthKey!
      if (snap.closed && netToPay.abs() > 0.01 && targetIndex >= 0) {
        final bool lookingForMemberReceipts = netToPay > 0.01;
        double remainingToClear = netToPay.abs();

        for (int i = targetIndex + 1; i < memberSnaps.length && remainingToClear > 0.01; i++) {
          final futureSnap = memberSnaps[i];

          // Sort future month entries chronologically oldest-first for deterministic FIFO
          final chronologicalEntries = List<Map<String, dynamic>>.from(futureSnap.directHistory)
            ..sort((a, b) => (a['date']?.toString() ?? '').compareTo(b['date']?.toString() ?? ''));

          for (final entry in chronologicalEntries) {
            if (remainingToClear <= 0.01) break;
            final eType = entry['type']?.toString() ?? '';
            final matchesDirection = lookingForMemberReceipts
                ? eType == 'received_from_member'
                : eType == 'paid_to_member';
            if (!matchesDirection) continue;

            final amt = (entry['amount'] as num?)?.toDouble() ?? 0.0;
            if (amt <= 0.01) continue;

            final applied = amt > remainingToClear ? remainingToClear : amt;
            remainingToClear -= applied;
            clearingFromLater += applied;

            if (lookingForMemberReceipts) {
              receivedTotal += applied;
              netToPay -= applied;
            } else {
              paidToTotal += applied;
              netToPay += applied;
            }

            final annotated = <String, dynamic>{
              ...entry,
              'appliedAmount': applied,
              'sourceMonthKey': futureSnap.monthKey,
              'isCrossMonthClearing': true,
            };
            effectiveHistory.add(annotated);
            combinedCycleHistory.add(annotated);
          }

          // Fallback for legacy full settlement flag without ledger entries in future month
          if (remainingToClear > 0.01 && futureSnap.hasLegacyPaidFlag) {
            clearingFromLater += remainingToClear;
            if (lookingForMemberReceipts) {
              receivedTotal += remainingToClear;
              netToPay = 0.0;
            } else {
              paidToTotal += remainingToClear;
              netToPay = 0.0;
            }
            remainingToClear = 0.0;
          }
        }
      }

      effectiveHistory.sort((a, b) => (b['date']?.toString() ?? '').compareTo(a['date']?.toString() ?? ''));

      final bool isPaid;
      if (snap.hasLegacyPaidFlag) {
        isPaid = true;
      } else if (netToPay.abs() <= 0.01) {
        if (!snap.closed) {
          // Ongoing month: PAID if prior debt was paid/zero and no held OOP waiting for month-end
          if (snap.priorCarry.abs() > 0.01 || snap.isMarkedPaidDirect || receivedTotal > 0.01 || paidToTotal > 0.01) {
            isPaid = true;
          } else {
            isPaid = snap.memberOOP <= 0.01 && snap.memberShare <= 0.01;
          }
        } else {
          // Closed month with zero net remaining
          isPaid = true;
        }
      } else {
        isPaid = false;
      }

      final obVal = initialOpeningByMember[m.id] ?? 0.0;
      memberCalcs.add(MemberCycleCalculation(
        member: m,
        monthKey: targetMonthKey,
        isOngoingCycle: !snap.closed,
        openingBalance: obVal,
        openingAppliedHere: snap.openingAppliedHere,
        outOfPocketPaid: snap.memberOOP,
        overspendShare: snap.memberShare,
        forwardedBalance: snap.forwardedFromPrev,
        customPaidAmount: snap.customPaid,
        receivedFromMemberTotal: receivedTotal,
        paidToMemberTotal: paidToTotal,
        clearingFromLaterTotal: clearingFromLater,
        paymentHistory: effectiveHistory,
        openingCleared: openingClearedMemberIds.contains(m.id),
        netAmountToPay: netToPay.abs() <= 0.01 ? 0.0 : netToPay,
        isPaid: isPaid,
        endOfCycleCarryOut: snap.endOfCycleCarryOut,
        activeDays: activeDaysByMonthMember[targetMonthKey]?[m.id] ?? 0,
        totalDaysInMonth: daysInMonthMap[targetMonthKey] ?? 30,
      ));
    }

    combinedCycleHistory.sort((a, b) => (b['date']?.toString() ?? '').compareTo(a['date']?.toString() ?? ''));

    final mm = metricsByMonth[targetMonthKey]!;
    return CycleSettlementSummary(
      monthKey: targetMonthKey,
      isClosed: targetClosed,
      isArchived: archivedByMonth.containsKey(targetMonthKey),
      totalBudget: mm.totalBudget,
      usedCompanyCard: mm.usedCompanyCard,
      memberOutOfPocket: mm.memberOutOfPocket,
      totalSpent: mm.totalSpent,
      totalOverspend: mm.totalOverspend,
      overspendPerMember: mm.overspendPerMember,
      memberCalculations: memberCalcs,
      cyclePaymentHistory: combinedCycleHistory,
    );
  }
}

class _MonthMetrics {
  final String monthKey;
  final double totalBudget;
  final double usedCompanyCard;
  final double memberOutOfPocket;
  final double totalSpent;
  final double totalOverspend;
  final double overspendPerMember;
  final int totalActiveMemberDays;

  const _MonthMetrics({
    required this.monthKey,
    required this.totalBudget,
    required this.usedCompanyCard,
    required this.memberOutOfPocket,
    required this.totalSpent,
    required this.totalOverspend,
    required this.overspendPerMember,
    required this.totalActiveMemberDays,
  });
}

class _MemberMonthSnapshot {
  final String monthKey;
  final bool closed;
  final double forwardedFromPrev;
  final double openingAppliedHere;
  final double priorCarry;
  final double memberOOP;
  final double memberShare;
  final double? customPaid;
  final List<Map<String, dynamic>> directHistory;
  final double directReceived;
  final double directPaidTo;
  final bool isMarkedPaidDirect;
  final bool hasLegacyPaidFlag;
  final double dueInMonth;
  final double endOfCycleCarryOut;

  const _MemberMonthSnapshot({
    required this.monthKey,
    required this.closed,
    required this.forwardedFromPrev,
    required this.openingAppliedHere,
    required this.priorCarry,
    required this.memberOOP,
    required this.memberShare,
    required this.customPaid,
    required this.directHistory,
    required this.directReceived,
    required this.directPaidTo,
    required this.isMarkedPaidDirect,
    required this.hasLegacyPaidFlag,
    required this.dueInMonth,
    required this.endOfCycleCarryOut,
  });
}
