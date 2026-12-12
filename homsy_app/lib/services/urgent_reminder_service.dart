import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../services/rotation_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';

class UrgentAlertItem {
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final Color color;
  final int targetTabIndex; // 0: Dashboard, 1: Shopping, 2: Chores, 3: Finances
  final String actionType; // 'wifi', 'gas', 'finances', 'chores'

  const UrgentAlertItem({
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.color,
    required this.targetTabIndex,
    required this.actionType,
  });
}

class UrgentReminderService {
  static List<UrgentAlertItem> evaluateAlerts(StorageService storage, {DateTime? nowOverride}) {
    final now = nowOverride ?? DateTime.now();
    final settings = storage.getSettings();
    final members = storage.getMembers();
    final current = storage.getLoggedInMember();
    final expenses = storage.getExpenses();
    final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final alerts = <UrgentAlertItem>[];

    // 1. Etisalat WiFi Bill Reminder (due 15th of every month; urgent 11th..16th if unpaid)
    final hasPaidWifiThisMonth = expenses.any((e) =>
        e.monthKey == monthKey &&
        (e.category == 'Internet & WiFi' ||
            e.title.toLowerCase().contains('etisalat') ||
            e.title.toLowerCase().contains('wifi')));
    if (!hasPaidWifiThisMonth && now.day >= 11 && now.day <= 17) {
      alerts.add(UrgentAlertItem(
        id: 'urgent_wifi_$monthKey',
        title: now.day > 15 ? 'URGENT: Etisalat WiFi Overdue!' : 'Etisalat WiFi Due by 15th',
        subtitle: 'Tap to record payment & prevent line suspension',
        icon: Icons.wifi_tethering_error_rounded,
        color: AppTheme.brightCyan,
        targetTabIndex: 3,
        actionType: 'wifi',
      ));
    }

    // 2. Payday Settle Alert (around 5th)
    if (now.day >= 3 && now.day <= 6) {
      alerts.add(UrgentAlertItem(
        id: 'urgent_payday_$monthKey',
        title: 'Payday Settlement Window (5th)',
        subtitle: 'Review pending member balances & settle cycle expenses',
        icon: Icons.account_balance_wallet_rounded,
        color: AppTheme.brightPurple,
        targetTabIndex: 3,
        actionType: 'finances',
      ));
    }

    // 3. Cooking Gas Low / Depletion Threshold Alert
    if (storage.hasRealGasPurchase()) {
      final daysUsed = now.difference(storage.getLastGasPurchaseDate()).inDays;
      if (daysUsed >= settings.gasAlertDaysThreshold) {
        alerts.add(UrgentAlertItem(
          id: 'urgent_gas_$monthKey',
          title: 'Cooking Gas Low ($daysUsed Days Used)',
          subtitle: 'Steppini spare threshold reached (${settings.gasAlertDaysThreshold}d). Refill soon!',
          icon: Icons.local_fire_department_rounded,
          color: AppTheme.brightOrange,
          targetTabIndex: 0,
          actionType: 'gas',
        ));
      }
    }

    // 4. Budget Variance Alert (>= 75% or >= 90%)
    final billable = members.where((m) => !m.isViewer).toList();
    final activeCount = billable.where((m) => !m.isOnVacation).length;
    final effectiveCount = activeCount > 0 ? activeCount : billable.length;
    final baseBudget = effectiveCount * settings.allowancePerMember;
    final extraBudget = storage.getTotalExtraBudget(monthKey);
    final totalBudget = baseBudget + extraBudget;
    final monthSpent = expenses
        .where((e) => e.monthKey == monthKey && !e.isSettled)
        .fold(0.0, (s, e) => s + e.amount);
    if (totalBudget > 0) {
      final pct = (monthSpent / totalBudget) * 100;
      if (pct >= 90) {
        alerts.add(UrgentAlertItem(
          id: 'urgent_budget_90_$monthKey',
          title: pct > 100
              ? 'Budget Exceeded (${pct.toStringAsFixed(0)}%)'
              : 'Budget Critical (${pct.toStringAsFixed(0)}% Used)',
          subtitle: 'Spent ${settings.currency} ${monthSpent.toStringAsFixed(0)} of ${totalBudget.toStringAsFixed(0)}',
          icon: Icons.warning_amber_rounded,
          color: AppTheme.brightRed,
          targetTabIndex: 3,
          actionType: 'finances',
        ));
      } else if (pct >= 75) {
        alerts.add(UrgentAlertItem(
          id: 'urgent_budget_75_$monthKey',
          title: '75% Budget Threshold Reached (${pct.toStringAsFixed(0)}%)',
          subtitle: 'Check category variance in Finances -> Budget & Graphs',
          icon: Icons.trending_up_rounded,
          color: AppTheme.warmAmber,
          targetTabIndex: 3,
          actionType: 'finances',
        ));
      }
    }

    // 5. Today's Assigned Chore Turn for Logged-In Member (or overall pending Fri/Sun)
    if (settings.dutyReminderEnabled && members.isNotEmpty) {
      final todayKey = DateFormat('yyyy-MM-dd').format(now);
      final duties = RotationService.getDutiesForDate(now, members);
      final isFriOrSun = now.weekday == DateTime.friday || now.weekday == DateTime.sunday;
      final myId = current?.id;
      final myPending = <String>[];

      if (duties.kitchenMember?.id == myId && !storage.isChoreDone(todayKey, 'kitchen')) {
        myPending.add('Kitchen Cleaning');
      }
      if (myId != null &&
          duties.laundryMembers.any((m) => m.id == myId) &&
          !storage.isChoreDone(todayKey, 'laundry_$myId')) {
        myPending.add('Uniform Laundry');
      }
      if (isFriOrSun && myId != null) {
        if (duties.bathroom1Cleaner?.id == myId && !storage.isWeeklyChoreDoneForWeek(now, 'bath1')) {
          myPending.add('Bathroom 1');
        }
        if (duties.bathroom2Cleaner?.id == myId && !storage.isWeeklyChoreDoneForWeek(now, 'bath2')) {
          myPending.add('Bathroom 2');
        }
        if (duties.room1Cleaner?.id == myId && !storage.isWeeklyChoreDoneForWeek(now, 'room1')) {
          myPending.add('Room 1');
        }
        if (duties.room2Cleaner?.id == myId && !storage.isWeeklyChoreDoneForWeek(now, 'room2')) {
          myPending.add('Room 2');
        }
        if (duties.room3Cleaner?.id == myId && !storage.isWeeklyChoreDoneForWeek(now, 'room3')) {
          myPending.add('Room 3');
        }
      }

      if (myPending.isNotEmpty) {
        alerts.add(UrgentAlertItem(
          id: 'urgent_my_chore_$todayKey',
          title: 'Your Chore Turn Today: ${myPending.join(", ")}',
          subtitle: 'Tap to open Chores & mark as done when finished',
          icon: Icons.cleaning_services_rounded,
          color: AppTheme.brightGreen,
          targetTabIndex: 2,
          actionType: 'chores',
        ));
      }
    }

    return alerts;
  }
}
