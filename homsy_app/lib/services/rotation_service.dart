import 'package:intl/intl.dart';
import '../models/member.dart';

class RotationDutyInfo {
  final Member? kitchenMember;
  final List<Member> laundryMembers; // Fixed jody (2 members, or 1 if odd single)
  final Member? bathroom1Member;
  final Member? bathroom2Member;
  final Member? room1Member;
  final Member? room2Member;
  final Member? room3Member;

  Member? get bathroom1Cleaner => bathroom1Member;
  Member? get bathroom2Cleaner => bathroom2Member;
  Member? get room1Cleaner => room1Member;
  Member? get room2Cleaner => room2Member;
  Member? get room3Cleaner => room3Member;

  RotationDutyInfo({
    this.kitchenMember,
    this.laundryMembers = const [],
    this.bathroom1Member,
    this.bathroom2Member,
    this.room1Member,
    this.room2Member,
    this.room3Member,
  });
}

class RotationService {
  // UTC date-only epoch reference so DST/timezone differences never shift day/week index
  static final DateTime _epoch = DateTime.utc(2026, 1, 1);
  static final DateTime _mondayEpoch = DateTime.utc(2026, 1, 5); // Monday

  static int getDayIndex(DateTime date) {
    final d = DateTime.utc(date.year, date.month, date.day);
    final diff = d.difference(_epoch).inDays;
    return diff < 0 ? 0 : diff;
  }

  /// Weekly index aligned to Monday of each week so Friday & Sunday share the exact same week
  static int getWeekIndex(DateTime date) {
    final monday = DateTime.utc(date.year, date.month, date.day).subtract(Duration(days: date.weekday - 1));
    final diff = monday.difference(_mondayEpoch).inDays;
    return (diff / 7).floor();
  }

  static int _extractNum(String id) {
    final digits = id.replaceAll(RegExp(r'[^0-9]'), '');
    return int.tryParse(digits) ?? 0;
  }

  static int _compareIds(String a, String b) {
    final numCmp = _extractNum(a).compareTo(_extractNum(b));
    return numCmp != 0 ? numCmp : a.compareTo(b);
  }

  /// Get the designated cleaner for a bathroom group for the week containing [date]
  /// Alternates between groups so one bathroom is cleaned on Friday and the other on Sunday.
  /// Skips members on vacation.
  static Member? getWeeklyBathroomCleaner(int bathroomGroup, DateTime date, List<Member> allMembers) {
    final participants = allMembers.where((m) => !m.isViewer).toList();
    var groupMembers = participants.where((m) => m.bathroomGroup == bathroomGroup && !m.isOnVacation).toList();
    if (groupMembers.isEmpty) {
      groupMembers = participants.where((m) => m.bathroomGroup == bathroomGroup).toList();
    }
    groupMembers.sort((a, b) {
      final cmp = a.bathroomOrderIndex.compareTo(b.bathroomOrderIndex);
      return cmp != 0 ? cmp : _compareIds(a.id, b.id);
    });
    if (groupMembers.isEmpty) return null;
    final weekIdx = getWeekIndex(date);
    final offset = bathroomGroup == 2 ? 3 : 0;
    return groupMembers[(weekIdx + offset) % groupMembers.length];
  }

  /// Get the designated cleaner for Room 1, 2, or 3 for the week containing [date].
  /// Rotates weekly through members assigned to that room.
  /// Skips members on vacation.
  static Member? getWeeklyRoomCleaner(int roomNumber, DateTime date, List<Member> allMembers) {
    final participants = allMembers.where((m) => !m.isViewer).toList();
    var roomMembers = participants.where((m) => m.roomNumber == roomNumber && !m.isOnVacation).toList();
    if (roomMembers.isEmpty) {
      roomMembers = participants.where((m) => m.roomNumber == roomNumber).toList();
    }
    if (roomMembers.isEmpty) return null;
    roomMembers.sort((a, b) {
      final cmp = a.roomOrderIndex.compareTo(b.roomOrderIndex);
      return cmp != 0 ? cmp : _compareIds(a.id, b.id);
    });
    final weekIdx = getWeekIndex(date);
    return roomMembers[weekIdx % roomMembers.length];
  }

  /// Returns a member's fixed weekday for Laundry (1 = Mon .. 7 = Sun).
  static int effectiveLaundryDay(Member m) {
    if (m.laundryDay != null && m.laundryDay! >= 1 && m.laundryDay! <= 7) {
      return m.laundryDay!;
    }
    return ((m.laundryOrderIndex ~/ 2) % 7) + 1;
  }

  /// Get today's or any date's assigned duties
  /// - Kitchen, Bathrooms & Rooms skip vacationing staff while preserving their order index
  /// - Laundry keeps manual fixed-day pairs intact (even on vacation) unless manually changed by Admin
  static RotationDutyInfo getDutiesForDate(DateTime date, List<Member> allMembers) {
    final dutyMembers = allMembers.where((m) => !m.isViewer).toList();
    if (dutyMembers.isEmpty) return RotationDutyInfo();

    final activeMembers = dutyMembers.where((m) => !m.isOnVacation).toList();
    final effectiveMembers = activeMembers.isNotEmpty ? activeMembers : dutyMembers;

    // 1. Kitchen Duty (1 member per day, active only; returning from vacation keeps same spot)
    final sortedKitchen = List<Member>.from(effectiveMembers)
      ..sort((a, b) {
        final cmp = a.kitchenOrderIndex.compareTo(b.kitchenOrderIndex);
        return cmp != 0 ? cmp : _compareIds(a.id, b.id);
      });

    final dayIdx = getDayIndex(date);
    final kitchenMember = sortedKitchen[dayIdx % sortedKitchen.length];

    // 2. Laundry Duty:
    // For >=13 members (e.g. 14 members across 7 fixed weekdays Mon..Sun) or whenever
    // explicit laundryDay assignments are configured, map weekday directly WITHOUT
    // automatically shifting when a member goes on vacation.
    final sortedAllLaundry = List<Member>.from(dutyMembers)
      ..sort((a, b) {
        final cmp = a.laundryOrderIndex.compareTo(b.laundryOrderIndex);
        return cmp != 0 ? cmp : _compareIds(a.id, b.id);
      });

    final useFixedWeekdayLaundry = dutyMembers.any((m) => m.laundryDay != null) || dutyMembers.length >= 13;
    List<Member> laundryList;
    if (useFixedWeekdayLaundry) {
      laundryList = sortedAllLaundry.where((m) => effectiveLaundryDay(m) == date.weekday).toList();
    } else {
      // Fallback for small test groups (<13 without explicit weekday): fixed pairs keeping vacation slots intact
      final numJodies = (sortedAllLaundry.length / 2).ceil();
      final jodyIndex = numJodies > 0 ? (dayIdx % numJodies) : 0;
      final firstIdx = jodyIndex * 2;
      final laundryMember1 = sortedAllLaundry[firstIdx];
      final laundryMember2 = (firstIdx + 1 < sortedAllLaundry.length) ? sortedAllLaundry[firstIdx + 1] : null;
      laundryList = laundryMember2 != null ? [laundryMember1, laundryMember2] : [laundryMember1];
    }

    // 3. Bathroom & Room Duties (Off-Day Cleaning: Friday or Sunday)
    final dayOfWeek = DateFormat('EEEE').format(date);
    final isFriday = dayOfWeek == 'Friday';
    final isSunday = dayOfWeek == 'Sunday';

    Member? b1Member;
    Member? b2Member;
    Member? r1Member;
    Member? r2Member;
    Member? r3Member;

    if (isFriday || isSunday) {
      final currentDayName = isFriday ? 'Friday' : 'Sunday';

      // Check Bathroom 1 weekly cleaner
      final b1Weekly = getWeeklyBathroomCleaner(1, date, allMembers);
      if (b1Weekly != null && b1Weekly.offDay == currentDayName) {
        b1Member = b1Weekly;
      }

      // Check Bathroom 2 weekly cleaner
      final b2Weekly = getWeeklyBathroomCleaner(2, date, allMembers);
      if (b2Weekly != null && b2Weekly.offDay == currentDayName) {
        b2Member = b2Weekly;
      }

      // Check 3 Rooms weekly cleaners (Weekly once on off-day: Friday or Sunday)
      final r1Weekly = getWeeklyRoomCleaner(1, date, allMembers);
      if (r1Weekly != null && r1Weekly.offDay == currentDayName) {
        r1Member = r1Weekly;
      }

      final r2Weekly = getWeeklyRoomCleaner(2, date, allMembers);
      if (r2Weekly != null && r2Weekly.offDay == currentDayName) {
        r2Member = r2Weekly;
      }

      final r3Weekly = getWeeklyRoomCleaner(3, date, allMembers);
      if (r3Weekly != null && r3Weekly.offDay == currentDayName) {
        r3Member = r3Weekly;
      }
    }

    return RotationDutyInfo(
      kitchenMember: kitchenMember,
      laundryMembers: laundryList,
      bathroom1Member: b1Member,
      bathroom2Member: b2Member,
      room1Member: r1Member,
      room2Member: r2Member,
      room3Member: r3Member,
    );
  }
}
