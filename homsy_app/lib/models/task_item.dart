class TaskItem {
  final String id;
  final String title;
  final String description;
  final String? assignedMemberId;
  final String category;
  final String priority;
  final DateTime? dueDate;
  final bool isCompleted;
  final DateTime? completedAt;
  final String recurrence;

  TaskItem({
    required this.id,
    required this.title,
    this.description = '',
    this.assignedMemberId,
    this.category = 'General',
    this.priority = 'Medium',
    this.dueDate,
    this.isCompleted = false,
    this.completedAt,
    this.recurrence = 'None',
  });

  TaskItem copyWith({
    String? id,
    String? title,
    String? description,
    String? assignedMemberId,
    String? category,
    String? priority,
    DateTime? dueDate,
    bool? isCompleted,
    DateTime? completedAt,
    String? recurrence,
  }) {
    return TaskItem(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      assignedMemberId: assignedMemberId ?? this.assignedMemberId,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      dueDate: dueDate ?? this.dueDate,
      isCompleted: isCompleted ?? this.isCompleted,
      completedAt: completedAt ?? this.completedAt,
      recurrence: recurrence ?? this.recurrence,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'description': description,
    'assignedMemberId': assignedMemberId,
    'category': category,
    'priority': priority,
    'dueDate': dueDate?.toIso8601String(),
    'isCompleted': isCompleted,
    'completedAt': completedAt?.toIso8601String(),
    'recurrence': recurrence,
  };

  factory TaskItem.fromJson(Map<String, dynamic> json) => TaskItem(
    id: json['id'] as String,
    title: json['title'] as String,
    description: json['description'] as String? ?? '',
    assignedMemberId: json['assignedMemberId'] as String?,
    category: json['category'] as String? ?? 'General',
    priority: json['priority'] as String? ?? 'Medium',
    dueDate: json['dueDate'] != null ? DateTime.tryParse(json['dueDate']) : null,
    isCompleted: json['isCompleted'] as bool? ?? false,
    completedAt: json['completedAt'] != null ? DateTime.tryParse(json['completedAt']) : null,
    recurrence: json['recurrence'] as String? ?? 'None',
  );
}
