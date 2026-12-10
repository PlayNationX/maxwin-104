import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class ExpenseCategories {
  static const List<String> all = [
    'Grocery',
    'Cleaning & Household',
    'Internet & WiFi',
    'Gas & Cooking Cylinder',
    'Electricity & Water (DEWA)',
    'Drinking Water Supply',
    'Maintenance & Repairs',
    'Other Accommodation',
  ];

  static const Map<String, IconData> icons = {
    'Grocery': Icons.shopping_cart_rounded,
    'Cleaning & Household': Icons.cleaning_services_rounded,
    'Internet & WiFi': Icons.wifi_rounded,
    'Gas & Cooking Cylinder': Icons.local_fire_department_rounded,
    'Electricity & Water (DEWA)': Icons.bolt_rounded,
    'Drinking Water Supply': Icons.water_drop_rounded,
    'Maintenance & Repairs': Icons.build_rounded,
    'Other Accommodation': Icons.category_rounded,
  };

  static const Map<String, Color> colors = {
    'Grocery': AppTheme.emeraldGreen,
    'Cleaning & Household': AppTheme.royalBlue,
    'Internet & WiFi': AppTheme.vividPurple,
    'Gas & Cooking Cylinder': AppTheme.neonRose,
    'Electricity & Water (DEWA)': AppTheme.neonCyan,
    'Drinking Water Supply': AppTheme.brightBlue,
    'Maintenance & Repairs': AppTheme.warmAmber,
    'Other Accommodation': AppTheme.mutedSlate,
  };

  static IconData iconFor(String category) {
    return icons[normalize(category)] ?? Icons.receipt_rounded;
  }

  static Color colorFor(String category) {
    return colors[normalize(category)] ?? AppTheme.electricPurple;
  }

  static String normalize(String raw) {
    if (all.contains(raw)) return raw;
    if (raw == 'Miscellaneous') return 'Other Accommodation';
    return inferFromText(raw);
  }

  static String inferFromText(String text, {String fallback = 'Grocery'}) {
    final lower = text.toLowerCase();
    if (lower.contains('gas') || lower.contains('cylinder') || lower.contains('lpg') || lower.contains('adnoc')) {
      return 'Gas & Cooking Cylinder';
    }
    if (lower.contains('etisalat') || lower.contains('wifi') || lower.contains('internet') || lower.contains('du ') || lower.contains('elife')) {
      return 'Internet & WiFi';
    }
    if (lower.contains('dewa') || lower.contains('electric') || lower.contains('sewa') || lower.contains('fewa')) {
      return 'Electricity & Water (DEWA)';
    }
    if (lower.contains('water') || lower.contains('drinking') || lower.contains('masafi') || lower.contains('mai dubai')) {
      return 'Drinking Water Supply';
    }
    if (lower.contains('clean') || lower.contains('harpic') || lower.contains('dettol') || lower.contains('detergent') || lower.contains('scrubber') || lower.contains('sponge') || lower.contains('tissue')) {
      return 'Cleaning & Household';
    }
    if (lower.contains('repair') || lower.contains('plumber') || lower.contains('ac ') || lower.contains('maintenance') || lower.contains('fix')) {
      return 'Maintenance & Repairs';
    }
    return fallback;
  }
}
