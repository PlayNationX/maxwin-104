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

  /// Returns members that have a valid registered WhatsApp/contact mobile number.
  static List<Member> registeredWhatsAppMembers(List<Member> members) {
    return members.where((m) {
      final raw = (m.phoneNumber != null && m.phoneNumber!.trim().isNotEmpty)
          ? m.phoneNumber!
          : (m.aaniMobile ?? '');
      return normalizePhoneDigits(raw).length >= 7;
    }).toList();
  }

  /// Formats a broadcast message optionally personalized for [recipient].
  static String buildBroadcastMessage({
    required String rawMessage,
    Member? recipient,
    bool personalize = true,
    String? senderName,
  }) {
    final trimmed = rawMessage.trim();
    if (trimmed.isEmpty) return '';
    final prefix = (personalize && recipient != null) ? 'Hi ${recipient.name} 👋,\n\n' : '';
    final footer = (senderName != null && senderName.trim().isNotEmpty)
        ? '\n\n— Sent via MAXWIN 104 ($senderName)'
        : '\n\n— MAXWIN 104';
    return '$prefix$trimmed$footer';
  }

  /// Opens WhatsApp with a pre-filled message and NO single-recipient lock,
  /// allowing the user to select their MAXWIN 104 Group or Broadcast List to send to all at once.
  static Future<bool> openMultiBroadcastShare({
    required String message,
    BuildContext? context,
  }) async {
    return openChat(phone: null, message: message, context: context);
  }

  /// Opens a WhatsApp Broadcast Composer & Dispatcher for all registered member numbers.
  static Future<void> showCustomBroadcastSheet({
    required BuildContext context,
    required List<Member> members,
    String? senderName,
    String? initialMessage,
  }) async {
    final withPhone = registeredWhatsAppMembers(members);
    final withoutPhone = members.where((m) => !withPhone.any((p) => p.id == m.id)).toList();
    final msgCtrl = TextEditingController(text: initialMessage ?? '');
    final selectedIds = withPhone.map((m) => m.id).toSet();
    final sentIds = <String>{};
    bool personalize = false;
    bool showIndividualList = false;
    final isDark = AppTheme.isDark(context);

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setModalState) {
          final bottomInset = MediaQuery.viewInsetsOf(ctx).bottom;
          final bottomPad = MediaQuery.viewPaddingOf(ctx).bottom;
          final activeTargets = withPhone.where((m) => selectedIds.contains(m.id)).toList();

          Future<void> sendAllAtOnce() async {
            final text = msgCtrl.text.trim();
            if (text.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Please enter a message to broadcast first.'),
                  backgroundColor: AppTheme.brightRed,
                  behavior: SnackBarBehavior.floating,
                ),
              );
              return;
            }
            final formatted = buildBroadcastMessage(
              rawMessage: text,
              personalize: false,
              senderName: senderName,
            );
            await openMultiBroadcastShare(message: formatted, context: context);
          }

          Future<void> sendToMember(Member m) async {
            final text = msgCtrl.text.trim();
            if (text.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Please enter a message to broadcast first.'),
                  backgroundColor: AppTheme.brightRed,
                  behavior: SnackBarBehavior.floating,
                ),
              );
              return;
            }
            setModalState(() => sentIds.add(m.id));
            final phone = (m.phoneNumber != null && m.phoneNumber!.trim().isNotEmpty)
                ? m.phoneNumber!
                : m.aaniMobile;
            final formatted = buildBroadcastMessage(
              rawMessage: text,
              recipient: m,
              personalize: personalize,
              senderName: senderName,
            );
            await openChat(phone: phone, message: formatted, context: context);
          }

          final allNumbersText = activeTargets
              .map((m) => normalizePhoneDigits((m.phoneNumber != null && m.phoneNumber!.trim().isNotEmpty) ? m.phoneNumber! : m.aaniMobile!))
              .where((d) => d.isNotEmpty)
              .map((d) => '+$d')
              .join(', ');

          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.9),
              child: Padding(
                padding: EdgeInsets.fromLTRB(18, 16, 18, bottomInset + bottomPad + 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppTheme.neonBadge(
                          icon: Icons.campaign_rounded,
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
                                'WhatsApp Broadcast (All Members)',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15),
                              ),
                              Text(
                                '${withPhone.length} registered WhatsApp number(s)',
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
                    const SizedBox(height: 10),
                    TextField(
                      controller: msgCtrl,
                      minLines: 2,
                      maxLines: 4,
                      onChanged: (_) => setModalState(() {}),
                      style: TextStyle(fontSize: 13, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                      decoration: InputDecoration(
                        labelText: 'Broadcast Message',
                        hintText: 'Write message to broadcast to all members at once...',
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          for (final preset in [
                            ('📢 Notice', 'Important MAXWIN 104 announcement: '),
                            ('💳 Payment', 'Friendly reminder to clear this month’s pending accommodation balance via Cash / AANI.'),
                            ('🧹 Clean', 'Please remember to complete your assigned cleaning & laundry duty on time today!'),
                          ])
                            Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ActionChip(
                                label: Text(preset.$1, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                onPressed: () => setModalState(() => msgCtrl.text = preset.$2),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF25D366),
                          foregroundColor: Colors.black,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                        icon: const Icon(Icons.campaign_rounded, size: 19),
                        label: const Text(
                          'Send to All at Once (WhatsApp Group / List)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                        ),
                        onPressed: sendAllAtOnce,
                      ),
                    ),
                    const SizedBox(height: 5),
                    const Text(
                      'Opens WhatsApp with your message ready: select your flat Group or WhatsApp Broadcast List once to reach all members together.',
                      style: TextStyle(fontSize: 10.5, color: AppTheme.mutedSlate),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.brightCyan,
                              side: BorderSide(color: AppTheme.brightCyan.withOpacity(0.5)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(vertical: 7),
                            ),
                            icon: const Icon(Icons.content_copy_rounded, size: 14),
                            label: Text(
                              'Copy ${activeTargets.length} Numbers',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                            onPressed: allNumbersText.isEmpty
                                ? null
                                : () async {
                                    await Clipboard.setData(ClipboardData(text: allNumbersText));
                                    if (context.mounted) {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text('Copied ${activeTargets.length} WhatsApp numbers to clipboard!'),
                                          backgroundColor: AppTheme.brightGreen,
                                          behavior: SnackBarBehavior.floating,
                                        ),
                                      );
                                    }
                                  },
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.brightGreen,
                              side: BorderSide(color: AppTheme.brightGreen.withOpacity(0.5)),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                              padding: const EdgeInsets.symmetric(vertical: 7),
                            ),
                            icon: const Icon(Icons.copy_rounded, size: 14),
                            label: const Text(
                              'Copy Message',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                            ),
                            onPressed: () async {
                              final text = msgCtrl.text.trim();
                              if (text.isEmpty) return;
                              await Clipboard.setData(
                                ClipboardData(
                                  text: buildBroadcastMessage(
                                    rawMessage: text,
                                    personalize: false,
                                    senderName: senderName,
                                  ),
                                ),
                              );
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Broadcast message copied!'),
                                    backgroundColor: AppTheme.brightGreen,
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    InkWell(
                      borderRadius: BorderRadius.circular(8),
                      onTap: () => setModalState(() => showIndividualList = !showIndividualList),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        child: Row(
                          children: [
                            Icon(
                              showIndividualList ? Icons.expand_less_rounded : Icons.expand_more_rounded,
                              size: 18,
                              color: AppTheme.mutedSlate,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                'Direct Individual Numbers (${withPhone.length})${sentIds.isNotEmpty ? " • ${sentIds.length} sent" : ""}',
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.mutedSlate),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    if (showIndividualList) ...[
                      Row(
                        children: [
                          Checkbox(
                            value: personalize,
                            activeColor: const Color(0xFF25D366),
                            visualDensity: VisualDensity.compact,
                            onChanged: (v) => setModalState(() => personalize = v ?? false),
                          ),
                          const Expanded(
                            child: Text(
                              'Personalize with "Hi Name"',
                              style: TextStyle(fontSize: 11.5),
                            ),
                          ),
                        ],
                      ),
                      if (withPhone.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: Text(
                              'No members have a registered WhatsApp / phone number yet.',
                              style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate),
                            ),
                          ),
                        )
                      else
                        Flexible(
                          child: ListView.separated(
                            shrinkWrap: true,
                            itemCount: withPhone.length + withoutPhone.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 6),
                            itemBuilder: (_, idx) {
                              if (idx >= withPhone.length) {
                                final noPhoneMember = withoutPhone[idx - withPhone.length];
                                return Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                                  decoration: BoxDecoration(
                                    color: (isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC)).withOpacity(0.55),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    children: [
                                      MemberAvatar(member: noPhoneMember, size: 28),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          '${noPhoneMember.name} • No phone registered',
                                          style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }

                              final m = withPhone[idx];
                              final isSelected = selectedIds.contains(m.id);
                              final isSent = sentIds.contains(m.id);
                              final rawNum = (m.phoneNumber != null && m.phoneNumber!.trim().isNotEmpty)
                                  ? m.phoneNumber!
                                  : m.aaniMobile!;
                              return Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                                decoration: BoxDecoration(
                                  color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isSent ? AppTheme.brightGreen : AppTheme.borderColor(context),
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Checkbox(
                                      value: isSelected,
                                      activeColor: const Color(0xFF25D366),
                                      visualDensity: VisualDensity.compact,
                                      onChanged: (v) {
                                        setModalState(() {
                                          if (v == true) {
                                            selectedIds.add(m.id);
                                          } else {
                                            selectedIds.remove(m.id);
                                          }
                                        });
                                      },
                                    ),
                                    MemberAvatar(member: m, size: 28),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(m.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                                          Text(rawNum, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 10.5, color: AppTheme.brightCyan)),
                                        ],
                                      ),
                                    ),
                                    ElevatedButton.icon(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: isSent ? AppTheme.brightGreen : const Color(0xFF25D366),
                                        foregroundColor: Colors.black,
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        minimumSize: Size.zero,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                                      ),
                                      icon: Icon(isSent ? Icons.check_rounded : Icons.send_rounded, size: 13),
                                      label: Text(isSent ? 'Sent' : 'Send', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                                      onPressed: isSelected ? () => sendToMember(m) : null,
                                    ),
                                  ],
                                ),
                              );
                            },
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
    );
  }
}
