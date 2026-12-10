class CatalogueItem {
  final String id;
  final String name;
  final String? malayalamName; // Malayalam translation (e.g. "തക്കാളി", "സവാള")
  final String category; // 'Fruits', 'Vegetables', 'Bakery & Pastry', 'Dairy & Eggs', 'Meat & Fish', 'Nuts & Snacks', 'Pantry & Spices', 'Drinks', 'Cleaning & Household'
  final String? assetPath;
  final String? customImagePath;
  final String? emoji;
  final int orderIndex; // Custom display order set by Admin
  final String? lastUpdated; // Conflict-free merge timestamp

  const CatalogueItem({
    required this.id,
    required this.name,
    this.malayalamName,
    required this.category,
    this.assetPath,
    this.customImagePath,
    this.emoji,
    this.orderIndex = 0,
    this.lastUpdated,
  });

  CatalogueItem copyWith({
    String? id,
    String? name,
    String? malayalamName,
    String? category,
    String? assetPath,
    String? customImagePath,
    String? emoji,
    int? orderIndex,
    String? lastUpdated,
  }) {
    return CatalogueItem(
      id: id ?? this.id,
      name: name ?? this.name,
      malayalamName: malayalamName ?? this.malayalamName,
      category: category ?? this.category,
      assetPath: assetPath ?? this.assetPath,
      customImagePath: customImagePath ?? this.customImagePath,
      emoji: emoji ?? this.emoji,
      orderIndex: orderIndex ?? this.orderIndex,
      lastUpdated: lastUpdated ?? this.lastUpdated,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'malayalamName': malayalamName,
    'category': category,
    'assetPath': assetPath,
    'customImagePath': customImagePath,
    'emoji': emoji,
    'orderIndex': orderIndex,
    'lastUpdated': lastUpdated,
  };

  factory CatalogueItem.fromJson(Map<String, dynamic> json) => CatalogueItem(
    id: json['id'] as String,
    name: json['name'] as String,
    malayalamName: json['malayalamName'] as String?,
    category: json['category'] as String? ?? 'Fruits',
    assetPath: json['assetPath'] as String?,
    customImagePath: json['customImagePath'] as String?,
    emoji: json['emoji'] as String?,
    orderIndex: json['orderIndex'] as int? ?? 0,
    lastUpdated: json['lastUpdated'] as String?,
  );
}
