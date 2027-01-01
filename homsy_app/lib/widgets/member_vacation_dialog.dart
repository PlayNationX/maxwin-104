import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/member.dart';
import '../theme/app_theme.dart';

/// Shared date picker dialog for marking a flatmate's Vacation Start Date
/// (supports past dates so forgotten dates can be corrected) or Return Date.
class MemberVacationDialog {
  MemberVacationDialog._();

  static DateTime _normalize(DateTime d) => DateTime(d.year, d.month, d.day);

  static String formatKey(DateTime d) {
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  /// Opens a dialog allowing Admin to choose the member's Vacation Start Date
  /// (including past dates), showing live active mess days for that month.
  /// Returns the selected [DateTime], or null if canceled.
  static Future<DateTime?> showStartDateDialog(
    BuildContext context, {
    required Member member,
    DateTime? initialDate,
    bool isEditingExisting = false,
  }) async {
    final now = DateTime.now();
    DateTime selectedDate = _normalize(initialDate ?? DateTime.tryParse(member.vacationStartDate ?? '') ?? now);
    final isDark = AppTheme.isDark(context);

    return showDialog<DateTime>(
      context: context,
      builder: (dCtx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            final daysInMonth = DateTime(selectedDate.year, selectedDate.month + 1, 0).day;
            final activeDaysBeforeVacation = (selectedDate.day - 1).clamp(0, daysInMonth);
            final monthLabel = DateFormat('MMM yyyy').format(selectedDate);

            Future<void> pickCustomDate() async {
              final picked = await showDatePicker(
                context: context,
                initialDate: selectedDate,
                firstDate: DateTime(2025, 1, 1),
                lastDate: _normalize(now).add(const Duration(days: 60)),
              );
              if (picked != null) {
                setDlgState(() => selectedDate = _normalize(picked));
              }
            }

            return AlertDialog(
              backgroundColor: AppTheme.surfaceColor(context),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              title: Row(
                children: [
                  const Icon(Icons.beach_access_rounded, color: AppTheme.brightOrange),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      isEditingExisting ? 'Edit Vacation Date (${member.name})' : 'Mark Vacation (${member.name})',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.bold,
                        fontSize: 15.5,
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                      ),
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
                      'Select the date the member left / goes on vacation (you can pick any past date):',
                      style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
                    ),
                    const SizedBox(height: 12),

                    // Selected date banner
                    InkWell(
                      onTap: pickCustomDate,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.brightOrange.withOpacity(0.55)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_month_rounded, color: AppTheme.brightOrange, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Vacation Start Date', style: TextStyle(fontSize: 10.5, color: AppTheme.mutedSlate)),
                                  Text(
                                    DateFormat('EEE, dd MMM yyyy').format(selectedDate),
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.edit_calendar_rounded, color: AppTheme.brightCyan, size: 18),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),

                    // Quick shortcuts + calendar button
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          label: const Text('Today', style: TextStyle(fontSize: 11)),
                          onPressed: () => setDlgState(() => selectedDate = _normalize(now)),
                        ),
                        ActionChip(
                          label: const Text('Yesterday', style: TextStyle(fontSize: 11)),
                          onPressed: () => setDlgState(() => selectedDate = _normalize(now).subtract(const Duration(days: 1))),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.date_range_rounded, size: 15, color: AppTheme.brightCyan),
                          label: const Text('Pick Past Date', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                          onPressed: pickCustomDate,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Pro-rata preview box
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.brightCyan.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.brightCyan.withOpacity(0.35)),
                      ),
                      child: Text(
                        activeDaysBeforeVacation == 0
                            ? '🍽️ $monthLabel mess used: 0 / $daysInMonth days.\nOngoing $monthLabel budget stays unchanged; next month reduces until return.'
                            : '🍽️ $monthLabel mess used: $activeDaysBeforeVacation / $daysInMonth days '
                              '(${DateFormat('MMM').format(selectedDate)} 1 – ${selectedDate.day - 1}).\n'
                              'Ongoing $monthLabel budget stays same; next month reduces until return.',
                        style: const TextStyle(fontSize: 11, color: AppTheme.brightCyan, fontWeight: FontWeight.w600, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dCtx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.brightOrange,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 17),
                  label: Text(isEditingExisting ? 'Update Date' : 'Set Vacation', style: const TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () => Navigator.pop(dCtx, selectedDate),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Opens a dialog allowing Admin to choose the member's Return Date from vacation.
  static Future<DateTime?> showReturnDateDialog(
    BuildContext context, {
    required Member member,
  }) async {
    final now = DateTime.now();
    DateTime selectedDate = _normalize(now);
    final isDark = AppTheme.isDark(context);

    return showDialog<DateTime>(
      context: context,
      builder: (dCtx) {
        return StatefulBuilder(
          builder: (context, setDlgState) {
            Future<void> pickCustomDate() async {
              final startParsed = DateTime.tryParse(member.vacationStartDate ?? '');
              final minDate = startParsed != null ? _normalize(startParsed) : DateTime(2025, 1, 1);
              final picked = await showDatePicker(
                context: context,
                initialDate: selectedDate.isBefore(minDate) ? minDate : selectedDate,
                firstDate: minDate,
                lastDate: _normalize(now).add(const Duration(days: 60)),
              );
              if (picked != null) {
                setDlgState(() => selectedDate = _normalize(picked));
              }
            }

            return AlertDialog(
              backgroundColor: AppTheme.surfaceColor(context),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
              title: Row(
                children: [
                  const Icon(Icons.flight_land_rounded, color: AppTheme.brightGreen),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Log Rejoining Date (${member.name})',
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontWeight: FontWeight.bold,
                        fontSize: 15.5,
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                      ),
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
                      member.vacationStartDate != null
                          ? 'Left on ${member.vacationStartDate}. Pick the rejoining date when ${member.name} came back (you can pick a past date):'
                          : 'Pick the rejoining date when ${member.name} came back:',
                      style: const TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
                    ),
                    const SizedBox(height: 12),
                    InkWell(
                      onTap: pickCustomDate,
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: AppTheme.brightGreen.withOpacity(0.55)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.calendar_month_rounded, color: AppTheme.brightGreen, size: 20),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Rejoining Date', style: TextStyle(fontSize: 10.5, color: AppTheme.mutedSlate)),
                                  Text(
                                    DateFormat('EEE, dd MMM yyyy').format(selectedDate),
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontWeight: FontWeight.bold,
                                      fontSize: 14,
                                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const Icon(Icons.edit_calendar_rounded, color: AppTheme.brightCyan, size: 18),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        ActionChip(
                          label: const Text('Today', style: TextStyle(fontSize: 11)),
                          onPressed: () => setDlgState(() => selectedDate = _normalize(now)),
                        ),
                        ActionChip(
                          label: const Text('Yesterday', style: TextStyle(fontSize: 11)),
                          onPressed: () => setDlgState(() => selectedDate = _normalize(now).subtract(const Duration(days: 1))),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.date_range_rounded, size: 15, color: AppTheme.brightCyan),
                          label: const Text('Pick Past Date', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                          onPressed: pickCustomDate,
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppTheme.brightGreen.withOpacity(0.1),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppTheme.brightGreen.withOpacity(0.35)),
                      ),
                      child: Text(
                        '✅ Rejoining on ${DateFormat('dd MMM yyyy').format(selectedDate)} will be logged, duties resume, and ${DateFormat('MMM yyyy').format(selectedDate)} budget includes ${member.name}.',
                        style: const TextStyle(fontSize: 11, color: AppTheme.brightGreen, fontWeight: FontWeight.w600, height: 1.35),
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dCtx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.brightGreen,
                    foregroundColor: Colors.black,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 17),
                  label: const Text('Confirm Rejoin', style: TextStyle(fontWeight: FontWeight.bold)),
                  onPressed: () => Navigator.pop(dCtx, selectedDate),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
