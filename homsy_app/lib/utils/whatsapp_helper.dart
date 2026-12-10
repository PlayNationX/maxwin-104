import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/member.dart';
import '../services/rotation_service.dart';
import '../theme/app_theme.dart';
import '../widgets/member_avatar.dart';

class WhatsAppHelper {
  /// Normalizes a UAE/international phone string to digits-only for wa.me links.
  static String normalizePhoneDigits(String rawPhone) {
    var digits = rawPhone.replaceAll(RegExp(r'[^0-9]'), '');
    if (digits.startsWith('00')) {
      digits = digits.substring(2);
    } else if (digits.startsWith('0') && digits.length == 10) {
      digits = '971${digits.substring(1)}';
    } else if (digits.length == 9 && digits.startsWith('5')) {
      digits = '971$digits';
    }
    return digits;
  }

  /// Reliably opens WhatsApp on Android, iOS, and Web using externalApplication mode,
  /// trying native `whatsapp://` first on mobile then `https://api.whatsapp.com/send` / `https://wa.me/`.
  static Future<bool> openChat({
    String? phone,
    required String message,
    BuildContext? context,
  }) async {
    final encoded = Uri.encodeComponent(message);
    final digits = (phone != null && phone.trim().isNotEmpty)
        ? normalizePhoneDigits(phone)
        : '';

    final List<Uri> candidates = [];
    if (digits.isNotEmpty) {
      if (!kIsWeb) {
        candidates.add(Uri.parse('whatsapp://send?phone=$digits&text=$encoded'));
      }
      candidates.add(Uri.parse('https://wa.me/$digits?text=$encoded'));
      candidates.add(Uri.parse('https://api.whatsapp.com/send?phone=$digits&text=$encoded'));
    } else {
      if (!kIsWeb) {
        candidates.add(Uri.parse('whatsapp://send?text=$encoded'));
      }
      candidates.add(Uri.parse('https://api.whatsapp.com/send?text=$encoded'));
      candidates.add(Uri.parse('https://wa.me/?text=$encoded'));
    }

    await Clipboard.setData(ClipboardData(text: message));

    for (final uri in candidates) {
      try {
        final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
        if (launched) return true;
      } catch (_) {}
    }

    if (context != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('📋 Message copied to clipboard (WhatsApp app link unavailable on this device).'),
          backgroundColor: AppTheme.brightOrange,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    return false;
  }

  static String buildMemberChoreMessage({
    required Member member,
    required String dutyTitle,
    required DateTime date,
  }) {
    final dateStr = DateFormat('EEEE, dd MMM').format(date);
    return 'Hi ${member.name} 👋,\n\n'
        '🧹 *MAXWIN 104 Duty Reminder ($dateStr)*\n'
        'You are assigned to: *$dutyTitle*\n\n'
        'Please tick Done in the MAXWIN 104 app after completing. Thank you!';
  }

  static List<({Member member, String dutyTitle})> buildDailyTargetedAssignments({
    required RotationDutyInfo duties,
    required DateTime date,
  }) {
    final List<({Member member, String dutyTitle})> out = [];
    final isFriOrSun = date.weekday == DateTime.friday || date.weekday == DateTime.sunday;
    if (duties.kitchenMember != null) {
      out.add((member: duties.kitchenMember!, dutyTitle: '🍳 Kitchen Cleaning (Today)'));
    }
    for (final m in duties.laundryMembers) {
      out.add((member: m, dutyTitle: '🧺 Uniform Laundry (Today)'));
    }
    if (isFriOrSun) {
      if (duties.bathroom1Cleaner != null) {
        out.add((member: duties.bathroom1Cleaner!, dutyTitle: '🚿 Bathroom 1 Deep-Clean'));
      }
      if (duties.bathroom2Cleaner != null) {
        out.add((member: duties.bathroom2Cleaner!, dutyTitle: '🚿 Bathroom 2 Deep-Clean'));
      }
      if (duties.room1Cleaner != null) {
        out.add((member: duties.room1Cleaner!, dutyTitle: '🛏️ Room 1 Weekly Clean'));
      }
      if (duties.room2Cleaner != null) {
        out.add((member: duties.room2Cleaner!, dutyTitle: '🛏️ Room 2 Weekly Clean'));
      }
      if (duties.room3Cleaner != null) {
        out.add((member: duties.room3Cleaner!, dutyTitle: '🛏️ Room 3 Weekly Clean'));
      }
    }
    return out;
  }

  /// Opens a targeted WhatsApp dispatcher sheet listing every assigned member
  /// for [date] with 1-tap automatic pre-filled direct WhatsApp message send.
  static Future<void> showTargetedDutyDispatcher({
    required BuildContext context,
    required List<Member> members,
    required DateTime date,
  }) async {
    final duties = RotationService.getDutiesForDate(date, members);
    final assignments = buildDailyTargetedAssignments(duties: duties, date: date);
    final sentIndices = <int>{};
    final isDark = AppTheme.isDark(context);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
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
                        AppTheme.neonBadge(
                          icon: Icons.chat_rounded,
                          color: const Color(0xFF25D366),
                          size: 38,
                          iconSize: 20,
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'WhatsApp Cleaning & Laundry Pings',
                                style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                              Text(
                                '${DateFormat("EEE, dd MMM").format(date)} • ${assignments.length} assigned turns',
                                style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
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
                    const SizedBox(height: 12),
                    if (assignments.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text('No assigned members found for this date.', style: TextStyle(color: AppTheme.mutedSlate)),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: assignments.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 8),
                          itemBuilder: (_, idx) {
                            final item = assignments[idx];
                            final isSent = sentIndices.contains(idx);
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isSent
                                      ? AppTheme.brightGreen
                                      : AppTheme.borderColor(context),
                                ),
                              ),
                              child: Row(
                                children: [
                                  MemberAvatar(member: item.member, size: 32),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          item.member.name,
                                          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                                        ),
                                        Text(
                                          '${item.dutyTitle} • ${item.member.displayPhone}',
                                          style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                        ),
                                      ],
                                    ),
                                  ),
                                  ElevatedButton.icon(
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: isSent ? AppTheme.brightGreen : const Color(0xFF25D366),
                                      foregroundColor: Colors.white,
                                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                      minimumSize: Size.zero,
                                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                    ),
                                    icon: Icon(isSent ? Icons.check_rounded : Icons.send_rounded, size: 14),
                                    label: Text(isSent ? 'Sent' : 'Send', style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold)),
                                    onPressed: () async {
                                      setModalState(() => sentIndices.add(idx));
                                      final msg = buildMemberChoreMessage(
                                        member: item.member,
                                        dutyTitle: item.dutyTitle,
                                        date: date,
                                      );
                                      await openChat(
                                        phone: item.member.phoneNumber,
                                        message: msg,
                                        context: context,
                                      );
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
}
