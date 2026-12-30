class Member {
  final String id;
  final String name;
  final String pin; // 4-digit PIN
  final String role; // 'Admin', 'Member', or 'Viewer'
  final String? photoPath; // Local image path or avatar identifier
  final int colorValue;
  final String offDay; // 'Friday' or 'Sunday'
  final int bathroomGroup; // 1 or 2 (6 members per bathroom)
  final int roomNumber; // 1, 2, or 3 (3 rooms in MAXWIN 104)
  final int kitchenOrderIndex;
  final int laundryOrderIndex;
  final int? laundryDay; // Fixed weekday (1=Mon .. 7=Sun), null falls back to order index
  final int bathroomOrderIndex; // Cleaning sequence index within bathroom group
  final int roomOrderIndex; // Cleaning sequence index within room
  final String? iban; // UAE Bank IBAN
  final String? aaniMobile; // AANI instant payment registered mobile number
  final String? phoneNumber; // WhatsApp & calling phone number
  final bool isOnVacation; // Vacation mode: temporarily removed from duties & expenses
  final String? vacationStartDate; // YYYY-MM-DD start of current/last vacation
  final String? vacationEndDate; // YYYY-MM-DD return date (null if still on vacation)
  final List<Map<String, String>> vacationHistory; // Past/closed intervals [{'start': ..., 'end': ...}]
  final double outstandingBalance; // Opening / initial outstanding balance (+ owes flat, - credit/advance)
  final String? lastUpdated; // Conflict-free merge timestamp

  const Member({
    required this.id,
    required this.name,
    this.pin = '',
    this.role = 'Member',
    this.photoPath,
    required this.colorValue,
    this.offDay = 'Friday',
    this.bathroomGroup = 1,
    this.roomNumber = 1,
    this.kitchenOrderIndex = 0,
    this.laundryOrderIndex = 0,
    this.laundryDay,
    this.bathroomOrderIndex = 0,
    this.roomOrderIndex = 0,
    this.iban,
    this.aaniMobile,
    this.phoneNumber,
    this.isOnVacation = false,
    this.vacationStartDate,
    this.vacationEndDate,
    this.vacationHistory = const [],
    this.outstandingBalance = 0.0,
    this.lastUpdated,
  });

  bool get isAdmin => role == 'Admin';
  bool get isViewer => role == 'Viewer';
  bool get participatesInDutiesAndFinances => !isViewer;
  String get displayPhone => (phoneNumber != null && phoneNumber!.isNotEmpty)
      ? phoneNumber!
      : (aaniMobile != null && aaniMobile!.isNotEmpty)
          ? aaniMobile!
          : '+971 50 123 4567';

  Member copyWith({
    String? id,
    String? name,
    String? pin,
    String? role,
    String? photoPath,
    int? colorValue,
    String? offDay,
    int? bathroomGroup,
    int? roomNumber,
    int? kitchenOrderIndex,
    int? laundryOrderIndex,
    int? laundryDay,
    bool clearLaundryDay = false,
    int? bathroomOrderIndex,
    int? roomOrderIndex,
    String? iban,
    String? aaniMobile,
    String? phoneNumber,
    bool? isOnVacation,
    String? vacationStartDate,
    bool clearVacationStartDate = false,
    String? vacationEndDate,
    bool clearVacationEndDate = false,
    List<Map<String, String>>? vacationHistory,
    double? outstandingBalance,
    String? lastUpdated,
    bool clearPhoto = false,
  }) {
    return Member(
      id: id ?? this.id,
      name: name ?? this.name,
      pin: pin ?? this.pin,
      role: role ?? this.role,
      photoPath: clearPhoto ? null : (photoPath ?? this.photoPath),
      colorValue: colorValue ?? this.colorValue,
      offDay: offDay ?? this.offDay,
      bathroomGroup: bathroomGroup ?? this.bathroomGroup,
      roomNumber: roomNumber ?? this.roomNumber,
      kitchenOrderIndex: kitchenOrderIndex ?? this.kitchenOrderIndex,
      laundryOrderIndex: laundryOrderIndex ?? this.laundryOrderIndex,
      laundryDay: clearLaundryDay ? null : (laundryDay ?? this.laundryDay),
      bathroomOrderIndex: bathroomOrderIndex ?? this.bathroomOrderIndex,
      roomOrderIndex: roomOrderIndex ?? this.roomOrderIndex,
      iban: iban ?? this.iban,
      aaniMobile: aaniMobile ?? this.aaniMobile,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      isOnVacation: isOnVacation ?? this.isOnVacation,
      vacationStartDate: clearVacationStartDate ? null : (vacationStartDate ?? this.vacationStartDate),
      vacationEndDate: clearVacationEndDate ? null : (vacationEndDate ?? this.vacationEndDate),
      vacationHistory: vacationHistory ?? this.vacationHistory,
      outstandingBalance: outstandingBalance ?? this.outstandingBalance,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'pin': pin,
    'role': role,
    'photoPath': photoPath,
    'colorValue': colorValue,
    'offDay': offDay,
    'bathroomGroup': bathroomGroup,
    'roomNumber': roomNumber,
    'kitchenOrderIndex': kitchenOrderIndex,
    'laundryOrderIndex': laundryOrderIndex,
    'laundryDay': laundryDay,
    'bathroomOrderIndex': bathroomOrderIndex,
    'roomOrderIndex': roomOrderIndex,
    'iban': iban,
    'aaniMobile': aaniMobile,
    'phoneNumber': phoneNumber,
    'isOnVacation': isOnVacation,
    if (vacationStartDate != null) 'vacationStartDate': vacationStartDate,
    if (vacationEndDate != null) 'vacationEndDate': vacationEndDate,
    if (vacationHistory.isNotEmpty) 'vacationHistory': vacationHistory,
    'outstandingBalance': outstandingBalance,
    'lastUpdated': lastUpdated,
  };

  factory Member.fromJson(Map<String, dynamic> json) {
    final List<Map<String, String>> parsedHistory = [];
    if (json['vacationHistory'] is List) {
      for (final item in (json['vacationHistory'] as List)) {
        if (item is Map) {
          final start = item['start']?.toString() ?? '';
          final end = item['end']?.toString() ?? '';
          if (start.isNotEmpty && end.isNotEmpty) {
            parsedHistory.add({'start': start, 'end': end});
          }
        }
      }
    }
    return Member(
      id: json['id'] as String,
      name: json['name'] as String,
      pin: json['pin'] as String? ?? '',
      role: json['role'] as String? ?? 'Member',
      photoPath: json['photoPath'] as String?,
      colorValue: json['colorValue'] as int? ?? 0xFF4E8D7C,
      offDay: json['offDay'] as String? ?? 'Friday',
      bathroomGroup: json['bathroomGroup'] as int? ?? 1,
      roomNumber: json['roomNumber'] as int? ?? 1,
      kitchenOrderIndex: json['kitchenOrderIndex'] as int? ?? 0,
      laundryOrderIndex: json['laundryOrderIndex'] as int? ?? 0,
      laundryDay: json['laundryDay'] as int?,
      bathroomOrderIndex: json['bathroomOrderIndex'] as int? ?? 0,
      roomOrderIndex: json['roomOrderIndex'] as int? ?? 0,
      iban: json['iban'] as String?,
      aaniMobile: json['aaniMobile'] as String?,
      phoneNumber: json['phoneNumber'] as String?,
      isOnVacation: json['isOnVacation'] as bool? ?? false,
      vacationStartDate: json['vacationStartDate'] as String?,
      vacationEndDate: json['vacationEndDate'] as String?,
      vacationHistory: parsedHistory,
      outstandingBalance: (json['outstandingBalance'] as num?)?.toDouble() ?? 0.0,
      lastUpdated: json['lastUpdated'] as String?,
    );
  }
}
