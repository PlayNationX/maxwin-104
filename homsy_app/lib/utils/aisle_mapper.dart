import 'package:flutter/material.dart';
import '../models/shopping_item.dart';
import '../theme/app_theme.dart';

class AisleMapper {
  static const List<String> aisleOrder = [
    '🥬 Produce (Fruits & Veg)',
    '🥩 Meat, Fish & Poultry',
    '🥛 Dairy, Eggs & Bakery',
    '🍚 Pantry, Rice & Spices',
    '🥤 Drinks & Water',
    '🧹 Household & Cleaning',
    '🛒 General Aisle',
  ];

  static String aisleForItem(ShoppingItem item) {
    final cat = item.category.trim().toLowerCase();
    final name = item.name.trim().toLowerCase();

    if (cat.contains('fruit') ||
        cat.contains('vegetable') ||
        name.contains('tomato') ||
        name.contains('onion') ||
        name.contains('potato') ||
        name.contains('banana') ||
        name.contains('apple') ||
        name.contains('lemon') ||
        name.contains('chilli') ||
        name.contains('garlic') ||
        name.contains('ginger')) {
      return '🥬 Produce (Fruits & Veg)';
    }

    if (cat.contains('meat') ||
        cat.contains('fish') ||
        name.contains('chicken') ||
        name.contains('mutton') ||
        name.contains('beef') ||
        name.contains('fish') ||
        name.contains('prawn')) {
      return '🥩 Meat, Fish & Poultry';
    }

    if (cat.contains('dairy') ||
        cat.contains('bakery') ||
        cat.contains('pastry') ||
        name.contains('milk') ||
        name.contains('egg') ||
        name.contains('curd') ||
        name.contains('yogurt') ||
        name.contains('bread') ||
        name.contains('butter') ||
        name.contains('cheese') ||
        name.contains('parotta')) {
      return '🥛 Dairy, Eggs & Bakery';
    }

    if (cat.contains('drink') ||
        cat.contains('water') ||
        cat.contains('beverage') ||
        name.contains('water') ||
        name.contains('juice') ||
        name.contains('tea') ||
        name.contains('coffee') ||
        name.contains('soda')) {
      return '🥤 Drinks & Water';
    }

    if (cat.contains('clean') ||
        cat.contains('household') ||
        name.contains('dettol') ||
        name.contains('soap') ||
        name.contains('detergent') ||
        name.contains('tissue') ||
        name.contains('bleach') ||
        name.contains('harpic') ||
        name.contains('liquid') ||
        name.contains('trash') ||
        name.contains('sponge')) {
      return '🧹 Household & Cleaning';
    }

    if (cat.contains('pantry') ||
        cat.contains('spice') ||
        cat.contains('nut') ||
        cat.contains('snack') ||
        cat.contains('grocery') ||
        name.contains('rice') ||
        name.contains('oil') ||
        name.contains('sugar') ||
        name.contains('salt') ||
        name.contains('flour') ||
        name.contains('atta') ||
        name.contains('masala') ||
        name.contains('dal')) {
      return '🍚 Pantry, Rice & Spices';
    }

    return '🛒 General Aisle';
  }

  static int orderIndexOf(String aisle) {
    final idx = aisleOrder.indexOf(aisle);
    return idx == -1 ? aisleOrder.length - 1 : idx;
  }

  static Color colorForAisle(String aisle) {
    switch (aisle) {
      case '🥬 Produce (Fruits & Veg)':
        return AppTheme.brightGreen;
      case '🥩 Meat, Fish & Poultry':
        return AppTheme.neonRose;
      case '🥛 Dairy, Eggs & Bakery':
        return AppTheme.brightCyan;
      case '🍚 Pantry, Rice & Spices':
        return AppTheme.warmAmber;
      case '🥤 Drinks & Water':
        return AppTheme.brightBlue;
      case '🧹 Household & Cleaning':
        return AppTheme.electricPurple;
      default:
        return AppTheme.mutedSlate;
    }
  }
}
