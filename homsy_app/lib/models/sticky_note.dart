class StickyNote {
  final String id;
  final String text;
  final int colorValue;
  final String? authorMemberId;
  final bool isHighPriority;
  final DateTime createdAt;

  StickyNote({
    required this.id,
    required this.text,
    this.colorValue = 0xFF1F1D2B,
    this.authorMemberId,
    this.isHighPriority = false,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  StickyNote copyWith({
    String? id,
    String? text,
    int? colorValue,
    String? authorMemberId,
    bool? isHighPriority,
    DateTime? createdAt,
  }) {
    return StickyNote(
      id: id ?? this.id,
      text: text ?? this.text,
      colorValue: colorValue ?? this.colorValue,
      authorMemberId: authorMemberId ?? this.authorMemberId,
      isHighPriority: isHighPriority ?? this.isHighPriority,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'text': text,
    'colorValue': colorValue,
    'authorMemberId': authorMemberId,
    'isHighPriority': isHighPriority,
    'createdAt': createdAt.toIso8601String(),
  };

  factory StickyNote.fromJson(Map<String, dynamic> json) => StickyNote(
    id: json['id'] as String,
    text: json['text'] as String,
    colorValue: json['colorValue'] as int? ?? 0xFF1F1D2B,
    authorMemberId: json['authorMemberId'] as String?,
    isHighPriority: json['isHighPriority'] as bool? ?? false,
    createdAt: json['createdAt'] != null
        ? DateTime.tryParse(json['createdAt']) ?? DateTime.now()
        : DateTime.now(),
  );
}
