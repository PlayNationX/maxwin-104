class ChoreLog {
  final String id;
  final String dutyName;
  final String memberName;
  final String dateStr;
  final DateTime timestamp;
  final bool isCovered;
  final String? coveredByName;

  const ChoreLog({
    required this.id,
    required this.dutyName,
    required this.memberName,
    required this.dateStr,
    required this.timestamp,
    this.isCovered = false,
    this.coveredByName,
  });

  Map<String, dynamic> toJson() => {
    'id': id,
    'dutyName': dutyName,
    'memberName': memberName,
    'dateStr': dateStr,
    'timestamp': timestamp.toIso8601String(),
    'isCovered': isCovered,
    'coveredByName': coveredByName,
  };

  factory ChoreLog.fromJson(Map<String, dynamic> json) => ChoreLog(
    id: json['id'] as String? ?? '',
    dutyName: json['dutyName'] as String? ?? '',
    memberName: json['memberName'] as String? ?? '',
    dateStr: json['dateStr'] as String? ?? '',
    timestamp: json['timestamp'] != null ? DateTime.parse(json['timestamp'] as String) : DateTime.now(),
    isCovered: json['isCovered'] as bool? ?? false,
    coveredByName: json['coveredByName'] as String?,
  );
}

class DutySwap {
  final String id;
  final String type; // 'Kitchen', 'Laundry', 'Bathroom'
  final String fromMemberId;
  final String toMemberId;
  final String fromMemberName;
  final String toMemberName;
  final String dateStr;
  final String status; // 'pending', 'accepted', 'rejected'

  const DutySwap({
    required this.id,
    required this.type,
    required this.fromMemberId,
    required this.toMemberId,
    required this.fromMemberName,
    required this.toMemberName,
    required this.dateStr,
    this.status = 'pending',
  });

  DutySwap copyWith({String? status}) => DutySwap(
    id: id,
    type: type,
    fromMemberId: fromMemberId,
    toMemberId: toMemberId,
    fromMemberName: fromMemberName,
    toMemberName: toMemberName,
    dateStr: dateStr,
    status: status ?? this.status,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type,
    'fromMemberId': fromMemberId,
    'toMemberId': toMemberId,
    'fromMemberName': fromMemberName,
    'toMemberName': toMemberName,
    'dateStr': dateStr,
    'status': status,
  };

  factory DutySwap.fromJson(Map<String, dynamic> json) => DutySwap(
    id: json['id'] as String? ?? '',
    type: json['type'] as String? ?? '',
    fromMemberId: json['fromMemberId'] as String? ?? '',
    toMemberId: json['toMemberId'] as String? ?? '',
    fromMemberName: json['fromMemberName'] as String? ?? '',
    toMemberName: json['toMemberName'] as String? ?? '',
    dateStr: json['dateStr'] as String? ?? '',
    status: json['status'] as String? ?? 'pending',
  );
}
