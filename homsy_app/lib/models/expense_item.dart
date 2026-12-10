class ExpenseItem {
  final String id;
  final String title;
  final double amount;
  final String paymentMethod; // 'Company Credit Card' or 'Member Cash/Card'
  final String paidByMemberId; // member ID, or 'company'
  final List<String> splitMemberIds;
  final String category; // 'Grocery', 'Cleaning & Household', 'Internet & WiFi', 'Gas & Cooking Cylinder', 'Electricity & Water (DEWA)', 'Drinking Water Supply', 'Maintenance & Repairs', 'Other Accommodation'
  final DateTime date;
  final bool isSettled;
  final String monthKey; // e.g. '2026-11'
  final String? receiptPath;
  final String? notes;
  final String? ocrText;

  ExpenseItem({
    required this.id,
    required this.title,
    required this.amount,
    this.paymentMethod = 'Company Credit Card',
    required this.paidByMemberId,
    required this.splitMemberIds,
    this.category = 'Grocery',
    DateTime? date,
    this.isSettled = false,
    String? monthKey,
    this.receiptPath,
    this.notes,
    this.ocrText,
  })  : date = date ?? DateTime.now(),
        monthKey = monthKey ??
            '${(date ?? DateTime.now()).year}-${(date ?? DateTime.now()).month.toString().padLeft(2, '0')}';

  bool get isCompanyCard => paymentMethod == 'Company Credit Card';

  ExpenseItem copyWith({
    String? id,
    String? title,
    double? amount,
    String? paymentMethod,
    String? paidByMemberId,
    List<String>? splitMemberIds,
    String? category,
    DateTime? date,
    bool? isSettled,
    String? monthKey,
    String? receiptPath,
    String? notes,
    String? ocrText,
  }) {
    return ExpenseItem(
      id: id ?? this.id,
      title: title ?? this.title,
      amount: amount ?? this.amount,
      paymentMethod: paymentMethod ?? this.paymentMethod,
      paidByMemberId: paidByMemberId ?? this.paidByMemberId,
      splitMemberIds: splitMemberIds ?? this.splitMemberIds,
      category: category ?? this.category,
      date: date ?? this.date,
      isSettled: isSettled ?? this.isSettled,
      monthKey: monthKey ?? this.monthKey,
      receiptPath: receiptPath ?? this.receiptPath,
      notes: notes ?? this.notes,
      ocrText: ocrText ?? this.ocrText,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'amount': amount,
    'paymentMethod': paymentMethod,
    'paidByMemberId': paidByMemberId,
    'splitMemberIds': splitMemberIds,
    'category': category,
    'date': date.toIso8601String(),
    'isSettled': isSettled,
    'monthKey': monthKey,
    'receiptPath': receiptPath,
    'notes': notes,
    'ocrText': ocrText,
  };

  factory ExpenseItem.fromJson(Map<String, dynamic> json) {
    final parsedDate = json['date'] != null
        ? DateTime.tryParse(json['date']) ?? DateTime.now()
        : DateTime.now();

    return ExpenseItem(
      id: json['id'] as String,
      title: json['title'] as String,
      amount: (json['amount'] as num).toDouble(),
      paymentMethod: json['paymentMethod'] as String? ?? 'Company Credit Card',
      paidByMemberId: json['paidByMemberId'] as String? ?? 'company',
      splitMemberIds: (json['splitMemberIds'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          [],
      category: json['category'] as String? ?? 'Grocery',
      date: parsedDate,
      isSettled: json['isSettled'] as bool? ?? false,
      monthKey: json['monthKey'] as String? ??
          '${parsedDate.year}-${parsedDate.month.toString().padLeft(2, '0')}',
      receiptPath: json['receiptPath'] as String?,
      notes: json['notes'] as String?,
      ocrText: json['ocrText'] as String?,
    );
  }
}
