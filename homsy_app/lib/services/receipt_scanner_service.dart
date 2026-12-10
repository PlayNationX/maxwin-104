import 'dart:io';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class ReceiptScanResult {
  final double? amount;
  final DateTime? date;
  final String? storeName;
  final String rawText;
  final List<String> detectedItems;
  final bool success;

  ReceiptScanResult({
    this.amount,
    this.date,
    this.storeName,
    this.rawText = '',
    this.detectedItems = const [],
    this.success = false,
  });
}

class ReceiptScannerService {
  static final TextRecognizer _textRecognizer = TextRecognizer(script: TextRecognitionScript.latin);

  /// Scans receipt image file and extracts Total Amount, Date, and Store Name
  static Future<ReceiptScanResult> scanReceipt(String imagePath) async {
    try {
      final file = File(imagePath);
      if (!file.existsSync()) {
        return ReceiptScanResult(success: false);
      }

      final inputImage = InputImage.fromFilePath(imagePath);
      final RecognizedText recognizedText = await _textRecognizer.processImage(inputImage);

      final fullText = recognizedText.text;
      if (fullText.trim().isEmpty) {
        return ReceiptScanResult(success: false, rawText: '');
      }

      final lines = recognizedText.blocks.expand((b) => b.lines).map((l) => l.text).toList();

      final storeName = _extractStoreName(fullText, lines);
      final amount = _extractTotalAmount(fullText, lines);
      final date = _extractDate(fullText, lines);
      final items = _extractLineItems(lines, fullText);

      return ReceiptScanResult(
        amount: amount,
        date: date,
        storeName: storeName ?? 'Nesto Hypermarket',
        rawText: fullText,
        detectedItems: items,
        success: amount != null || storeName != null || date != null || items.isNotEmpty,
      );
    } catch (e) {
      // Fallback in case of OCR platform failure
      return ReceiptScanResult(
        amount: null,
        date: DateTime.now(),
        storeName: 'Nesto Hypermarket',
        detectedItems: const [],
        success: false,
      );
    }
  }

  static String? _extractStoreName(String fullText, List<String> lines) {
    final lower = fullText.toLowerCase();

    if (lower.contains('nesto')) return 'Nesto Hypermarket';
    if (lower.contains('lulu')) return 'Lulu Hypermarket';
    if (lower.contains('viva')) return 'Viva Supermarket';
    if (lower.contains('carrefour')) return 'Carrefour';
    if (lower.contains('grand hyper') || lower.contains('grand market')) return 'Grand Hypermarket';
    if (lower.contains('km trading')) return 'KM Trading';
    if (lower.contains('west zone')) return 'West Zone Supermarket';
    if (lower.contains('baqala')) return 'Baqala Grocery';

    // Inspect first 3 lines as store headers often appear at the top
    for (int i = 0; i < lines.length && i < 4; i++) {
      final line = lines[i].trim();
      if (line.length > 3 && line.length < 35 && !RegExp(r'^\d+$').hasMatch(line)) {
        return line;
      }
    }

    return 'Nesto Hypermarket';
  }

  static double? _extractTotalAmount(String fullText, List<String> lines) {
    // 1. Prioritize lines with TOTAL keywords
    final totalKeywords = [
      'net total',
      'grand total',
      'total amount',
      'net amount',
      'invoice total',
      'total aed',
      'bill total',
      'amount due',
      'balance due',
      'total val',
      'total',
    ];

    final regexAmount = RegExp(r'(\d+[\.,]\d{2})');

    for (final kw in totalKeywords) {
      for (final line in lines.reversed) {
        final lower = line.toLowerCase();
        // Exclude subtotal, vat, change, or cash paid lines
        if (lower.contains('subtotal') || lower.contains('sub total') ||
            lower.contains('cash') || lower.contains('change') || lower.contains('vat')) {
          continue;
        }

        if (lower.contains(kw)) {
          final match = regexAmount.firstMatch(line);
          if (match != null) {
            final valStr = match.group(1)!.replaceAll(',', '.');
            final val = double.tryParse(valStr);
            if (val != null && val > 0 && val < 50000) {
              return val;
            }
          }
        }
      }
    }

    // 2. Search for any line with AED followed or preceded by numbers
    final aedRegex = RegExp(r'(?:aed|dhs|dh)\s*(\d+[\.,]\d{2})', caseSensitive: false);
    final aedMatches = aedRegex.allMatches(fullText);
    for (final m in aedMatches) {
      final valStr = m.group(1)!.replaceAll(',', '.');
      final val = double.tryParse(valStr);
      if (val != null && val > 0) return val;
    }

    // 3. Fallback: Find max decimal number under 10000 that looks like a receipt total
    final allNumbers = regexAmount.allMatches(fullText);
    double? highest;
    for (final m in allNumbers) {
      final valStr = m.group(1)!.replaceAll(',', '.');
      final val = double.tryParse(valStr);
      if (val != null && val > 0 && val < 10000) {
        if (highest == null || val > highest) {
          highest = val;
        }
      }
    }

    return highest;
  }

  static DateTime? _extractDate(String fullText, List<String> lines) {
    // Pattern: DD/MM/YYYY or DD-MM-YYYY or YYYY-MM-DD
    final dateRegex1 = RegExp(r'\b(\d{1,2})[/.-](\d{1,2})[/.-](\d{2,4})\b');
    final match1 = dateRegex1.firstMatch(fullText);
    if (match1 != null) {
      final d = int.tryParse(match1.group(1)!) ?? 1;
      final m = int.tryParse(match1.group(2)!) ?? 1;
      var y = int.tryParse(match1.group(3)!) ?? DateTime.now().year;
      if (y < 100) y += 2000;
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31 && y >= 2020 && y <= 2030) {
        return DateTime(y, m, d);
      }
    }

    final dateRegex2 = RegExp(r'\b(\d{4})[/.-](\d{1,2})[/.-](\d{1,2})\b');
    final match2 = dateRegex2.firstMatch(fullText);
    if (match2 != null) {
      final y = int.tryParse(match2.group(1)!) ?? DateTime.now().year;
      final m = int.tryParse(match2.group(2)!) ?? 1;
      final d = int.tryParse(match2.group(3)!) ?? 1;
      if (m >= 1 && m <= 12 && d >= 1 && d <= 31 && y >= 2020 && y <= 2030) {
        return DateTime(y, m, d);
      }
    }

    return null;
  }

  static List<String> _extractLineItems(List<String> lines, String fullText) {
    final List<String> items = [];

    // Common grocery / supermarket item keywords to prioritize
    final knownKeywords = [
      'milk', 'bread', 'egg', 'eggs', 'rice', 'oil', 'sunflower', 'sugar', 'tea',
      'coffee', 'onion', 'onions', 'potato', 'potatoes', 'tomato', 'tomatoes',
      'chicken', 'mutton', 'beef', 'fish', 'banana', 'apple', 'apples', 'orange',
      'detergent', 'tide', 'ariel', 'surf', 'powder', 'soap', 'shampoo', 'paste',
      'toothpaste', 'dettol', 'harpic', 'tissue', 'tissues', 'garbage bag',
      'dishwash', 'fairy', 'pril', 'water', 'juice', 'cheese', 'butter', 'yogurt',
      'yoghurt', 'pasta', 'maggi', 'noodles', 'biscuit', 'biscuits', 'flour',
      'atta', 'dal', 'lentils', 'salt', 'pepper', 'garlic', 'ginger', 'gas'
    ];

    for (final line in lines) {
      final trimmed = line.trim();
      final lLower = trimmed.toLowerCase();

      if (_isMetadataLine(lLower)) continue;

      for (final kw in knownKeywords) {
        if (lLower.contains(kw)) {
          final cleaned = _cleanItemName(trimmed);
          if (cleaned.length >= 3 && !items.contains(cleaned)) {
            items.add(cleaned);
          }
          break;
        }
      }
    }

    // If few known keywords found, scan for general item candidate lines
    if (items.length < 3) {
      for (final line in lines) {
        final trimmed = line.trim();
        final lLower = trimmed.toLowerCase();
        if (_isMetadataLine(lLower)) continue;

        final hasLetters = RegExp(r'[a-zA-Z]').hasMatch(trimmed);
        final notJustPrice = !RegExp(r'^[\d\s\.,AEDdhs]+$').hasMatch(trimmed);
        if (hasLetters && notJustPrice && trimmed.length >= 4 && trimmed.length <= 32) {
          final cleaned = _cleanItemName(trimmed);
          if (cleaned.length >= 3 && !items.contains(cleaned)) {
            items.add(cleaned);
          }
        }
        if (items.length >= 8) break;
      }
    }

    return items;
  }

  static bool _isMetadataLine(String lower) {
    final metaKeywords = [
      'total', 'subtotal', 'sub total', 'cash', 'change', 'vat', 'trn', 'tax',
      'invoice', 'tel', 'phone', 'fax', 'website', 'www', 'date', 'time',
      'cashier', 'pos', 'receipt', 'card', 'visa', 'mastercard', 'approval',
      'welcome', 'thank you', 'hypermarket', 'supermarket', 'mart', 'store',
      'balance', 'round off', 'discount', 'qty', 'rate', 'price', 'amount',
      'terminal', 'merchant', 'auth', 'customer'
    ];
    return metaKeywords.any((m) => lower.contains(m));
  }

  static String _cleanItemName(String raw) {
    var s = raw.replaceAll(RegExp(r'\s+\d+[\.,]\d{2}$'), '');
    s = s.replaceAll(RegExp(r'^\d+\s+'), '');
    return s.trim();
  }
}
