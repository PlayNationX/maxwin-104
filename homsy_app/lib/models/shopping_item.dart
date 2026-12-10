import 'package:flutter/material.dart';

class ShoppingItem {
  final String id;
  final String name;
  final String category;
  final String quantity;
  final bool isInCart; // Picked up in the store, placed in physical cart
  final bool isBought; // Completed checkout & paid
  final String? imagePath; // Asset or custom photo path
  final String? emoji;
  final double? estimatedPrice;
  final String? addedByMemberId;
  final String? addedByName;
  final DateTime createdAt;

  ShoppingItem({
    required this.id,
    required this.name,
    this.category = 'Produce',
    this.quantity = '1',
    this.isInCart = false,
    this.isBought = false,
    this.imagePath,
    this.emoji,
    this.estimatedPrice,
    this.addedByMemberId,
    this.addedByName,
    DateTime? createdAt,
  }) : createdAt = createdAt ?? DateTime.now();

  ShoppingItem copyWith({
    String? id,
    String? name,
    String? category,
    String? quantity,
    bool? isInCart,
    bool? isBought,
    String? imagePath,
    String? emoji,
    double? estimatedPrice,
    String? addedByMemberId,
    String? addedByName,
    DateTime? createdAt,
  }) {
    return ShoppingItem(
      id: id ?? this.id,
      name: name ?? this.name,
      category: category ?? this.category,
      quantity: quantity ?? this.quantity,
      isInCart: isInCart ?? this.isInCart,
      isBought: isBought ?? this.isBought,
      imagePath: imagePath ?? this.imagePath,
      emoji: emoji ?? this.emoji,
      estimatedPrice: estimatedPrice ?? this.estimatedPrice,
      addedByMemberId: addedByMemberId ?? this.addedByMemberId,
      addedByName: addedByName ?? this.addedByName,
      createdAt: createdAt ?? this.createdAt,
    );
  }

  IconData get categoryIcon {
    final lower = '$name $category'.toLowerCase();
    if (lower.contains('milk') ||
        lower.contains('cheese') ||
        lower.contains('butter') ||
        lower.contains('yoghurt') ||
        lower.contains('yogurt') ||
        lower.contains('cream') ||
        lower.contains('egg') ||
        lower.contains('mozzarella') ||
        lower.contains('feta') ||
        lower.contains('parmesan')) {
      return Icons.egg_alt_outlined;
    }
    if (lower.contains('bread') ||
        lower.contains('bakery') ||
        lower.contains('toast') ||
        lower.contains('bagel') ||
        lower.contains('croissant') ||
        lower.contains('khubz')) {
      return Icons.bakery_dining_outlined;
    }
    if (lower.contains('meat') ||
        lower.contains('beef') ||
        lower.contains('chicken') ||
        lower.contains('mutton') ||
        lower.contains('sausage') ||
        lower.contains('tuna') ||
        lower.contains('fish') ||
        lower.contains('salmon') ||
        lower.contains('shrimp')) {
      return Icons.set_meal_outlined;
    }
    if (lower.contains('pasta') ||
        lower.contains('rice') ||
        lower.contains('flour') ||
        lower.contains('oat') ||
        lower.contains('grain') ||
        lower.contains('atta') ||
        lower.contains('cereal') ||
        lower.contains('lentil') ||
        lower.contains('daal')) {
      return Icons.grass_rounded;
    }
    if (lower.contains('oil') ||
        lower.contains('vinegar') ||
        lower.contains('sauce') ||
        lower.contains('coffee') ||
        lower.contains('tea') ||
        lower.contains('juice') ||
        lower.contains('water') ||
        lower.contains('drink') ||
        lower.contains('soda')) {
      return Icons.local_drink_outlined;
    }
    if (lower.contains('soap') ||
        lower.contains('clean') ||
        lower.contains('paper') ||
        lower.contains('detergent') ||
        lower.contains('trash') ||
        lower.contains('bag') ||
        lower.contains('harpic') ||
        lower.contains('mop')) {
      return Icons.cleaning_services_outlined;
    }
    if (lower.contains('nut') ||
        lower.contains('almond') ||
        lower.contains('cashew') ||
        lower.contains('chip') ||
        lower.contains('snack') ||
        lower.contains('biscuit')) {
      return Icons.cookie_outlined;
    }
    // Default to produce (apple / fruit)
    return Icons.eco_outlined;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'quantity': quantity,
    'isInCart': isInCart,
    'isBought': isBought,
    'imagePath': imagePath,
    'emoji': emoji,
    'estimatedPrice': estimatedPrice,
    'addedByMemberId': addedByMemberId,
    'addedByName': addedByName,
    'createdAt': createdAt.toIso8601String(),
  };

  factory ShoppingItem.fromJson(Map<String, dynamic> json) => ShoppingItem(
    id: json['id'] as String,
    name: json['name'] as String,
    category: json['category'] as String? ?? 'Produce',
    quantity: json['quantity'] as String? ?? '1',
    isInCart: json['isInCart'] as bool? ?? false,
    isBought: json['isBought'] as bool? ?? false,
    imagePath: json['imagePath'] as String?,
    emoji: json['emoji'] as String?,
    estimatedPrice: (json['estimatedPrice'] as num?)?.toDouble(),
    addedByMemberId: json['addedByMemberId'] as String?,
    addedByName: json['addedByName'] as String?,
    createdAt: json['createdAt'] != null
        ? DateTime.tryParse(json['createdAt']) ?? DateTime.now()
        : DateTime.now(),
  );
}
