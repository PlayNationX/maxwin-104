import 'dart:convert';
import 'dart:io' as io;
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/member.dart';
import '../models/company_settings.dart';
import '../models/task_item.dart';
import '../models/shopping_item.dart';
import '../models/sticky_note.dart';
import '../models/expense_item.dart';
import '../models/catalogue_item.dart';
import '../models/chore_item.dart';
import '../utils/malayalam_dictionary.dart';
import '../utils/image_optimizer.dart';
import '../utils/bundled_catalogue_assets.dart';
import 'audio_service.dart';

class StorageService extends ChangeNotifier {
  static const String _keySettings = 'maxwin_company_settings';
  static const String _keyMembers = 'maxwin_members';
  static const String _keyLoggedInMemberId = 'maxwin_logged_in_member_id';
  static const String _keyTasks = 'maxwin_tasks';
  static const String _keyShopping = 'maxwin_shopping';
  static const String _keyRecentlyUsed = 'maxwin_recently_used_shopping';
  static const String _keyStickyNotes = 'maxwin_sticky_notes';
  static const String _keyExpenses = 'maxwin_expenses';
  static const String _keyThemeMode = 'maxwin_theme_mode';
  static const String _keyOverspendPayments = 'maxwin_overspend_payments_';
  static const String _keyCatalogue = 'maxwin_catalogue_items';
  static const String _keyLastGasPurchaseDate = 'maxwin_last_gas_purchase_date';
  static const String _keyGasLifespanDays = 'maxwin_gas_lifespan_days';
  static const String _keyChoreDone = 'maxwin_chore_done_';
  static const String _keyChoreLogs = 'maxwin_chore_logs';
  static const String _keyDutySwaps = 'maxwin_duty_swaps';
  static const String _keyDutyCoverages = 'maxwin_duty_coverages_';
  static const String _keyForwardedBalances = 'maxwin_forwarded_balances_';
  static const String _keyCustomPayments = 'maxwin_custom_payments_';
  static const String _keyArchivedSettlements = 'maxwin_archived_settlements';
  static const String _keyLocalSnapshotBackup = 'maxwin_local_snapshot_backup';
  static const String _keyLocalSnapshotTime = 'maxwin_local_snapshot_time';
  static const String _keyExtraBudgets = 'maxwin_extra_budgets';
  static const String _keyUploadedImgHashes = 'maxwin_uploaded_img_hashes';
  static const String _keyMemberPaymentHistory = 'maxwin_member_payment_history';
  static const String _keyDeletedPaymentIds = 'maxwin_deleted_payment_ids';
  static const String _keyOpeningClearedMembers = 'maxwin_opening_cleared_members';
  static const String _keyTrashItems = 'maxwin_soft_deleted_trash';
  static const String _keyWeeklyStaples = 'maxwin_weekly_staples';
  static const String _keyOverspendPaymentTimes = 'maxwin_overspend_payment_times';
  static const String _keyCustomPaymentTimes = 'maxwin_custom_payment_times';
  static const String _keyForwardedBalanceTimes = 'maxwin_forwarded_balance_times';
  static const String _keyDeletedArchivedSettlementTimes = 'maxwin_deleted_archived_settlement_times';
  static const String _keyDeletedExtraBudgetIds = 'maxwin_deleted_extra_budget_ids';

  final SharedPreferences _prefs;
  List<CatalogueItem>? _cachedCatalogue;

  StorageService(this._prefs);

  static Future<StorageService> init() async {
    final prefs = await SharedPreferences.getInstance();
    final service = StorageService(prefs);
    await service._seedMaxwinDataIfEmpty();
    final s = service.getSettings();
    AudioService().setSoundEnabled(s.soundChimeTone != 'Mute');
    return service;
  }

  Future<void> _seedMaxwinDataIfEmpty() async {
    // 1. Company Settings (Keep lastUpdated: null on factory defaults so a fresh install NEVER overwrites cloud settings!)
    if (!_prefs.containsKey(_keySettings)) {
      const defaultSettings = CompanySettings(
        companyName: 'MAXWIN 104',
        accommodationName: 'MAXWIN 104 Staff Accommodation',
        allowancePerMember: 250.0,
        currency: 'AED',
        totalBathrooms: 2,
        membersPerBathroom: 6,
        laundryMembersPerDay: 2,
        lastUpdated: null,
      );
      await saveSettingsSilently(defaultSettings);
    }

    // 2. Members (Clean initial state - pulls real flatmate data directly from cloud on first launch)
    if (!_prefs.containsKey(_keyMembers)) {
      await saveMembers([]);
    }

    // 3. Shopping List (Clean empty list by default - no fake/demo items)
    if (!_prefs.containsKey(_keyShopping)) {
      await saveShopping([]);
    } else {
      // Purge legacy demo shopping items (s1 through s10)
      final existingShopping = getShopping();
      final cleanShopping = existingShopping.where((s) {
        if (s.id.startsWith('s')) {
          final num = int.tryParse(s.id.substring(1));
          if (num != null && num <= 10) return false;
        }
        return true;
      }).toList();
      if (cleanShopping.length != existingShopping.length) {
        await saveShopping(cleanShopping);
      }
    }

    // 4. Recently used
    if (!_prefs.containsKey(_keyRecentlyUsed)) {
      final defaultRecent = ['Yoghurt', 'Coffee', 'Tomatoes', 'Bread', 'Tea', 'Milk', 'Eggs', 'Potatoes'];
      await saveRecentlyUsed(defaultRecent);
    }

    // 5. Sticky Notes / Bulletin Board (Clean empty list by default - pulls real notes from cloud)
    if (!_prefs.containsKey(_keyStickyNotes)) {
      await saveStickyNotes([]);
    } else {
      // Purge legacy demo sticky notes & store tombstones permanently
      final existingNotes = getStickyNotes();
      final cleanNotes = existingNotes.where((n) {
        if (n.id == 'sn1' || n.id == 'sn2' || n.id == 'n1' || n.id == 'n2' || n.id == 'note1' || n.id == 'note2') {
          addDeletedStickyNoteId(n.id);
          return false;
        }
        final lower = n.text.toLowerCase();
        if (lower.contains('ac filter') ||
            lower.contains('welcome to maxwin') ||
            lower.contains('demo notice') ||
            lower.contains('plumbing inspection') ||
            lower.contains('cleaning duty rotation')) {
          addDeletedStickyNoteId(n.id);
          return false;
        }
        return true;
      }).toList();
      if (cleanNotes.length != existingNotes.length) {
        await saveStickyNotes(cleanNotes);
      }
    }

    // 6. Initial Expenses (Clean empty list by default - no fake/demo items)
    if (!_prefs.containsKey(_keyExpenses)) {
      await saveExpenses([]);
    } else {
      // Purge legacy demo expenses (e1, e2, e3, e4)
      final existingExpenses = getExpenses();
      final cleanExpenses = existingExpenses.where((e) {
        if (e.id == 'e1' || e.id == 'e2' || e.id == 'e3' || e.id == 'e4') return false;
        if (e.title.contains('Lulu Hypermarket') || e.title.contains('Emergency Plumbing Tap Repair')) return false;
        return true;
      }).toList();
      if (cleanExpenses.length != existingExpenses.length) {
        await saveExpenses(cleanExpenses);
      }
    }

    // 7. Catalogue Items
    if (!_prefs.containsKey(_keyCatalogue)) {
      await _seedDefaultCatalogue();
    }
  }

  Future<void> _seedDefaultCatalogue() async {
    final defaultCatalogue = [
      // 🍎 Fruits (Extracted matching screenshot)
      const CatalogueItem(id: 'c_apple', name: 'Apple', category: 'Fruits', assetPath: 'assets/catalogue/apple.png', emoji: '🍎'),
      const CatalogueItem(id: 'c_apricot', name: 'Apricot', category: 'Fruits', assetPath: 'assets/catalogue/apricot.png', emoji: '🍑'),
      const CatalogueItem(id: 'c_asian_pear', name: 'Asian Pear', category: 'Fruits', assetPath: 'assets/catalogue/asian_pear.png', emoji: '🍐'),
      const CatalogueItem(id: 'c_avocado', name: 'Avocado', category: 'Fruits', assetPath: 'assets/catalogue/avocado.png', emoji: '🥑'),
      const CatalogueItem(id: 'c_banana', name: 'Banana', category: 'Fruits', assetPath: 'assets/catalogue/banana.png', emoji: '🍌'),
      const CatalogueItem(id: 'c_black_grape', name: 'Black Grape', category: 'Fruits', assetPath: 'assets/catalogue/black_grape.png', emoji: '🍇'),
      const CatalogueItem(id: 'c_blackberry', name: 'Blackberry', category: 'Fruits', assetPath: 'assets/catalogue/blackberry.png', emoji: '🫐'),
      const CatalogueItem(id: 'c_blood_orange', name: 'Blood Orange', category: 'Fruits', assetPath: 'assets/catalogue/blood_orange.png', emoji: '🍊'),
      const CatalogueItem(id: 'c_blueberry', name: 'Blueberry', category: 'Fruits', assetPath: 'assets/catalogue/blueberry.png', emoji: '🫐'),
      const CatalogueItem(id: 'c_cantaloupe', name: 'Cantaloupe', category: 'Fruits', assetPath: 'assets/catalogue/cantaloupe.png', emoji: '🍈'),
      const CatalogueItem(id: 'c_cherry', name: 'Cherry', category: 'Fruits', assetPath: 'assets/catalogue/cherry.png', emoji: '🍒'),
      const CatalogueItem(id: 'c_clementine', name: 'Clementine', category: 'Fruits', assetPath: 'assets/catalogue/clementine.png', emoji: '🍊'),
      const CatalogueItem(id: 'c_coconut', name: 'Coconut', category: 'Fruits', assetPath: 'assets/catalogue/coconut.png', emoji: '🥥'),
      const CatalogueItem(id: 'c_cranberry', name: 'Cranberry', category: 'Fruits', assetPath: 'assets/catalogue/cranberry.png', emoji: '🍒'),
      const CatalogueItem(id: 'c_date', name: 'Date', category: 'Fruits', assetPath: 'assets/catalogue/date.png', emoji: '🌴'),
      const CatalogueItem(id: 'c_dragon_fruit', name: 'Dragon Fruit', category: 'Fruits', assetPath: 'assets/catalogue/dragon_fruit.png', emoji: '🐉'),
      const CatalogueItem(id: 'c_fig', name: 'Fig', category: 'Fruits', assetPath: 'assets/catalogue/fig.png', emoji: '🫐'),
      const CatalogueItem(id: 'c_gala_apple', name: 'Gala Apple', category: 'Fruits', assetPath: 'assets/catalogue/gala_apple.png', emoji: '🍎'),
      const CatalogueItem(id: 'c_gooseberry', name: 'Gooseberry', category: 'Fruits', assetPath: 'assets/catalogue/gooseberry.png', emoji: '🍈'),
      const CatalogueItem(id: 'c_granny_smith', name: 'Granny Smith Apple', category: 'Fruits', assetPath: 'assets/catalogue/granny_smith_apple.png', emoji: '🍏'),
      const CatalogueItem(id: 'c_grape', name: 'Grape', category: 'Fruits', assetPath: 'assets/catalogue/grape.png', emoji: '🍇'),
      const CatalogueItem(id: 'c_grapefruit', name: 'Grapefruit', category: 'Fruits', assetPath: 'assets/catalogue/grapefruit.png', emoji: '🍊'),
      const CatalogueItem(id: 'c_red_grapes', name: 'Red Grapes', category: 'Fruits', assetPath: 'assets/catalogue/red_grapes.png', emoji: '🍇'),
      const CatalogueItem(id: 'c_guava', name: 'Guava', category: 'Fruits', assetPath: 'assets/catalogue/guava.png', emoji: '🍈'),
      const CatalogueItem(id: 'c_mango', name: 'Mango', category: 'Fruits', emoji: '🥭'),
      const CatalogueItem(id: 'c_lemon', name: 'Lemon', category: 'Fruits', emoji: '🍋'),
      const CatalogueItem(id: 'c_watermelon', name: 'Watermelon', category: 'Fruits', emoji: '🍉'),
      const CatalogueItem(id: 'c_strawberry', name: 'Strawberry', category: 'Fruits', emoji: '🍓'),
      const CatalogueItem(id: 'c_pineapple', name: 'Pineapple', category: 'Fruits', emoji: '🍍'),

      // 🥬 Vegetables
      const CatalogueItem(id: 'c_tomato', name: 'Tomato', category: 'Vegetables', emoji: '🍅'),
      const CatalogueItem(id: 'c_potato', name: 'Potatoes', category: 'Vegetables', emoji: '🥔'),
      const CatalogueItem(id: 'c_onion', name: 'Onions', category: 'Vegetables', emoji: '🧅'),
      const CatalogueItem(id: 'c_garlic', name: 'Garlic', category: 'Vegetables', emoji: '🧄'),
      const CatalogueItem(id: 'c_ginger', name: 'Ginger', category: 'Vegetables', emoji: '🫚'),
      const CatalogueItem(id: 'c_cucumber', name: 'Cucumber', category: 'Vegetables', emoji: '🥒'),
      const CatalogueItem(id: 'c_carrot', name: 'Carrots', category: 'Vegetables', emoji: '🥕'),
      const CatalogueItem(id: 'c_broccoli', name: 'Broccoli', category: 'Vegetables', emoji: '🥦'),
      const CatalogueItem(id: 'c_spinach', name: 'Spinach', category: 'Vegetables', emoji: '🥬'),
      const CatalogueItem(id: 'c_bell_pepper', name: 'Bell Pepper', category: 'Vegetables', emoji: '🫑'),
      const CatalogueItem(id: 'c_eggplant', name: 'Eggplant', category: 'Vegetables', emoji: '🍆'),
      const CatalogueItem(id: 'c_chili', name: 'Green Chilies', category: 'Vegetables', emoji: '🌶️'),
      const CatalogueItem(id: 'c_mushroom', name: 'Mushrooms', category: 'Vegetables', emoji: '🍄'),
      const CatalogueItem(id: 'c_corn', name: 'Sweet Corn', category: 'Vegetables', emoji: '🌽'),

      // 🍞 Bakery & Pastry
      const CatalogueItem(id: 'c_khubz', name: 'Arabic Khubz / Bread', category: 'Bakery & Pastry', emoji: '🫓'),
      const CatalogueItem(id: 'c_toast', name: 'Sliced Toast Bread', category: 'Bakery & Pastry', emoji: '🍞'),
      const CatalogueItem(id: 'c_brown_bread', name: 'Brown Bread', category: 'Bakery & Pastry', emoji: '🍞'),
      const CatalogueItem(id: 'c_croissant', name: 'Croissant', category: 'Bakery & Pastry', emoji: '🥐'),
      const CatalogueItem(id: 'c_buns', name: 'Burger Buns', category: 'Bakery & Pastry', emoji: '🥯'),
      const CatalogueItem(id: 'c_tortilla', name: 'Tortilla Wraps', category: 'Bakery & Pastry', emoji: '🌯'),
      const CatalogueItem(id: 'c_biscuits', name: 'Tea Biscuits', category: 'Bakery & Pastry', emoji: '🍪'),

      // 🥛 Dairy & Eggs
      const CatalogueItem(id: 'c_eggs', name: 'Eggs (30 Crate)', category: 'Dairy & Eggs', emoji: '🥚'),
      const CatalogueItem(id: 'c_milk', name: 'Fresh Milk 2L', category: 'Dairy & Eggs', emoji: '🥛'),
      const CatalogueItem(id: 'c_butter', name: 'Butter', category: 'Dairy & Eggs', emoji: '🧈'),
      const CatalogueItem(id: 'c_cheese_slices', name: 'Cheese Slices', category: 'Dairy & Eggs', emoji: '🧀'),
      const CatalogueItem(id: 'c_laban', name: 'Laban / Yoghurt', category: 'Dairy & Eggs', emoji: '🍶'),
      const CatalogueItem(id: 'c_paneer', name: 'Paneer', category: 'Dairy & Eggs', emoji: '🧀'),
      const CatalogueItem(id: 'c_evap_milk', name: 'Rainbow Evaporated Milk', category: 'Dairy & Eggs', emoji: '🥫'),

      // 🥩 Meat & Fish
      const CatalogueItem(id: 'c_chicken', name: 'Fresh Chicken', category: 'Meat & Fish', emoji: '🍗'),
      const CatalogueItem(id: 'c_chicken_breast', name: 'Chicken Breast Boneless', category: 'Meat & Fish', emoji: '🥩'),
      const CatalogueItem(id: 'c_mutton', name: 'Mutton / Lamb', category: 'Meat & Fish', emoji: '🥩'),
      const CatalogueItem(id: 'c_beef', name: 'Beef Cubes', category: 'Meat & Fish', emoji: '🥩'),
      const CatalogueItem(id: 'c_fish', name: 'Fish / Salmon', category: 'Meat & Fish', emoji: '🐟'),
      const CatalogueItem(id: 'c_tuna', name: 'Tuna Flakes in Oil', category: 'Meat & Fish', emoji: '🥫'),
      const CatalogueItem(id: 'c_sausage', name: 'Chicken Sausages', category: 'Meat & Fish', emoji: '🌭'),

      // 🥜 Nuts & Snacks
      const CatalogueItem(id: 'c_almonds', name: 'Almonds', category: 'Nuts & Snacks', emoji: '🥜'),
      const CatalogueItem(id: 'c_cashews', name: 'Cashews', category: 'Nuts & Snacks', emoji: '🥜'),
      const CatalogueItem(id: 'c_peanuts', name: 'Roasted Peanuts', category: 'Nuts & Snacks', emoji: '🥜'),
      const CatalogueItem(id: 'c_pistachios', name: 'Pistachios', category: 'Nuts & Snacks', emoji: '🥜'),
      const CatalogueItem(id: 'c_chips', name: 'Potato Chips', category: 'Nuts & Snacks', emoji: '🥔'),
      const CatalogueItem(id: 'c_chocolate', name: 'Chocolate Bar', category: 'Nuts & Snacks', emoji: '🍫'),

      // 🌾 Pantry & Spices
      const CatalogueItem(id: 'c_basmati_rice', name: 'Basmati Rice (20kg)', category: 'Pantry & Spices', emoji: '🍚'),
      const CatalogueItem(id: 'c_cooking_oil', name: 'Cooking Oil (5L)', category: 'Pantry & Spices', emoji: '🫒'),
      const CatalogueItem(id: 'c_atta', name: 'Chakki Fresh Atta', category: 'Pantry & Spices', emoji: '🌾'),
      const CatalogueItem(id: 'c_sugar', name: 'White Sugar', category: 'Pantry & Spices', emoji: '🧂'),
      const CatalogueItem(id: 'c_salt', name: 'Table Salt', category: 'Pantry & Spices', emoji: '🧂'),
      const CatalogueItem(id: 'c_lentils', name: 'Masoor Daal / Lentils', category: 'Pantry & Spices', emoji: '🥣'),
      const CatalogueItem(id: 'c_turmeric', name: 'Turmeric Powder', category: 'Pantry & Spices', emoji: '🧂'),
      const CatalogueItem(id: 'c_chili_powder', name: 'Red Chili Powder', category: 'Pantry & Spices', emoji: '🌶️'),
      const CatalogueItem(id: 'c_tea', name: 'Tea Dust (Lipton/Red Label)', category: 'Pantry & Spices', emoji: '☕'),

      // 🥤 Drinks
      const CatalogueItem(id: 'c_water_5gal', name: '5-Gallon Drinking Water Can', category: 'Drinks', emoji: '💧'),
      const CatalogueItem(id: 'c_water_bottle', name: 'Bottled Water Pack', category: 'Drinks', emoji: '🚰'),
      const CatalogueItem(id: 'c_coffee', name: 'Instant Coffee', category: 'Drinks', emoji: '☕'),
      const CatalogueItem(id: 'c_orange_juice', name: 'Orange Juice 1L', category: 'Drinks', emoji: '🧃'),
      const CatalogueItem(id: 'c_soft_drink', name: 'Soft Drinks Can', category: 'Drinks', emoji: '🥤'),

      // 🧹 Cleaning & Household
      const CatalogueItem(id: 'c_detergent', name: 'Washing Powder (10kg)', category: 'Cleaning & Household', emoji: '🧺'),
      const CatalogueItem(id: 'c_dish_liquid', name: 'Fairy Dishwashing Liquid', category: 'Cleaning & Household', emoji: '🧼'),
      const CatalogueItem(id: 'c_floor_cleaner', name: 'Dettol Floor Disinfectant', category: 'Cleaning & Household', emoji: '🧴'),
      const CatalogueItem(id: 'c_harpic', name: 'Harpic Toilet Cleaner', category: 'Cleaning & Household', emoji: '🚽'),
      const CatalogueItem(id: 'c_bleach', name: 'Bleach / Clorox', category: 'Cleaning & Household', emoji: '🧴'),
      const CatalogueItem(id: 'c_garbage_bags', name: 'Heavy Duty Garbage Bags', category: 'Cleaning & Household', emoji: '🗑️'),
      const CatalogueItem(id: 'c_sponges', name: 'Scrub Sponges (5 Pack)', category: 'Cleaning & Household', emoji: '🧽'),
      const CatalogueItem(id: 'c_toilet_rolls', name: 'Toilet Paper (10 Rolls)', category: 'Cleaning & Household', emoji: '🧻'),
      const CatalogueItem(id: 'c_air_freshener', name: 'Air Freshener Spray', category: 'Cleaning & Household', emoji: '🌸'),
    ];
    await saveCatalogue(defaultCatalogue);
  }

  // --- Catalogue CRUD ---
  CatalogueItem _normalizeCatalogueItem(CatalogueItem item) {
    if (item.malayalamName == null || item.malayalamName!.isEmpty || item.name.contains('(')) {
      final (cleanEng, mal) = splitItemNameAndMalayalam(item.name, item.malayalamName);
      if (mal.isNotEmpty || cleanEng != item.name) {
        return item.copyWith(name: cleanEng, malayalamName: mal.isNotEmpty ? mal : item.malayalamName);
      }
    }
    return item;
  }

  List<CatalogueItem> getCatalogue() {
    if (_cachedCatalogue != null) {
      return List<CatalogueItem>.from(_cachedCatalogue!);
    }
    final raw = _prefs.getString(_keyCatalogue);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      final parsed = list.map((e) => _normalizeCatalogueItem(CatalogueItem.fromJson(e as Map<String, dynamic>))).toList();
      _cachedCatalogue = List<CatalogueItem>.unmodifiable(parsed);
      return parsed;
    } catch (_) {
      return [];
    }
  }

  Future<void> _persistCatalogueList(List<CatalogueItem> items) async {
    final normalized = items.map(_normalizeCatalogueItem).toList();
    _cachedCatalogue = List<CatalogueItem>.unmodifiable(normalized);
    final encoded = jsonEncode(normalized.map((c) => c.toJson()).toList());
    try {
      await _prefs.setString(_keyCatalogue, encoded);
    } catch (e) {
      // On Web, localStorage has a ~5MB quota. Keep full catalogue alive in memory
      // and store compact fallback (without huge base64 strings) in localStorage so
      // preferences never fail or drop other keys.
      debugPrint('StorageService catalogue persist fallback ($e)');
      try {
        final compact = normalized.map((c) {
          if (c.customImagePath != null && c.customImagePath!.length > 60000) {
            return c.copyWith(customImagePath: '');
          }
          return c;
        }).toList();
        await _prefs.setString(_keyCatalogue, jsonEncode(compact.map((c) => c.toJson()).toList()));
      } catch (_) {}
    }
  }

  Future<void> saveCatalogue(List<CatalogueItem> items) async {
    final now = DateTime.now().toIso8601String();
    final stamped = items.map((c) => c.copyWith(lastUpdated: c.lastUpdated ?? now)).toList();
    await _persistCatalogueList(stamped);
    notifyListeners();
  }

  Future<void> addCatalogueItem(CatalogueItem item) async {
    final now = DateTime.now().toIso8601String();
    final stamped = item.copyWith(lastUpdated: now);
    final current = getCatalogue();
    final updated = [stamped, ...current];
    await saveCatalogue(updated);
  }

  Future<void> updateCatalogueItem(CatalogueItem item) async {
    final now = DateTime.now().toIso8601String();
    final stamped = item.copyWith(lastUpdated: now);
    final current = getCatalogue();
    final updated = current.map((c) => c.id == item.id ? stamped : c).toList();
    await saveCatalogue(updated);
  }

  Future<void> deleteCatalogueItem(String id) async {
    await addDeletedCatalogueId(id);
    final current = getCatalogue();
    final updated = current.where((c) => c.id != id).toList();
    await saveCatalogue(updated);
  }

  /// Automatically downscales bloated >90KB base64 product thumbnails cleanly to
  /// compact transparent 160px PNGs (~20-40 KB each) so multi-device Firebase sync
  /// and Web localStorage work instantaneously without timeouts.
  Future<bool> optimizeOversizedCatalogueImages() async {
    final items = getCatalogue();
    bool changed = false;
    final List<CatalogueItem> updated = [];
    final now = DateTime.now().toIso8601String();

    for (final item in items) {
      final path = item.customImagePath;
      if (path != null && path.startsWith('data:image') && path.length > 90000) {
        final smaller = await ImageOptimizer.compressDataUriIfOversized(
          path,
          maxBase64Chars: 90000,
          maxDim: 160,
        );
        if (smaller != null && smaller.length < path.length) {
          updated.add(item.copyWith(customImagePath: smaller, lastUpdated: now));
          changed = true;
          continue;
        }
      }
      updated.add(item);
    }

    if (changed) {
      await _persistCatalogueList(updated);
      notifyListeners();
    }
    return changed;
  }

  // --- Settings ---
  CompanySettings getSettings() {
    final raw = _prefs.getString(_keySettings);
    if (raw == null) return const CompanySettings(companyName: 'MAXWIN 104');
    try {
      final s = CompanySettings.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      if (s.companyName.contains('AUTO PARTS')) {
        return s.copyWith(companyName: 'MAXWIN 104');
      }
      return s;
    } catch (_) {
      return const CompanySettings(companyName: 'MAXWIN 104');
    }
  }

  Future<void> saveSettings(CompanySettings settings) async {
    final stamped = settings.copyWith(lastUpdated: DateTime.now().toUtc().toIso8601String());
    await _prefs.setString(_keySettings, jsonEncode(stamped.toJson()));
    AudioService().setSoundEnabled(stamped.soundChimeTone != 'Mute');
    notifyListeners();
  }

  Future<void> saveSettingsSilently(CompanySettings settings) async {
    await _prefs.setString(_keySettings, jsonEncode(settings.toJson()));
    AudioService().setSoundEnabled(settings.soundChimeTone != 'Mute');
  }

  // --- Members ---
  List<Member> getMembers() {
    final raw = _prefs.getString(_keyMembers);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => Member.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  Member? getMemberById(String id) {
    final list = getMembers();
    for (final m in list) {
      if (m.id == id) return m;
    }
    return null;
  }

  bool _membersEqualIgnoringTimestamp(Member a, Member b) {
    final ma = Map<String, dynamic>.from(a.toJson())..remove('lastUpdated');
    final mb = Map<String, dynamic>.from(b.toJson())..remove('lastUpdated');
    return jsonEncode(ma) == jsonEncode(mb);
  }

  Future<void> saveMembers(List<Member> members) async {
    final now = DateTime.now().toUtc().toIso8601String();
    final existingMap = {for (final e in getMembers()) e.id: e};
    final stamped = members.map((m) {
      final prev = existingMap[m.id];
      final changed = prev == null || !_membersEqualIgnoringTimestamp(prev, m);
      final ts = changed ? now : (m.lastUpdated ?? prev.lastUpdated ?? now);
      return m.copyWith(lastUpdated: ts);
    }).toList();
    final list = stamped.map((m) => m.toJson()).toList();
    await _prefs.setString(_keyMembers, jsonEncode(list));
    notifyListeners();
  }

  String? getLoggedInMemberId() {
    return _prefs.getString(_keyLoggedInMemberId);
  }

  Future<void> setLoggedInMemberId(String? id) async {
    if (id == null) {
      await _prefs.remove(_keyLoggedInMemberId);
    } else {
      await _prefs.setString(_keyLoggedInMemberId, id);
    }
    notifyListeners();
  }

  String? getActiveMemberId() => getLoggedInMemberId();
  Future<void> setActiveMemberId(String? id) => setLoggedInMemberId(id);

  Member? getLoggedInMember() {
    final id = getLoggedInMemberId();
    if (id == null) return null;
    final members = getMembers();
    if (members.isEmpty) return null;
    return members.where((m) => m.id == id).firstOrNull;
  }

  // --- Tasks / Chores ---
  List<TaskItem> getTasks() {
    final raw = _prefs.getString(_keyTasks);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => TaskItem.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveTasks(List<TaskItem> tasks) async {
    final list = tasks.map((t) => t.toJson()).toList();
    await _prefs.setString(_keyTasks, jsonEncode(list));
    notifyListeners();
  }

  // --- Shopping ---
  List<ShoppingItem> getShopping() {
    final raw = _prefs.getString(_keyShopping);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => ShoppingItem.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveShopping(List<ShoppingItem> items) async {
    final list = items.map((s) => s.toJson()).toList();
    await _prefs.setString(_keyShopping, jsonEncode(list));
    notifyListeners();
  }

  List<String> getRecentlyUsed() {
    return _prefs.getStringList(_keyRecentlyUsed) ?? [];
  }

  List<ShoppingItem> getRecentlyPurchased() {
    final all = getShopping();
    final bought = all.where((i) => i.isBought).toList();
    final catalogue = getCatalogue();
    final Map<String, CatalogueItem> catMap = {};
    for (final c in catalogue) {
      catMap[c.name.trim().toLowerCase()] = c;
    }

    final Map<String, ShoppingItem> unique = {};
    for (final item in bought.reversed) {
      final key = item.name.trim().toLowerCase();
      // Requirement 1: Recently purchased items ONLY from products catalogue
      if (catMap.containsKey(key)) {
        final catItem = catMap[key]!;
        unique[key] = item.copyWith(
          imagePath: catItem.customImagePath ?? catItem.assetPath ?? item.imagePath,
          emoji: (catItem.emoji != null && catItem.emoji != '🛒') ? catItem.emoji : item.emoji,
          category: catItem.category,
        );
      }
    }
    return unique.values.toList();
  }

  Future<void> saveRecentlyUsed(List<String> items) async {
    await _prefs.setStringList(_keyRecentlyUsed, items);
    notifyListeners();
  }

  Future<void> recordRecentlyUsed(String item) async {
    final current = getRecentlyUsed();
    final updated = [item, ...current.where((i) => i.toLowerCase() != item.toLowerCase())];
    await saveRecentlyUsed(updated.take(15).toList());
  }

  // --- Sticky Notes / Accommodation Notices ---
  List<StickyNote> getStickyNotes() {
    final raw = _prefs.getString(_keyStickyNotes);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => StickyNote.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveStickyNotes(List<StickyNote> notes) async {
    final list = notes.map((n) => n.toJson()).toList();
    await _prefs.setString(_keyStickyNotes, jsonEncode(list));
    notifyListeners();
  }

  // --- Expenses ---
  List<ExpenseItem> getExpenses() {
    final raw = _prefs.getString(_keyExpenses);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => ExpenseItem.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveExpenses(List<ExpenseItem> expenses) async {
    final list = expenses.map((e) => e.toJson()).toList();
    await _prefs.setString(_keyExpenses, jsonEncode(list));

    // Automatically recalculate gas cylinder purchases to update tracker.
    // If an expense is deleted, resets to the previous remaining gas expense date!
    final gasExpenses = expenses.where((e) =>
        e.category == 'Gas & Cooking Cylinder' ||
        e.title.toLowerCase().contains('gas') ||
        e.title.toLowerCase().contains('cylinder')).toList();
    if (gasExpenses.isNotEmpty) {
      gasExpenses.sort((a, b) => b.date.compareTo(a.date));
      await _prefs.setString(_keyLastGasPurchaseDate, gasExpenses.first.date.toIso8601String());
    } else {
      await _prefs.remove(_keyLastGasPurchaseDate);
    }

    notifyListeners();
  }

  Future<void> updateExpense(ExpenseItem updated) async {
    final current = getExpenses();
    final next = current.map((e) => e.id == updated.id ? updated : e).toList();
    await saveExpenses(next);
  }

  // --- Theme Mode ---
  String getThemeModeString() {
    return _prefs.getString(_keyThemeMode) ?? 'light';
  }

  Future<void> saveThemeModeString(String mode) async {
    await _prefs.setString(_keyThemeMode, mode);
  }

  // --- Overspend Payments Tracking ---
  Map<String, String> _getStringMap(String prefKey) {
    final raw = _prefs.getString(prefKey);
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
    }
  }

  Map<String, String> getOverspendPaymentTimes() => _getStringMap(_keyOverspendPaymentTimes);
  Map<String, String> getCustomPaymentTimes() => _getStringMap(_keyCustomPaymentTimes);
  Map<String, String> getForwardedBalanceTimes() => _getStringMap(_keyForwardedBalanceTimes);
  Map<String, String> getDeletedArchivedSettlementTimes() => _getStringMap(_keyDeletedArchivedSettlementTimes);

  Set<String> getDeletedExtraBudgetIds() {
    final list = _prefs.getStringList(_keyDeletedExtraBudgetIds);
    return list != null ? list.toSet() : <String>{};
  }

  Map<String, Map<String, bool>> getAllOverspendPaymentsByMonth() {
    final out = <String, Map<String, bool>>{};
    for (final k in _prefs.getKeys().where((k) => k.startsWith(_keyOverspendPayments))) {
      final monthKey = k.replaceFirst(_keyOverspendPayments, '');
      out[monthKey] = getOverspendPayments(monthKey);
    }
    return out;
  }

  Map<String, Map<String, double>> getAllCustomPaymentsByMonth() {
    final out = <String, Map<String, double>>{};
    for (final k in _prefs.getKeys().where((k) => k.startsWith(_keyCustomPayments))) {
      final monthKey = k.replaceFirst(_keyCustomPayments, '');
      out[monthKey] = getCustomPayments(monthKey);
    }
    return out;
  }

  Map<String, Map<String, double>> getAllForwardedBalancesByMonth() {
    final out = <String, Map<String, double>>{};
    for (final k in _prefs.getKeys().where((k) => k.startsWith(_keyForwardedBalances))) {
      final monthKey = k.replaceFirst(_keyForwardedBalances, '');
      out[monthKey] = getForwardedBalances(monthKey);
    }
    return out;
  }

  Map<String, bool> getOverspendPayments(String monthKey) {
    final raw = _prefs.getString('$_keyOverspendPayments$monthKey');
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, v == true));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveOverspendPayment(String monthKey, String memberId, bool isPaid) async {
    final current = getOverspendPayments(monthKey);
    current[memberId] = isPaid;
    await _prefs.setString('$_keyOverspendPayments$monthKey', jsonEncode(current));
    final times = getOverspendPaymentTimes();
    times['$monthKey|$memberId'] = DateTime.now().toUtc().toIso8601String();
    await _prefs.setString(_keyOverspendPaymentTimes, jsonEncode(times));
    notifyListeners();
  }

  // --- Cooking Gas Cylinder Tracker Helpers ---
  bool hasRealGasPurchase() {
    final expenses = getExpenses();
    final hasGas = expenses.any((e) =>
        e.category == 'Gas & Cooking Cylinder' ||
        e.title.toLowerCase().contains('gas') ||
        e.title.toLowerCase().contains('cylinder'));
    if (hasGas) return true;
    return _prefs.getString(_keyLastGasPurchaseDate) != null;
  }

  DateTime getLastGasPurchaseDate() {
    final expenses = getExpenses();
    final gasExpenses = expenses.where((e) =>
        e.category == 'Gas & Cooking Cylinder' ||
        e.title.toLowerCase().contains('gas') ||
        e.title.toLowerCase().contains('cylinder')).toList();
    if (gasExpenses.isNotEmpty) {
      gasExpenses.sort((a, b) => b.date.compareTo(a.date));
      return gasExpenses.first.date;
    }
    final stored = _prefs.getString(_keyLastGasPurchaseDate);
    if (stored != null) {
      final parsed = DateTime.tryParse(stored);
      if (parsed != null) return parsed;
    }
    // Return current time if no real gas purchase recorded yet (no fake countdown)
    return DateTime.now();
  }

  Future<void> setLastGasPurchaseDate(DateTime date) async {
    await _prefs.setString(_keyLastGasPurchaseDate, date.toIso8601String());
    notifyListeners();
  }

  int getGasLifespanDays() {
    final raw = _prefs.getInt(_keyGasLifespanDays) ?? getSettings().gasAlertDaysThreshold;
    return raw.clamp(10, 20);
  }

  Future<void> setGasLifespanDays(int days) async {
    final clamped = days.clamp(10, 20);
    await _prefs.setInt(_keyGasLifespanDays, clamped);
    final settings = getSettings();
    await saveSettings(settings.copyWith(gasAlertDaysThreshold: clamped));
    notifyListeners();
  }

  // --- Etisalat Internet Bill Status Helper ---
  bool isInternetPaidForMonth(String monthKey) {
    final expenses = getExpenses();
    return expenses.any((e) =>
        e.monthKey == monthKey &&
        (e.category == 'Internet & WiFi' ||
            e.title.toLowerCase().contains('etisalat') ||
            e.title.toLowerCase().contains('internet') ||
            e.title.toLowerCase().contains('wifi')));
  }

  // --- Chore Completion Persistence ---
  static String formatDateKey(DateTime date) {
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  /// Monday-to-Sunday week keys for [date].
  /// Resets at Sunday 12:00 AM (when [date] rolls into Monday 00:00).
  static List<String> weekDateKeys(DateTime date) {
    final normalized = DateTime(date.year, date.month, date.day);
    final monday = normalized.subtract(Duration(days: normalized.weekday - 1));
    return List<String>.generate(7, (i) => formatDateKey(monday.add(Duration(days: i))));
  }

  static bool isWeeklyChoreKey(String dutyKey) {
    return dutyKey.startsWith('bath') || dutyKey.startsWith('room');
  }

  bool isChoreDone(String dateStr, String dutyKey) {
    return _prefs.getBool('$_keyChoreDone${dateStr}_$dutyKey') ?? false;
  }

  /// Checks whether a weekly chore ([bath1], [bath2], [room1], [room2], [room3])
  /// was completed on any day in the same Mon-Sun week as [date].
  /// Stays true through Sunday 11:59 PM and resets when Monday 00:00 starts.
  bool isWeeklyChoreDoneForWeek(DateTime date, String dutyKey) {
    final exactKey = formatDateKey(date);
    if (isChoreDone(exactKey, dutyKey)) return true;
    for (final dayKey in weekDateKeys(date)) {
      if (isChoreDone(dayKey, dutyKey)) return true;
    }
    return false;
  }

  Future<void> setChoreDone(String dateStr, String dutyKey, bool isDone) async {
    final key = '$_keyChoreDone${dateStr}_$dutyKey';
    await _prefs.setBool(key, isDone);
    await _prefs.setString('${key}_time', DateTime.now().toUtc().toIso8601String());
    notifyListeners();
  }

  /// Sets or clears a weekly chore for the entire Mon-Sun week of [date].
  /// Clearing un-ticks all completed days inside the week so badges cleared on
  /// Saturday or Sunday stay cleared across synced devices.
  Future<void> setWeeklyChoreDoneForWeek(DateTime date, String dutyKey, bool isDone) async {
    final exactKey = formatDateKey(date);
    if (isDone) {
      await setChoreDone(exactKey, dutyKey, true);
      return;
    }
    final keysToClear = <String>{exactKey, ...weekDateKeys(date)};
    final nowIso = DateTime.now().toUtc().toIso8601String();
    for (final dayKey in keysToClear) {
      final prefKey = '$_keyChoreDone${dayKey}_$dutyKey';
      if ((_prefs.getBool(prefKey) ?? false) || dayKey == exactKey) {
        await _prefs.setBool(prefKey, false);
        await _prefs.setString('${prefKey}_time', nowIso);
      }
    }
    notifyListeners();
  }

  // --- Chore Logbook ---
  List<ChoreLog> getChoreLogs() {
    final raw = _prefs.getString(_keyChoreLogs);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => ChoreLog.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  /// Add or update chore log: if ticked multiple times on the same day,
  /// only the latest tick timestamp is retained.
  Future<void> addChoreLog(ChoreLog log) async {
    final current = getChoreLogs();
    final updated = [
      log,
      ...current.where((c) => !(c.dateStr == log.dateStr && c.dutyName == log.dutyName) && c.id != log.id),
    ];
    await _prefs.setString(_keyChoreLogs, jsonEncode(updated.take(100).map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  /// Remove chore log if unticked so unticked duties do not linger in the logbook.
  Future<void> removeChoreLogForDuty(String dateStr, String dutyName) async {
    final current = getChoreLogs();
    final updated = current.where((c) => !(c.dateStr == dateStr && c.dutyName == dutyName)).toList();
    await _prefs.setString(_keyChoreLogs, jsonEncode(updated.take(100).map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  /// Remove weekly chore logs across the entire Mon-Sun week when unticked on another day.
  Future<void> removeWeeklyChoreLogForDuty(DateTime date, String dutyName) async {
    final current = getChoreLogs();
    final weekKeys = weekDateKeys(date).toSet()..add(formatDateKey(date));
    final updated = current.where((c) => !(weekKeys.contains(c.dateStr) && c.dutyName == dutyName)).toList();
    await _prefs.setString(_keyChoreLogs, jsonEncode(updated.take(100).map((e) => e.toJson()).toList()));
    notifyListeners();
  }

  // --- Duty Swaps ---
  List<DutySwap> getDutySwaps() {
    final raw = _prefs.getString(_keyDutySwaps);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => DutySwap.fromJson(e as Map<String, dynamic>)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveDutySwaps(List<DutySwap> swaps) async {
    await _prefs.setString(_keyDutySwaps, jsonEncode(swaps.map((s) => s.toJson()).toList()));
    notifyListeners();
  }

  // --- Emergency Standby Coverage ---
  String? getCoverageForDuty(String dateStr, String dutyKey) {
    return _prefs.getString('$_keyDutyCoverages${dateStr}_$dutyKey');
  }

  Future<void> setCoverageForDuty(String dateStr, String dutyKey, String? coveringMemberId) async {
    if (coveringMemberId == null) {
      await _prefs.remove('$_keyDutyCoverages${dateStr}_$dutyKey');
    } else {
      await _prefs.setString('$_keyDutyCoverages${dateStr}_$dutyKey', coveringMemberId);
    }
    notifyListeners();
  }

  // --- Forwarded Balances & Carryover (Requirement 28 & 29) ---
  Map<String, double> getForwardedBalances(String monthKey) {
    final raw = _prefs.getString('$_keyForwardedBalances$monthKey');
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, (v as num).toDouble()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveForwardedBalances(String monthKey, Map<String, double> balances) async {
    await _prefs.setString('$_keyForwardedBalances$monthKey', jsonEncode(balances));
    final times = getForwardedBalanceTimes();
    times[monthKey] = DateTime.now().toUtc().toIso8601String();
    await _prefs.setString(_keyForwardedBalanceTimes, jsonEncode(times));
    notifyListeners();
  }

  // --- Custom Payments Tracking (Requirement 28) ---
  Map<String, double> getCustomPayments(String monthKey) {
    final raw = _prefs.getString('$_keyCustomPayments$monthKey');
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map((k, v) => MapEntry(k, (v as num).toDouble()));
    } catch (_) {
      return {};
    }
  }

  Future<void> saveCustomPayment(String monthKey, String memberId, double amount) async {
    final current = getCustomPayments(monthKey);
    current[memberId] = amount;
    await _prefs.setString('$_keyCustomPayments$monthKey', jsonEncode(current));
    final times = getCustomPaymentTimes();
    times['$monthKey|$memberId'] = DateTime.now().toUtc().toIso8601String();
    await _prefs.setString(_keyCustomPaymentTimes, jsonEncode(times));
    notifyListeners();
  }

  // --- Revoke / Reset Payment (Requirement 10) ---
  Future<void> revokeMemberPayment(String monthKey, String memberId) async {
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final timeKey = '$monthKey|$memberId';

    final custom = getCustomPayments(monthKey);
    custom.remove(memberId);
    await _prefs.setString('$_keyCustomPayments$monthKey', jsonEncode(custom));
    final customTimes = getCustomPaymentTimes();
    customTimes[timeKey] = nowUtc;
    await _prefs.setString(_keyCustomPaymentTimes, jsonEncode(customTimes));

    final payments = getOverspendPayments(monthKey);
    payments[memberId] = false;
    await _prefs.setString('$_keyOverspendPayments$monthKey', jsonEncode(payments));
    final opTimes = getOverspendPaymentTimes();
    opTimes[timeKey] = nowUtc;
    await _prefs.setString(_keyOverspendPaymentTimes, jsonEncode(opTimes));

    // Also remove ledger entries for this month + member cleanly
    final allHistory = getMemberPaymentHistory();
    final deleted = getDeletedPaymentIds();
    final remaining = <Map<String, dynamic>>[];
    for (final e in allHistory) {
      if (e['monthKey'] == monthKey && e['memberId'] == memberId) {
        final eid = e['id']?.toString();
        if (eid != null) deleted.add(eid);
      } else {
        remaining.add(e);
      }
    }
    await _prefs.setStringList(_keyDeletedPaymentIds, deleted.toList());
    await _prefs.setString(_keyMemberPaymentHistory, jsonEncode(remaining));
    notifyListeners();
  }

  // --- Member Payment Ledger History (Paid by Member / Paid by Company to Member) ---
  Set<String> getDeletedPaymentIds() {
    final list = _prefs.getStringList(_keyDeletedPaymentIds);
    return list != null ? list.toSet() : <String>{};
  }

  List<Map<String, dynamic>> getMemberPaymentHistory([String? monthKey, String? memberId]) {
    final raw = _prefs.getString(_keyMemberPaymentHistory);
    if (raw == null) return [];
    try {
      final deleted = getDeletedPaymentIds();
      final list = (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((e) => !deleted.contains(e['id']?.toString()))
          .toList();
      list.sort((a, b) => (b['date']?.toString() ?? '').compareTo(a['date']?.toString() ?? ''));
      return list.where((e) {
        if (monthKey != null && e['monthKey'] != monthKey) return false;
        if (memberId != null && e['memberId'] != memberId) return false;
        return true;
      }).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveMemberPaymentHistory(List<Map<String, dynamic>> entries) async {
    await _prefs.setString(_keyMemberPaymentHistory, jsonEncode(entries));
    notifyListeners();
  }

  Future<void> addMemberPaymentEntry({
    required String monthKey,
    required String memberId,
    required String memberName,
    required String type, // 'received_from_member' or 'paid_to_member'
    required double amount,
    DateTime? date,
    String? note,
    String? recordedBy,
  }) async {
    final now = DateTime.now();
    final entry = <String, dynamic>{
      'id': 'mp_${now.microsecondsSinceEpoch}',
      'monthKey': monthKey,
      'memberId': memberId,
      'memberName': memberName,
      'type': type,
      'amount': amount,
      'date': (date ?? now).toIso8601String(),
      'note': note ?? '',
      'recordedBy': recordedBy ?? 'Admin',
      'lastUpdated': now.toUtc().toIso8601String(),
    };
    final current = getMemberPaymentHistory();
    await saveMemberPaymentHistory([entry, ...current]);
  }

  Future<void> updateMemberPaymentEntry(Map<String, dynamic> updatedEntry) async {
    final current = getMemberPaymentHistory();
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final stamped = Map<String, dynamic>.from(updatedEntry)..['lastUpdated'] = nowIso;
    final next = current.map((e) => e['id'] == stamped['id'] ? stamped : e).toList();
    await saveMemberPaymentHistory(next);
  }

  Future<void> deleteMemberPaymentEntry(String id) async {
    final current = getMemberPaymentHistory();
    Map<String, dynamic>? removed;
    final next = <Map<String, dynamic>>[];
    for (final e in current) {
      if (e['id'] == id) {
        removed = e;
      } else {
        next.add(e);
      }
    }
    final deleted = getDeletedPaymentIds()..add(id);
    await _prefs.setStringList(_keyDeletedPaymentIds, deleted.toList());
    await _prefs.setString(_keyMemberPaymentHistory, jsonEncode(next));

    // If that was the last payment entry for this member & month, reset overspendPayments flag too
    // so revoking via entry-delete syncs properly to all devices.
    if (removed != null) {
      final mKey = removed['monthKey']?.toString();
      final mId = removed['memberId']?.toString();
      if (mKey != null && mId != null) {
        final stillHasEntries = next.any((e) => e['monthKey'] == mKey && e['memberId'] == mId);
        if (!stillHasEntries && getOverspendPayments(mKey)[mId] == true) {
          await saveOverspendPayment(mKey, mId, false);
          return;
        }
      }
    }
    notifyListeners();
  }

  double getPaidFromMemberTotal(String monthKey, String memberId) {
    final entries = getMemberPaymentHistory(monthKey, memberId)
        .where((e) => e['type'] == 'received_from_member')
        .toList();
    return entries.fold(0.0, (sum, e) => sum + ((e['amount'] as num?)?.toDouble() ?? 0.0));
  }

  double getPaidToMemberTotal(String monthKey, String memberId) {
    final entries = getMemberPaymentHistory(monthKey, memberId)
        .where((e) => e['type'] == 'paid_to_member')
        .toList();
    return entries.fold(0.0, (sum, e) => sum + ((e['amount'] as num?)?.toDouble() ?? 0.0));
  }

  // --- Opening Balance Cleared Tracking (Hide Opening Balance once settled to zero) ---
  Set<String> getOpeningClearedMemberIds() {
    final list = _prefs.getStringList(_keyOpeningClearedMembers);
    return list != null ? list.toSet() : <String>{};
  }

  Future<void> markOpeningBalanceCleared(String memberId) async {
    final set = getOpeningClearedMemberIds()..add(memberId);
    await _prefs.setStringList(_keyOpeningClearedMembers, set.toList());
    notifyListeners();
  }

  /// True if opening balance has been cleared globally OR marked paid in full for [monthKey].
  bool isMemberOpeningHidden(String memberId, [String? monthKey]) {
    if (getOpeningClearedMemberIds().contains(memberId)) return true;
    final now = DateTime.now();
    final key = monthKey ?? '${now.year}-${now.month.toString().padLeft(2, '0')}';
    final paidMap = getOverspendPayments(key);
    if (paidMap[memberId] == true) return true;
    return false;
  }

  // --- Soft-Delete 7-Day Trash Bin (Expenses, Settlements & Payment Entries) ---
  List<Map<String, dynamic>> getTrashItems() {
    final raw = _prefs.getString(_keyTrashItems);
    if (raw == null) return [];
    try {
      final now = DateTime.now();
      final list = (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      final valid = list.where((item) {
        final delAt = DateTime.tryParse(item['deletedAt'] as String? ?? '');
        if (delAt == null) return false;
        return now.difference(delAt).inDays < 7;
      }).toList();
      valid.sort((a, b) => (b['deletedAt'] as String? ?? '').compareTo(a['deletedAt'] as String? ?? ''));
      if (valid.length != list.length) {
        _prefs.setString(_keyTrashItems, jsonEncode(valid));
      }
      return valid;
    } catch (_) {
      return [];
    }
  }

  Future<void> _appendTrashItem(Map<String, dynamic> trashRecord) async {
    final current = getTrashItems();
    final next = [trashRecord, ...current.where((t) => t['trashId'] != trashRecord['trashId'])];
    await _prefs.setString(_keyTrashItems, jsonEncode(next));
    notifyListeners();
  }

  Future<void> moveExpenseToTrash(ExpenseItem exp, {String? deletedBy}) async {
    await addDeletedExpenseId(exp.id);
    final updated = getExpenses().where((e) => e.id != exp.id).toList();
    await saveExpenses(updated);
    await _appendTrashItem({
      'trashId': 'exp_${exp.id}',
      'kind': 'expense',
      'title': exp.title,
      'amount': exp.amount,
      'subtitle': '${exp.category} • ${exp.monthKey}',
      'deletedAt': DateTime.now().toIso8601String(),
      'deletedBy': deletedBy ?? getLoggedInMember()?.name ?? 'Admin',
      'payload': exp.toJson(),
    });
  }

  Future<void> movePaymentEntryToTrash(Map<String, dynamic> entry, {String? deletedBy}) async {
    final id = entry['id']?.toString() ?? '';
    if (id.isEmpty) return;
    await deleteMemberPaymentEntry(id);
    final amt = (entry['amount'] as num?)?.toDouble() ?? 0.0;
    final name = entry['memberName'] as String? ?? 'Member';
    await _appendTrashItem({
      'trashId': 'pay_$id',
      'kind': 'payment',
      'title': 'Payment: $name',
      'amount': amt,
      'subtitle': '${entry['type'] == 'paid_to_member' ? 'Company Paid' : 'Received'} • ${entry['monthKey'] ?? ''}',
      'deletedAt': DateTime.now().toIso8601String(),
      'deletedBy': deletedBy ?? getLoggedInMember()?.name ?? 'Admin',
      'payload': entry,
    });
  }

  Future<void> moveArchivedSettlementToTrash(Map<String, dynamic> record, {String? deletedBy}) async {
    final mKey = record['monthKey']?.toString() ?? '';
    if (mKey.isEmpty) return;
    await deleteArchivedSettlement(mKey);
    final spent = (record['totalSpent'] as num?)?.toDouble() ?? 0.0;
    await _appendTrashItem({
      'trashId': 'settle_$mKey',
      'kind': 'settlement',
      'title': 'Cycle Settlement $mKey',
      'amount': spent,
      'subtitle': 'Archived by ${record['archivedBy'] ?? 'Admin'}',
      'deletedAt': DateTime.now().toIso8601String(),
      'deletedBy': deletedBy ?? getLoggedInMember()?.name ?? 'Admin',
      'payload': record,
    });
  }

  Future<bool> restoreTrashItem(String trashId) async {
    final current = getTrashItems();
    final idx = current.indexWhere((t) => t['trashId'] == trashId);
    if (idx == -1) return false;
    final item = current[idx];
    final kind = item['kind'] as String? ?? '';
    final payload = Map<String, dynamic>.from(item['payload'] as Map? ?? {});

    if (kind == 'expense') {
      final exp = ExpenseItem.fromJson(payload);
      final delIds = getDeletedExpenseIds()..remove(exp.id);
      await _prefs.setStringList(_keyDeletedExpenseIds, delIds.toList());
      final existing = getExpenses();
      if (!existing.any((e) => e.id == exp.id)) {
        await saveExpenses([exp, ...existing]);
      }
    } else if (kind == 'payment') {
      final payId = payload['id']?.toString() ?? '';
      if (payId.isNotEmpty) {
        final delPay = getDeletedPaymentIds()..remove(payId);
        await _prefs.setStringList(_keyDeletedPaymentIds, delPay.toList());
      }
      final existing = getMemberPaymentHistory();
      if (!existing.any((e) => e['id'] == payId)) {
        await saveMemberPaymentHistory([payload, ...existing]);
      }
    } else if (kind == 'settlement') {
      await archiveMonthSettlement(payload);
    }

    final remaining = current.where((t) => t['trashId'] != trashId).toList();
    await _prefs.setString(_keyTrashItems, jsonEncode(remaining));
    notifyListeners();
    return true;
  }

  Future<void> permanentlyDeleteTrashItem(String trashId) async {
    final remaining = getTrashItems().where((t) => t['trashId'] != trashId).toList();
    await _prefs.setString(_keyTrashItems, jsonEncode(remaining));
    notifyListeners();
  }

  // --- Weekly Staples Basket ("1-Tap Re-add Weekly Essentials") ---
  List<Map<String, dynamic>> getWeeklyStaples() {
    final raw = _prefs.getString(_keyWeeklyStaples);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveWeeklyStaples(List<Map<String, dynamic>> staples) async {
    await _prefs.setString(_keyWeeklyStaples, jsonEncode(staples));
    notifyListeners();
  }

  Future<bool> toggleWeeklyStaple({
    required String name,
    String category = 'Grocery',
    String? imagePath,
    String? emoji,
  }) async {
    final current = getWeeklyStaples();
    final key = name.trim().toLowerCase();
    final exists = current.any((e) => (e['name'] as String? ?? '').trim().toLowerCase() == key);
    if (exists) {
      await saveWeeklyStaples(
        current.where((e) => (e['name'] as String? ?? '').trim().toLowerCase() != key).toList(),
      );
      return false;
    } else {
      await saveWeeklyStaples([
        ...current,
        {
          'name': name.trim(),
          'category': category,
          if (imagePath != null) 'imagePath': imagePath,
          if (emoji != null) 'emoji': emoji,
          'addedAt': DateTime.now().toIso8601String(),
        },
      ]);
      return true;
    }
  }

  // --- Archived Settlements (Requirement 5) ---
  List<Map<String, dynamic>> getArchivedSettlements() {
    final raw = _prefs.getString(_keyArchivedSettlements);
    if (raw == null) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> archiveMonthSettlement(Map<String, dynamic> record) async {
    final list = getArchivedSettlements();
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final stamped = Map<String, dynamic>.from(record)..['lastUpdated'] = nowUtc;
    final updated = [stamped, ...list.where((r) => r['monthKey'] != stamped['monthKey'])];
    await _prefs.setString(_keyArchivedSettlements, jsonEncode(updated));
    notifyListeners();
  }

  Future<void> updateArchivedSettlement(Map<String, dynamic> updatedRecord) async {
    final list = getArchivedSettlements();
    final nowUtc = DateTime.now().toUtc().toIso8601String();
    final stamped = Map<String, dynamic>.from(updatedRecord)..['lastUpdated'] = nowUtc;
    final next = list.map((r) => r['monthKey'] == stamped['monthKey'] ? stamped : r).toList();
    await _prefs.setString(_keyArchivedSettlements, jsonEncode(next));
    notifyListeners();
  }

  Future<void> deleteArchivedSettlement(String monthKey) async {
    final list = getArchivedSettlements();
    final next = list.where((r) => r['monthKey'] != monthKey).toList();
    await _prefs.setString(_keyArchivedSettlements, jsonEncode(next));
    final deletedTimes = getDeletedArchivedSettlementTimes();
    deletedTimes[monthKey] = DateTime.now().toUtc().toIso8601String();
    await _prefs.setString(_keyDeletedArchivedSettlementTimes, jsonEncode(deletedTimes));
    notifyListeners();
  }

  static const String _keyDeletedExpenseIds = 'maxwin_deleted_expense_ids';
  static const String _keyDeletedShoppingIds = 'maxwin_deleted_shopping_ids';
  static const String _keyDeletedMemberIds = 'maxwin_deleted_member_ids';
  static const String _keyDeletedCatalogueIds = 'maxwin_deleted_catalogue_ids';
  static const String _keyDeletedNoteIds = 'maxwin_deleted_note_ids';

  Set<String> getDeletedExpenseIds() {
    final list = _prefs.getStringList(_keyDeletedExpenseIds);
    return list != null ? list.toSet() : <String>{};
  }

  Future<void> addDeletedExpenseId(String id) async {
    final set = getDeletedExpenseIds()..add(id);
    await _prefs.setStringList(_keyDeletedExpenseIds, set.toList());
  }

  Set<String> getDeletedShoppingIds() {
    final list = _prefs.getStringList(_keyDeletedShoppingIds);
    return list != null ? list.toSet() : <String>{};
  }

  Future<void> addDeletedShoppingId(String id) async {
    final set = getDeletedShoppingIds()..add(id);
    await _prefs.setStringList(_keyDeletedShoppingIds, set.toList());
  }

  Set<String> getDeletedMemberIds() {
    final list = _prefs.getStringList(_keyDeletedMemberIds);
    return list != null ? list.toSet() : <String>{};
  }

  Future<void> addDeletedMemberId(String id) async {
    final set = getDeletedMemberIds()..add(id);
    await _prefs.setStringList(_keyDeletedMemberIds, set.toList());
  }

  Set<String> getDeletedCatalogueIds() {
    final list = _prefs.getStringList(_keyDeletedCatalogueIds);
    return list != null ? list.toSet() : <String>{};
  }

  Future<void> addDeletedCatalogueId(String id) async {
    final set = getDeletedCatalogueIds()..add(id);
    await _prefs.setStringList(_keyDeletedCatalogueIds, set.toList());
  }

  Set<String> getDeletedStickyNoteIds() {
    final list = _prefs.getStringList(_keyDeletedNoteIds);
    return list != null ? list.toSet() : <String>{};
  }

  Future<void> addDeletedStickyNoteId(String id) async {
    final set = getDeletedStickyNoteIds()..add(id);
    await _prefs.setStringList(_keyDeletedNoteIds, set.toList());
  }

  // --- Delete Sticky Note ---
  Future<void> deleteStickyNote(String id) async {
    await addDeletedStickyNoteId(id);
    final current = getStickyNotes();
    final updated = current.where((n) => n.id != id).toList();
    await saveStickyNotes(updated);
  }

  // --- Delete Member ---
  Future<void> deleteMember(String memberId) async {
    await addDeletedMemberId(memberId);
    final members = getMembers();
    final updated = members.where((m) => m.id != memberId).toList();
    await saveMembers(updated);
  }

  // --- Delete Expense (Requirement 27) ---
  Future<void> deleteExpense(String expenseId) async {
    await addDeletedExpenseId(expenseId);
    final expenses = getExpenses();
    final updated = expenses.where((e) => e.id != expenseId).toList();
    await saveExpenses(updated);
  }

  // --- Delete Shopping Item ---
  Future<void> deleteShoppingItem(String id) async {
    await addDeletedShoppingId(id);
    final shopping = getShopping();
    final updated = shopping.where((s) => s.id != id).toList();
    await saveShopping(updated);
  }

  // --- Update Member Payment Details (Requirement 1) ---
  Future<void> updateMemberPaymentDetails(String memberId, {String? iban, String? aaniMobile}) async {
    final members = getMembers();
    final updated = members.map((m) {
      if (m.id == memberId) {
        return m.copyWith(iban: iban, aaniMobile: aaniMobile);
      }
      return m;
    }).toList();
    await saveMembers(updated);
  }

  // --- Update Company Allowance (Requirement 30) ---
  Future<void> updateCompanyAllowance(double allowance) async {
    final current = getSettings();
    final updated = current.copyWith(allowancePerMember: allowance);
    await saveSettings(updated);
  }

  // --- Update Company Bank Details (Requirement 3) ---
  Future<void> updateCompanyBankDetails({String? holder, String? iban, String? aaniMobile}) async {
    final current = getSettings();
    final updated = current.copyWith(
      companyBankHolder: holder,
      companyBankIban: iban,
      companyBankAani: aaniMobile,
    );
    await saveSettings(updated);
  }

  // --- Requirement 18: Vacation Mode Toggle (with Start/Return Date & Past-Date Support) ---
  Future<void> setMemberVacation(
    String memberId,
    bool isOnVacation, {
    DateTime? vacationDate,
  }) async {
    final members = getMembers();
    final refDate = vacationDate ?? DateTime.now();
    final normalized = DateTime(refDate.year, refDate.month, refDate.day);
    final dateKey = formatDateKey(normalized);
    final nowIso = DateTime.now().toUtc().toIso8601String();

    final updated = members.map((m) {
      if (m.id != memberId) return m;
      if (isOnVacation) {
        return m.copyWith(
          isOnVacation: true,
          vacationStartDate: dateKey,
          clearVacationEndDate: true,
          lastUpdated: nowIso,
        );
      } else {
        final history = List<Map<String, String>>.from(m.vacationHistory);
        final startKey = m.vacationStartDate;
        if (startKey != null && startKey.isNotEmpty) {
          final startDt = DateTime.tryParse(startKey);
          if (startDt != null && !normalized.isBefore(DateTime(startDt.year, startDt.month, startDt.day))) {
            history.removeWhere((h) => h['start'] == startKey);
            history.add({'start': startKey, 'end': dateKey});
          }
        } else {
          history.add({'start': dateKey, 'end': dateKey});
        }
        return m.copyWith(
          isOnVacation: false,
          vacationEndDate: dateKey,
          vacationHistory: history,
          lastUpdated: nowIso,
        );
      }
    }).toList();
    await saveMembers(updated);
  }

  /// Updates an active vacationing member's start date (supports past date correction).
  Future<void> updateMemberVacationStartDate(String memberId, DateTime startDate) async {
    final members = getMembers();
    final dateKey = formatDateKey(DateTime(startDate.year, startDate.month, startDate.day));
    final nowIso = DateTime.now().toUtc().toIso8601String();
    final updated = members.map((m) {
      if (m.id != memberId) return m;
      return m.copyWith(
        isOnVacation: true,
        vacationStartDate: dateKey,
        clearVacationEndDate: true,
        lastUpdated: nowIso,
      );
    }).toList();
    await saveMembers(updated);
  }

  // --- Requirement 20: Update / Delete Member Profile Photo ---
  Future<void> updateMemberPhoto(String memberId, String? photoPath) async {
    final members = getMembers();
    final updated = members.map((m) {
      if (m.id == memberId) {
        return m.copyWith(photoPath: photoPath);
      }
      return m;
    }).toList();
    await saveMembers(updated);
  }

  // --- Requirement 21 & 17: Financial Reset (Archive & Clear All Demo Transactions) ---
  Future<void> resetFinancialCycle() async {
    final currentExpenses = getExpenses();
    final now = DateTime.now();
    final currentMonthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';

    // Archive current month before clearing
    final monthExpenses = currentExpenses.where((e) => e.monthKey == currentMonthKey).toList();
    final totalSpent = monthExpenses.fold(0.0, (sum, e) => sum + e.amount);
    await archiveMonthSettlement({
      'monthKey': currentMonthKey,
      'date': now.toIso8601String(),
      'totalSpent': totalSpent,
      'expenseCount': monthExpenses.length,
      'settledBy': getLoggedInMember()?.name ?? 'Admin',
    });

    // Clear ALL expenses completely so no demo transactions remain!
    await saveExpenses([]);

    // Clear all overspend payments and custom payments across all months
    final allKeys = _prefs.getKeys().where((k) => k.startsWith(_keyOverspendPayments) || k.startsWith(_keyCustomPayments)).toList();
    for (final k in allKeys) {
      await _prefs.remove(k);
    }
    notifyListeners();
  }

  // --- Requirement 17: Dedicated Clear All Transactions ---
  Future<void> clearAllExpenses() async {
    await saveExpenses([]);
    final allKeys = _prefs.getKeys().where((k) => k.startsWith(_keyOverspendPayments) || k.startsWith(_keyCustomPayments)).toList();
    for (final k in allKeys) {
      await _prefs.remove(k);
    }
    notifyListeners();
  }

  // --- Extra Custom Budget Top-Ups (Admin) ---
  List<Map<String, dynamic>> getExtraBudgets([String? monthKey]) {
    final raw = _prefs.getString(_keyExtraBudgets);
    if (raw == null) return [];
    try {
      final deleted = getDeletedExtraBudgetIds();
      final list = (jsonDecode(raw) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((e) => !deleted.contains(e['id']?.toString()))
          .toList();
      if (monthKey != null) {
        return list.where((e) => e['monthKey'] == monthKey).toList();
      }
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<void> saveExtraBudgets(List<Map<String, dynamic>> items) async {
    await _prefs.setString(_keyExtraBudgets, jsonEncode(items));
    notifyListeners();
  }

  Future<void> addExtraBudget({
    required String monthKey,
    required double amount,
    required String description,
    String? createdBy,
  }) async {
    final current = getExtraBudgets();
    final now = DateTime.now();
    final entry = {
      'id': 'eb_${now.microsecondsSinceEpoch}_${current.length}',
      'monthKey': monthKey,
      'amount': amount,
      'description': description,
      'date': now.toIso8601String(),
      'createdBy': createdBy ?? 'Admin',
      'lastUpdated': now.toUtc().toIso8601String(),
    };
    await saveExtraBudgets([...current, entry]);
  }

  Future<void> deleteExtraBudget(String id) async {
    final deleted = getDeletedExtraBudgetIds()..add(id);
    await _prefs.setStringList(_keyDeletedExtraBudgetIds, deleted.toList());
    final current = getExtraBudgets();
    final updated = current.where((e) => e['id'] != id).toList();
    await saveExtraBudgets(updated);
  }

  double getTotalExtraBudget(String monthKey) {
    final list = getExtraBudgets(monthKey);
    return list.fold(0.0, (sum, e) => sum + ((e['amount'] as num?)?.toDouble() ?? 0.0));
  }

  // --- Clear All Fake/Demo Data (Expenses, Shopping, Chore Logs) ---
  Future<void> clearAllDemoData() async {
    await saveExpenses([]);
    await saveShopping([]);
    await resetChoreHistory();
    final allKeys = _prefs.getKeys().where((k) =>
      k.startsWith(_keyOverspendPayments) ||
      k.startsWith(_keyCustomPayments) ||
      k.startsWith(_keyForwardedBalances)
    ).toList();
    for (final k in allKeys) {
      await _prefs.remove(k);
    }
    notifyListeners();
  }

  // --- Requirement 21: Chore History & Logbook Reset ---
  Future<void> resetChoreHistory() async {
    await _prefs.remove(_keyChoreLogs);
    await _prefs.remove(_keyDutySwaps);

    // Remove all chore done keys
    final keys = _prefs.getKeys().where((k) => k.startsWith(_keyChoreDone) || k.startsWith(_keyDutyCoverages)).toList();
    for (final k in keys) {
      await _prefs.remove(k);
    }
    notifyListeners();
  }

  // --- Requirement 21: Factory Reset (Keep Catalogue Products & PNG Assets) ---
  Future<void> factoryResetKeepCatalogueAndAssets() async {
    // 1. Preserve catalogue items and recently used products
    final preservedCatalogue = getCatalogue();
    final preservedRecentlyUsed = _prefs.getStringList(_keyRecentlyUsed);

    // 2. Clear all keys
    final allKeys = _prefs.getKeys().toList();
    for (final k in allKeys) {
      await _prefs.remove(k);
    }
    _cachedCatalogue = null;

    // 3. Restore preserved catalogue data
    if (preservedCatalogue.isNotEmpty) {
      await _persistCatalogueList(preservedCatalogue);
    }
    if (preservedRecentlyUsed != null) {
      await _prefs.setStringList(_keyRecentlyUsed, preservedRecentlyUsed);
    }

    // 4. Re-seed initial company settings
    await _seedMaxwinDataIfEmpty();
    notifyListeners();
  }

  // --- Local Offline Snapshot Backup & Recovery Vault ---
  Future<bool> createLocalSnapshotBackup() async {
    final json = exportAccommodationJson();
    await _prefs.setString(_keyLocalSnapshotBackup, json);
    await _prefs.setString(_keyLocalSnapshotTime, DateTime.now().toIso8601String());
    notifyListeners();
    return true;
  }

  String? getLocalSnapshotTime() {
    return _prefs.getString(_keyLocalSnapshotTime);
  }

  bool hasLocalSnapshot() {
    return _prefs.containsKey(_keyLocalSnapshotBackup) && (_prefs.getString(_keyLocalSnapshotBackup)?.isNotEmpty ?? false);
  }

  String? getLocalSnapshotJson() {
    return _prefs.getString(_keyLocalSnapshotBackup);
  }

  Future<bool> restoreLocalSnapshotBackup() async {
    final raw = _prefs.getString(_keyLocalSnapshotBackup);
    if (raw == null || raw.isEmpty) return false;
    return await mergeAccommodationJson(raw, isAuthoritativeRestore: true);
  }

  // --- Requirement 1: Multi-Device Cloud Sync Data Exporter & Importer ---
  Map<String, String> getUploadedImageHashes() {
    final raw = _prefs.getString(_keyUploadedImgHashes);
    if (raw == null) return {};
    try {
      return Map<String, String>.from(jsonDecode(raw) as Map);
    } catch (_) {
      return {};
    }
  }

  Future<void> saveUploadedImageHashes(Map<String, String> map) async {
    await _prefs.setString(_keyUploadedImgHashes, jsonEncode(map));
  }

  String exportAccommodationJson({
    String? overrideTimestamp,
    bool externalizeImages = false,
    Map<String, Map<String, String>>? outExternalImages,
  }) {
    // 1. Chore Done Checkboxes Map (all dates and duties)
    final choreDoneMap = <String, bool>{};
    final choreTimesMap = <String, String>{};
    for (final k in _prefs.getKeys().where((k) => k.startsWith(_keyChoreDone))) {
      if (k.endsWith('_time')) {
        final suffix = k.substring(_keyChoreDone.length, k.length - 5);
        final val = _prefs.getString(k);
        if (val != null) choreTimesMap[suffix] = val;
      } else {
        final suffix = k.replaceFirst(_keyChoreDone, '');
        choreDoneMap[suffix] = _prefs.getBool(k) ?? false;
      }
    }

    // 2. Duty Coverages Map (all dates and duties)
    final dutyCoveragesMap = <String, String>{};
    for (final k in _prefs.getKeys().where((k) => k.startsWith(_keyDutyCoverages))) {
      final suffix = k.replaceFirst(_keyDutyCoverages, '');
      final val = _prefs.getString(k);
      if (val != null && val.isNotEmpty) dutyCoveragesMap[suffix] = val;
    }

    // 3. Overspend Settlement Payments Map (all months)
    final overspendPaymentsMap = <String, dynamic>{};
    for (final k in _prefs.getKeys().where((k) => k.startsWith(_keyOverspendPayments))) {
      final suffix = k.replaceFirst(_keyOverspendPayments, '');
      final raw = _prefs.getString(k);
      if (raw != null) {
        try {
          overspendPaymentsMap[suffix] = jsonDecode(raw);
        } catch (_) {}
      }
    }

    // 4. Custom Payments Map (all months)
    final customPaymentsMap = <String, dynamic>{};
    for (final k in _prefs.getKeys().where((k) => k.startsWith(_keyCustomPayments))) {
      final suffix = k.replaceFirst(_keyCustomPayments, '');
      final raw = _prefs.getString(k);
      if (raw != null) {
        try {
          customPaymentsMap[suffix] = jsonDecode(raw);
        } catch (_) {}
      }
    }

    // 5. Forwarded Balances Map (all months)
    final forwardedBalancesMap = <String, dynamic>{};
    for (final k in _prefs.getKeys().where((k) => k.startsWith(_keyForwardedBalances))) {
      final suffix = k.replaceFirst(_keyForwardedBalances, '');
      final raw = _prefs.getString(k);
      if (raw != null) {
        try {
          forwardedBalancesMap[suffix] = jsonDecode(raw);
        } catch (_) {}
      }
    }

    // Auto-convert any local file paths in catalogue to base64 so other devices receive real images!
    final rawCatalogue = getCatalogue();
    bool catalogueMigrated = false;
    final processedCatalogue = rawCatalogue.map((c) {
      if (c.customImagePath != null &&
          !c.customImagePath!.startsWith('data:image') &&
          !c.customImagePath!.startsWith('cloud_img:') &&
          !c.customImagePath!.startsWith('http')) {
        if (!kIsWeb) {
          try {
            final f = io.File(c.customImagePath!);
            if (f.existsSync()) {
              final bytes = f.readAsBytesSync();
              catalogueMigrated = true;
              return c.copyWith(
                customImagePath: 'data:image/png;base64,${base64Encode(bytes)}',
                lastUpdated: DateTime.now().toIso8601String(),
              );
            }
          } catch (_) {}
        }
      }
      return c;
    }).toList();
    if (catalogueMigrated) {
      _persistCatalogueList(processedCatalogue);
    }

    // Auto-convert any local member photo paths to base64 so other devices receive real member avatars!
    final rawMembers = getMembers();
    bool membersMigrated = false;
    final processedMembers = rawMembers.map((m) {
      if (m.photoPath != null &&
          !m.photoPath!.startsWith('data:image') &&
          !m.photoPath!.startsWith('cloud_img:') &&
          !m.photoPath!.startsWith('http')) {
        if (!kIsWeb) {
          try {
            final f = io.File(m.photoPath!);
            if (f.existsSync()) {
              final bytes = f.readAsBytesSync();
              membersMigrated = true;
              return m.copyWith(
                photoPath: 'data:image/png;base64,${base64Encode(bytes)}',
                lastUpdated: DateTime.now().toIso8601String(),
              );
            }
          } catch (_) {}
        }
      }
      return m;
    }).toList();
    if (membersMigrated) {
      _prefs.setString(_keyMembers, jsonEncode(processedMembers.map((m) => m.toJson()).toList()));
    }

    // Build hash -> catalogue key map to avoid duplicate image uploads for Shopping items
    final Map<String, String> hashToCatKey = {};
    final exportCatalogue = processedCatalogue.map((c) {
      if (externalizeImages && c.customImagePath != null && c.customImagePath!.startsWith('data:image')) {
        final hash = ImageOptimizer.computeImageHash(c.customImagePath!);
        final key = 'cat_${c.id}';
        hashToCatKey[hash] = key;
        if (outExternalImages != null) {
          outExternalImages[key] = {'hash': hash, 'data': c.customImagePath!};
        }
        return c.copyWith(customImagePath: 'cloud_img:$key:$hash');
      }
      return c;
    }).toList();

    final exportMembers = processedMembers.map((m) {
      if (externalizeImages && m.photoPath != null && m.photoPath!.startsWith('data:image')) {
        final hash = ImageOptimizer.computeImageHash(m.photoPath!);
        final key = 'mem_${m.id}';
        if (outExternalImages != null) {
          outExternalImages[key] = {'hash': hash, 'data': m.photoPath!};
        }
        return m.copyWith(photoPath: 'cloud_img:$key:$hash');
      }
      return m;
    }).toList();

    final exportShopping = getShopping().map((s) {
      if (externalizeImages && s.imagePath != null && s.imagePath!.startsWith('data:image')) {
        final hash = ImageOptimizer.computeImageHash(s.imagePath!);
        final key = hashToCatKey[hash] ?? 'shop_${s.id}';
        if (outExternalImages != null && !outExternalImages.containsKey(key)) {
          outExternalImages[key] = {'hash': hash, 'data': s.imagePath!};
        }
        return s.copyWith(imagePath: 'cloud_img:$key:$hash');
      }
      return s;
    }).toList();

    final payload = {
      'version': '2.0',
      'timestamp': overrideTimestamp ?? DateTime.now().toIso8601String(),
      'settings': getSettings().toJson(),
      'members': exportMembers.map((m) => m.toJson()).toList(),
      'deletedMemberIds': getDeletedMemberIds().toList(),
      'expenses': getExpenses().map((e) => e.toJson()).toList(),
      'deletedExpenseIds': getDeletedExpenseIds().toList(),
      'shopping': exportShopping.map((s) => s.toJson()).toList(),
      'deletedShoppingIds': getDeletedShoppingIds().toList(),
      'recentlyUsed': getRecentlyUsed(),
      'catalogue': exportCatalogue.map((c) => c.toJson()).toList(),
      'deletedCatalogueIds': getDeletedCatalogueIds().toList(),
      'notes': getStickyNotes().map((n) => n.toJson()).toList(),
      'deletedNoteIds': getDeletedStickyNoteIds().toList(),
      'tasks': getTasks().map((t) => t.toJson()).toList(),
      'swaps': getDutySwaps().map((s) => s.toJson()).toList(),
      'choreLogs': getChoreLogs().map((l) => l.toJson()).toList(),
      'choreDone': choreDoneMap,
      'choreTimes': choreTimesMap,
      'dutyCoverages': dutyCoveragesMap,
      'lastGasPurchaseDate': _prefs.getString(_keyLastGasPurchaseDate),
      'gasLifespanDays': _prefs.getInt(_keyGasLifespanDays),
      'overspendPayments': overspendPaymentsMap,
      'overspendPaymentTimes': getOverspendPaymentTimes(),
      'customPayments': customPaymentsMap,
      'customPaymentTimes': getCustomPaymentTimes(),
      'forwardedBalances': forwardedBalancesMap,
      'forwardedBalanceTimes': getForwardedBalanceTimes(),
      'extraBudgets': getExtraBudgets(),
      'deletedExtraBudgetIds': getDeletedExtraBudgetIds().toList(),
      'archivedSettlements': getArchivedSettlements(),
      'deletedArchivedSettlementTimes': getDeletedArchivedSettlementTimes(),
      'memberPaymentHistory': getMemberPaymentHistory(),
      'deletedPaymentIds': getDeletedPaymentIds().toList(),
      'openingClearedMembers': getOpeningClearedMemberIds().toList(),
      'trashItems': getTrashItems(),
      'weeklyStaples': getWeeklyStaples(),
    };
    return jsonEncode(payload);
  }

  /// Intelligently merges remote cloud JSON with local storage state
  Future<bool> mergeAccommodationJson(String jsonStr, {bool isAuthoritativeRestore = false}) async {
    try {
      final map = jsonDecode(jsonStr) as Map<String, dynamic>;
      final nowIso = DateTime.now().toIso8601String();

      if (isAuthoritativeRestore) {
        // --- AUTHORITATIVE RESTORATION MODE ---
        // Overwrites local state deterministically with the restored snapshot

        // 1. Tombstones
        final delExpenses = map['deletedExpenseIds'] is List
            ? (map['deletedExpenseIds'] as List).map((e) => e.toString()).toList()
            : <String>[];
        await _prefs.setStringList(_keyDeletedExpenseIds, delExpenses);

        final delShopping = map['deletedShoppingIds'] is List
            ? (map['deletedShoppingIds'] as List).map((s) => s.toString()).toList()
            : <String>[];
        await _prefs.setStringList(_keyDeletedShoppingIds, delShopping);

        final delMembers = map['deletedMemberIds'] is List
            ? (map['deletedMemberIds'] as List).map((m) => m.toString()).toList()
            : <String>[];
        await _prefs.setStringList(_keyDeletedMemberIds, delMembers);

        final delCat = map['deletedCatalogueIds'] is List
            ? (map['deletedCatalogueIds'] as List).map((c) => c.toString()).toList()
            : <String>[];
        await _prefs.setStringList(_keyDeletedCatalogueIds, delCat);

        final delNotes = map['deletedNoteIds'] is List
            ? (map['deletedNoteIds'] as List).map((n) => n.toString()).toList()
            : <String>[];
        await _prefs.setStringList(_keyDeletedNoteIds, delNotes);

        // 2. Members (Stamp now so remote background poll will not revert them)
        if (map.containsKey('members') && map['members'] is List) {
          final members = (map['members'] as List)
              .map((m) => Member.fromJson(Map<String, dynamic>.from(m as Map)).copyWith(lastUpdated: nowIso))
              .toList();
          await _prefs.setString(_keyMembers, jsonEncode(members.map((m) => m.toJson()).toList()));
        }

        // 3. Catalogue (Stamp now so remote background poll will not revert them)
        if (map.containsKey('catalogue') && map['catalogue'] is List) {
          final items = (map['catalogue'] as List)
              .map((c) => CatalogueItem.fromJson(Map<String, dynamic>.from(c as Map)).copyWith(lastUpdated: nowIso))
              .toList();
          await _persistCatalogueList(items);
        }

        // 4. Expenses
        if (map.containsKey('expenses') && map['expenses'] is List) {
          final expenses = (map['expenses'] as List)
              .map((e) => ExpenseItem.fromJson(Map<String, dynamic>.from(e as Map)))
              .toList();
          await _prefs.setString(_keyExpenses, jsonEncode(expenses.map((e) => e.toJson()).toList()));
        }

        // 5. Shopping List
        if (map.containsKey('shopping') && map['shopping'] is List) {
          final shopping = (map['shopping'] as List)
              .map((s) => ShoppingItem.fromJson(Map<String, dynamic>.from(s as Map)))
              .toList();
          await _prefs.setString(_keyShopping, jsonEncode(shopping.map((s) => s.toJson()).toList()));
        }

        // 6. Chore Logs & History
        if (map.containsKey('choreLogs') && map['choreLogs'] is List) {
          final logs = (map['choreLogs'] as List)
              .map((l) => ChoreLog.fromJson(Map<String, dynamic>.from(l as Map)))
              .toList();
          await _prefs.setString(_keyChoreLogs, jsonEncode(logs.map((l) => l.toJson()).toList()));
        }

        // 7. Chore Done & Chore Times
        if (map.containsKey('choreDone') && map['choreDone'] is Map) {
          final doneMap = Map<String, dynamic>.from(map['choreDone'] as Map);
          for (final entry in doneMap.entries) {
            await _prefs.setBool('$_keyChoreDone${entry.key}', entry.value == true);
          }
        }
        if (map.containsKey('choreTimes') && map['choreTimes'] is Map) {
          final timesMap = Map<String, dynamic>.from(map['choreTimes'] as Map);
          for (final entry in timesMap.entries) {
            await _prefs.setString('$_keyChoreDone${entry.key}_time', entry.value.toString());
          }
        }

        // 9. Sticky Notes
        if (map.containsKey('notes') && map['notes'] is List) {
          final notes = (map['notes'] as List)
              .map((n) => StickyNote.fromJson(Map<String, dynamic>.from(n as Map)))
              .toList();
          await _prefs.setString(_keyStickyNotes, jsonEncode(notes.map((n) => n.toJson()).toList()));
        }

        // 10. Cooking Gas Tracker
        if (map.containsKey('lastGasPurchaseDate') && map['lastGasPurchaseDate'] is String) {
          await _prefs.setString(_keyLastGasPurchaseDate, map['lastGasPurchaseDate'] as String);
        }
        if (map.containsKey('gasLifespanDays') && map['gasLifespanDays'] is int) {
          await _prefs.setInt(_keyGasLifespanDays, map['gasLifespanDays'] as int);
        }

        // 11. Company Settings
        if (map.containsKey('settings') && map['settings'] is Map) {
          final restoredSettings = CompanySettings.fromJson(Map<String, dynamic>.from(map['settings'] as Map))
              .copyWith(lastUpdated: nowIso);
          await saveSettingsSilently(restoredSettings);
        }

        // 12. Extra Custom Budgets, Settlement Ledgers & Payment History
        if (map.containsKey('overspendPayments') && map['overspendPayments'] is Map) {
          for (final k in _prefs.getKeys().where((k) => k.startsWith(_keyOverspendPayments)).toList()) {
            await _prefs.remove(k);
          }
          final remoteOverspend = Map<String, dynamic>.from(map['overspendPayments'] as Map);
          for (final entry in remoteOverspend.entries) {
            if (entry.value is Map) {
              final clean = Map<String, dynamic>.from(entry.value as Map).map((k, v) => MapEntry(k, v == true));
              await _prefs.setString('$_keyOverspendPayments${entry.key}', jsonEncode(clean));
            }
          }
        }
        if (map.containsKey('overspendPaymentTimes') && map['overspendPaymentTimes'] is Map) {
          final times = Map<String, dynamic>.from(map['overspendPaymentTimes'] as Map)
              .map((k, v) => MapEntry(k, v.toString()));
          await _prefs.setString(_keyOverspendPaymentTimes, jsonEncode(times));
        }
        if (map.containsKey('customPayments') && map['customPayments'] is Map) {
          for (final k in _prefs.getKeys().where((k) => k.startsWith(_keyCustomPayments)).toList()) {
            await _prefs.remove(k);
          }
          final remoteCustom = Map<String, dynamic>.from(map['customPayments'] as Map);
          for (final entry in remoteCustom.entries) {
            if (entry.value is Map) {
              final clean = <String, double>{};
              (entry.value as Map).forEach((k, v) {
                if (v is num) clean[k.toString()] = v.toDouble();
              });
              await _prefs.setString('$_keyCustomPayments${entry.key}', jsonEncode(clean));
            }
          }
        }
        if (map.containsKey('customPaymentTimes') && map['customPaymentTimes'] is Map) {
          final times = Map<String, dynamic>.from(map['customPaymentTimes'] as Map)
              .map((k, v) => MapEntry(k, v.toString()));
          await _prefs.setString(_keyCustomPaymentTimes, jsonEncode(times));
        }
        if (map.containsKey('forwardedBalances') && map['forwardedBalances'] is Map) {
          for (final k in _prefs.getKeys().where((k) => k.startsWith(_keyForwardedBalances)).toList()) {
            await _prefs.remove(k);
          }
          final remoteFwd = Map<String, dynamic>.from(map['forwardedBalances'] as Map);
          for (final entry in remoteFwd.entries) {
            if (entry.value is Map) {
              final clean = <String, double>{};
              (entry.value as Map).forEach((k, v) {
                if (v is num) clean[k.toString()] = v.toDouble();
              });
              await _prefs.setString('$_keyForwardedBalances${entry.key}', jsonEncode(clean));
            }
          }
        }
        if (map.containsKey('forwardedBalanceTimes') && map['forwardedBalanceTimes'] is Map) {
          final times = Map<String, dynamic>.from(map['forwardedBalanceTimes'] as Map)
              .map((k, v) => MapEntry(k, v.toString()));
          await _prefs.setString(_keyForwardedBalanceTimes, jsonEncode(times));
        }
        if (map.containsKey('archivedSettlements') && map['archivedSettlements'] is List) {
          final items = (map['archivedSettlements'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          await _prefs.setString(_keyArchivedSettlements, jsonEncode(items));
        }
        if (map.containsKey('deletedArchivedSettlementTimes') && map['deletedArchivedSettlementTimes'] is Map) {
          final times = Map<String, dynamic>.from(map['deletedArchivedSettlementTimes'] as Map)
              .map((k, v) => MapEntry(k, v.toString()));
          await _prefs.setString(_keyDeletedArchivedSettlementTimes, jsonEncode(times));
        }
        if (map.containsKey('deletedExtraBudgetIds') && map['deletedExtraBudgetIds'] is List) {
          await _prefs.setStringList(
            _keyDeletedExtraBudgetIds,
            (map['deletedExtraBudgetIds'] as List).map((e) => e.toString()).toList(),
          );
        }
        if (map.containsKey('extraBudgets') && map['extraBudgets'] is List) {
          final items = (map['extraBudgets'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          await _prefs.setString(_keyExtraBudgets, jsonEncode(items));
        }
        if (map.containsKey('memberPaymentHistory') && map['memberPaymentHistory'] is List) {
          final items = (map['memberPaymentHistory'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          await _prefs.setString(_keyMemberPaymentHistory, jsonEncode(items));
        }
        if (map.containsKey('deletedPaymentIds') && map['deletedPaymentIds'] is List) {
          await _prefs.setStringList(_keyDeletedPaymentIds, (map['deletedPaymentIds'] as List).map((e) => e.toString()).toList());
        }
        if (map.containsKey('openingClearedMembers') && map['openingClearedMembers'] is List) {
          await _prefs.setStringList(_keyOpeningClearedMembers, (map['openingClearedMembers'] as List).map((e) => e.toString()).toList());
        }
        if (map.containsKey('trashItems') && map['trashItems'] is List) {
          final items = (map['trashItems'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          await _prefs.setString(_keyTrashItems, jsonEncode(items));
        }
        if (map.containsKey('weeklyStaples') && map['weeklyStaples'] is List) {
          final items = (map['weeklyStaples'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
          await _prefs.setString(_keyWeeklyStaples, jsonEncode(items));
        }

        notifyListeners();
        return true;
      }

      // 1. Process deleted IDs first so deleted items stay deleted across devices
      final localDeletedExpenses = getDeletedExpenseIds();
      if (map.containsKey('deletedExpenseIds') && map['deletedExpenseIds'] is List) {
        final remoteDeleted = (map['deletedExpenseIds'] as List).map((e) => e.toString()).toSet();
        localDeletedExpenses.addAll(remoteDeleted);
        await _prefs.setStringList(_keyDeletedExpenseIds, localDeletedExpenses.toList());
      }

      final localDeletedShopping = getDeletedShoppingIds();
      if (map.containsKey('deletedShoppingIds') && map['deletedShoppingIds'] is List) {
        final remoteDeleted = (map['deletedShoppingIds'] as List).map((s) => s.toString()).toSet();
        localDeletedShopping.addAll(remoteDeleted);
        await _prefs.setStringList(_keyDeletedShoppingIds, localDeletedShopping.toList());
      }

      final localDeletedMembers = getDeletedMemberIds();
      if (map.containsKey('deletedMemberIds') && map['deletedMemberIds'] is List) {
        final remoteDeleted = (map['deletedMemberIds'] as List).map((m) => m.toString()).toSet();
        localDeletedMembers.addAll(remoteDeleted);
        await _prefs.setStringList(_keyDeletedMemberIds, localDeletedMembers.toList());
      }

      final localDeletedCatalogue = getDeletedCatalogueIds();
      if (map.containsKey('deletedCatalogueIds') && map['deletedCatalogueIds'] is List) {
        final remoteDeleted = (map['deletedCatalogueIds'] as List).map((c) => c.toString()).toSet();
        localDeletedCatalogue.addAll(remoteDeleted);
        await _prefs.setStringList(_keyDeletedCatalogueIds, localDeletedCatalogue.toList());
      }

      final localDeletedNotes = getDeletedStickyNoteIds();
      if (map.containsKey('deletedNoteIds') && map['deletedNoteIds'] is List) {
        final remoteDeleted = (map['deletedNoteIds'] as List).map((n) => n.toString()).toSet();
        localDeletedNotes.addAll(remoteDeleted);
        await _prefs.setStringList(_keyDeletedNoteIds, localDeletedNotes.toList());
      }

      // 2. Merge Expenses (Union by ID, respect deletions, never lose new transactions)
      if (map.containsKey('expenses') && map['expenses'] is List) {
        final remoteExpenses = (map['expenses'] as List)
            .map((e) => ExpenseItem.fromJson(Map<String, dynamic>.from(e as Map)))
            .toList();

        final localExpenses = getExpenses();
        final expenseMap = <String, ExpenseItem>{};

        for (final e in localExpenses) {
          if (!localDeletedExpenses.contains(e.id)) {
            expenseMap[e.id] = e;
          }
        }

        for (final remote in remoteExpenses) {
          if (localDeletedExpenses.contains(remote.id)) continue;

          if (!expenseMap.containsKey(remote.id)) {
            expenseMap[remote.id] = remote;
          } else {
            final local = expenseMap[remote.id]!;
            if (remote.isSettled && !local.isSettled) {
              expenseMap[remote.id] = local.copyWith(isSettled: true);
            }
          }
        }

        final mergedExpenses = expenseMap.values.toList()
          ..sort((a, b) => b.date.compareTo(a.date));
        await _prefs.setString(_keyExpenses, jsonEncode(mergedExpenses.map((e) => e.toJson()).toList()));
      }

      // 3. Merge Shopping List (Union by ID, preserve in-cart and purchased statuses)
      if (map.containsKey('shopping') && map['shopping'] is List) {
        final remoteShopping = (map['shopping'] as List)
            .map((s) => ShoppingItem.fromJson(Map<String, dynamic>.from(s as Map)))
            .toList();

        final localShopping = getShopping();
        final shoppingMap = <String, ShoppingItem>{};

        for (final s in localShopping) {
          if (s.id.startsWith('s')) {
            final num = int.tryParse(s.id.substring(1));
            if (num != null && num <= 10) continue;
          }
          if (!localDeletedShopping.contains(s.id)) {
            shoppingMap[s.id] = s;
          }
        }

        // Build lookup map of existing local catalogue images by ID & hash so shopping items resolve locally
        final localCatById = <String, String>{};
        for (final c in getCatalogue()) {
          if (c.customImagePath != null && c.customImagePath!.startsWith('data:image')) {
            localCatById['cat_${c.id}'] = c.customImagePath!;
          }
        }

        for (final remote in remoteShopping) {
          if (remote.id.startsWith('s')) {
            final num = int.tryParse(remote.id.substring(1));
            if (num != null && num <= 10) continue;
          }
          if (localDeletedShopping.contains(remote.id)) continue;

          ShoppingItem resolvedRemote = remote;
          if (remote.imagePath != null && remote.imagePath!.startsWith('cloud_img:')) {
            final parts = remote.imagePath!.split(':');
            if (parts.length >= 2 && localCatById.containsKey(parts[1])) {
              resolvedRemote = remote.copyWith(imagePath: localCatById[parts[1]]);
            }
          }

          if (!shoppingMap.containsKey(remote.id)) {
            shoppingMap[remote.id] = resolvedRemote;
          } else {
            final local = shoppingMap[remote.id]!;
            final keepLocalImg = (local.imagePath != null && local.imagePath!.startsWith('data:image'))
                ? local.imagePath
                : resolvedRemote.imagePath;
            shoppingMap[remote.id] = local.copyWith(
              isInCart: local.isInCart || remote.isInCart,
              isBought: local.isBought || remote.isBought,
              imagePath: keepLocalImg,
            );
          }
        }

        final mergedShopping = shoppingMap.values.toList();
        await _prefs.setString(_keyShopping, jsonEncode(mergedShopping.map((s) => s.toJson()).toList()));
      }

      // 4. Merge Recently Used Shopping
      if (map.containsKey('recentlyUsed') && map['recentlyUsed'] is List) {
        final remoteUsed = (map['recentlyUsed'] as List).map((e) => e.toString()).toList();
        final localUsed = getRecentlyUsed();
        final merged = <String>{...remoteUsed, ...localUsed}.take(25).toList();
        await _prefs.setStringList(_keyRecentlyUsed, merged);
      }

      // 5. Merge Chore Logs
      final Map<String, ChoreLog> mergedLogMap = {};
      for (final l in getChoreLogs()) {
        mergedLogMap['${l.dateStr}_${l.dutyName}'] = l;
      }
      if (map.containsKey('choreLogs') && map['choreLogs'] is List) {
        final remoteLogs = (map['choreLogs'] as List)
            .map((l) => ChoreLog.fromJson(Map<String, dynamic>.from(l as Map)))
            .toList();

        for (final r in remoteLogs) {
          final key = '${r.dateStr}_${r.dutyName}';
          final existing = mergedLogMap[key];
          if (existing == null || r.timestamp.isAfter(existing.timestamp)) {
            mergedLogMap[key] = r;
          }
        }
      }

      // 6. Merge Chore Done Checkboxes (Daily tasks across all devices with timestamp resolution)
      if (map.containsKey('choreDone') && map['choreDone'] is Map) {
        final remoteDone = Map<String, dynamic>.from(map['choreDone'] as Map);
        final remoteTimes = map.containsKey('choreTimes') && map['choreTimes'] is Map
            ? Map<String, dynamic>.from(map['choreTimes'] as Map)
            : <String, dynamic>{};

        for (final entry in remoteDone.entries) {
          final isDone = entry.value == true;
          final key = entry.key;
          final localDoneKey = '$_keyChoreDone$key';
          final localTimeKey = '${localDoneKey}_time';

          final localHasKey = _prefs.containsKey(localDoneKey);
          final localTimeStr = _prefs.getString(localTimeKey);
          final remoteTimeStr = remoteTimes[key] as String?;

          if (!localHasKey) {
            await _prefs.setBool(localDoneKey, isDone);
            if (remoteTimeStr != null) {
              await _prefs.setString(localTimeKey, remoteTimeStr);
            }
          } else if (remoteTimeStr != null && localTimeStr != null) {
            final remoteTime = DateTime.tryParse(remoteTimeStr);
            final localTime = DateTime.tryParse(localTimeStr);
            if (remoteTime != null && localTime != null) {
              if (remoteTime.isAfter(localTime)) {
                await _prefs.setBool(localDoneKey, isDone);
                await _prefs.setString(localTimeKey, remoteTimeStr);
              }
            }
          } else if (localTimeStr == null && remoteTimeStr != null) {
            await _prefs.setBool(localDoneKey, isDone);
            await _prefs.setString(localTimeKey, remoteTimeStr);
          } else if (localTimeStr == null && remoteTimeStr == null && isDone) {
            await _prefs.setBool(localDoneKey, true);
          }
        }
      }

      // Prune stale ChoreLogs if the corresponding choreDone flag was explicitly unticked AFTER log timestamp
      const dutyNameToKey = {
        'Kitchen Cleaning': 'kitchen',
        'Kitchen': 'kitchen',
        'Bathroom 1 Deep Clean': 'bath1',
        'Bathroom 1 Cleaning': 'bath1',
        'Bathroom 2 Deep Clean': 'bath2',
        'Bathroom 2 Cleaning': 'bath2',
        'Room 1 Weekly Clean': 'room1',
        'Room 1 Cleaning': 'room1',
        'Room 2 Weekly Clean': 'room2',
        'Room 2 Cleaning': 'room2',
        'Room 3 Weekly Clean': 'room3',
        'Room 3 Cleaning': 'room3',
      };
      mergedLogMap.removeWhere((k, log) {
        final dKey = dutyNameToKey[log.dutyName];
        if (dKey == null) return false;
        final fullKey = '$_keyChoreDone${log.dateStr}_$dKey';
        if (!_prefs.containsKey(fullKey)) return false;
        final doneVal = _prefs.getBool(fullKey) ?? false;
        if (doneVal) return false;
        final timeStr = _prefs.getString('${fullKey}_time');
        final untickTime = timeStr != null ? DateTime.tryParse(timeStr) : null;
        return untickTime != null && !untickTime.isBefore(log.timestamp);
      });
      final mergedLogs = mergedLogMap.values.toList()
        ..sort((a, b) => b.timestamp.compareTo(a.timestamp));
      await _prefs.setString(_keyChoreLogs, jsonEncode(mergedLogs.take(100).map((l) => l.toJson()).toList()));

      // 7. Merge Duty Standby Coverages
      if (map.containsKey('dutyCoverages') && map['dutyCoverages'] is Map) {
        final remoteCov = Map<String, dynamic>.from(map['dutyCoverages'] as Map);
        for (final entry in remoteCov.entries) {
          if (entry.value is String && (entry.value as String).isNotEmpty) {
            await _prefs.setString('$_keyDutyCoverages${entry.key}', entry.value as String);
          }
        }
      }

      // 8. Merge Duty Swaps
      if (map.containsKey('swaps') && map['swaps'] is List) {
        final remoteSwaps = (map['swaps'] as List)
            .map((s) => DutySwap.fromJson(Map<String, dynamic>.from(s as Map)))
            .toList();
        final localSwaps = getDutySwaps();
        final swapMap = <String, DutySwap>{};
        for (final s in localSwaps) {
          swapMap[s.id] = s;
        }
        for (final r in remoteSwaps) {
          final existing = swapMap[r.id];
          if (existing == null || existing.status == 'pending') {
            swapMap[r.id] = r;
          }
        }
        await saveDutySwaps(swapMap.values.toList());
      }

      // 9. Merge Sticky Notes / Whiteboard
      if (map.containsKey('notes') && map['notes'] is List) {
        final remoteNotes = (map['notes'] as List)
            .map((n) => StickyNote.fromJson(Map<String, dynamic>.from(n as Map)))
            .toList();

        final localNotes = getStickyNotes();
        final noteMap = <String, StickyNote>{};

        for (final n in localNotes) {
          if (!localDeletedNotes.contains(n.id)) {
            noteMap[n.id] = n;
          }
        }

        for (final r in remoteNotes) {
          if (localDeletedNotes.contains(r.id)) continue;
          final lower = r.text.toLowerCase();
          if (r.id == 'sn1' || r.id == 'sn2' || r.id == 'n1' || r.id == 'n2' || r.id == 'note1' || r.id == 'note2' ||
              lower.contains('ac filter') ||
              lower.contains('welcome to maxwin') ||
              lower.contains('demo notice') ||
              lower.contains('plumbing inspection') ||
              lower.contains('cleaning duty rotation')) {
            localDeletedNotes.add(r.id);
            continue;
          }
          if (!noteMap.containsKey(r.id)) {
            noteMap[r.id] = r;
          }
        }
        await _prefs.setStringList(_keyDeletedNoteIds, localDeletedNotes.toList());

        final mergedNotes = noteMap.values.toList()
          ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
        await _prefs.setString(_keyStickyNotes, jsonEncode(mergedNotes.map((n) => n.toJson()).toList()));
      }

      // 10. Merge Tasks
      if (map.containsKey('tasks') && map['tasks'] is List) {
        final remoteTasks = (map['tasks'] as List)
            .map((t) => TaskItem.fromJson(Map<String, dynamic>.from(t as Map)))
            .toList();
        final localTasks = getTasks();
        final taskMap = <String, TaskItem>{};
        for (final t in localTasks) {
          taskMap[t.id] = t;
        }
        for (final r in remoteTasks) {
          taskMap[r.id] = r;
        }
        await _prefs.setString(_keyTasks, jsonEncode(taskMap.values.map((t) => t.toJson()).toList()));
      }

      // 11. Merge Cooking Gas Cylinder Tracker
      if (map.containsKey('lastGasPurchaseDate') && map['lastGasPurchaseDate'] is String) {
        final remoteDateStr = map['lastGasPurchaseDate'] as String;
        final remoteDate = DateTime.tryParse(remoteDateStr);
        if (remoteDate != null) {
          final localStored = _prefs.getString(_keyLastGasPurchaseDate);
          final localDate = localStored != null ? DateTime.tryParse(localStored) : null;
          if (localDate == null || remoteDate.isAfter(localDate)) {
            await _prefs.setString(_keyLastGasPurchaseDate, remoteDate.toIso8601String());
          }
        }
      }
      if (map.containsKey('gasLifespanDays') && map['gasLifespanDays'] is int) {
        await _prefs.setInt(_keyGasLifespanDays, map['gasLifespanDays'] as int);
      }

      // 12. Merge Overspend Settlement Payments (Timestamp-aware so revokes & settles sync deterministically)
      if (map.containsKey('overspendPayments') && map['overspendPayments'] is Map) {
        final remoteOverspend = Map<String, dynamic>.from(map['overspendPayments'] as Map);
        final localTimes = getOverspendPaymentTimes();
        final remoteTimes = map['overspendPaymentTimes'] is Map
            ? Map<String, dynamic>.from(map['overspendPaymentTimes'] as Map)
                .map((k, v) => MapEntry(k, v.toString()))
            : <String, String>{};
        bool timesChanged = false;

        for (final entry in remoteOverspend.entries) {
          final monthKey = entry.key;
          if (entry.value is Map) {
            final remoteMap = Map<String, dynamic>.from(entry.value as Map);
            final localMap = getOverspendPayments(monthKey);
            for (final mEntry in remoteMap.entries) {
              final memberId = mEntry.key;
              final remoteVal = mEntry.value == true;
              final tKey = '$monthKey|$memberId';
              final rStr = remoteTimes[tKey];
              final lStr = localTimes[tKey];
              final rTime = rStr != null ? DateTime.tryParse(rStr) : null;
              final lTime = lStr != null ? DateTime.tryParse(lStr) : null;

              if (rTime == null && lTime == null) {
                localMap[memberId] = (localMap[memberId] ?? false) || remoteVal;
              } else if (rTime != null && (lTime == null || rTime.isAfter(lTime))) {
                localMap[memberId] = remoteVal;
                localTimes[tKey] = rStr!;
                timesChanged = true;
              }
            }
            await _prefs.setString('$_keyOverspendPayments$monthKey', jsonEncode(localMap));
          }
        }
        if (timesChanged) {
          await _prefs.setString(_keyOverspendPaymentTimes, jsonEncode(localTimes));
        }
      }

      // 13. Merge Custom Payments (Timestamp-aware; revokes keep newest empty state)
      if (map.containsKey('customPayments') && map['customPayments'] is Map) {
        final remoteCustom = Map<String, dynamic>.from(map['customPayments'] as Map);
        final localTimes = getCustomPaymentTimes();
        final remoteTimes = map['customPaymentTimes'] is Map
            ? Map<String, dynamic>.from(map['customPaymentTimes'] as Map)
                .map((k, v) => MapEntry(k, v.toString()))
            : <String, String>{};
        bool timesChanged = false;

        for (final entry in remoteCustom.entries) {
          final monthKey = entry.key;
          if (entry.value is Map) {
            final remoteMap = Map<String, dynamic>.from(entry.value as Map);
            final localMap = getCustomPayments(monthKey);
            for (final mEntry in remoteMap.entries) {
              if (mEntry.value is! num) continue;
              final memberId = mEntry.key;
              final remoteVal = (mEntry.value as num).toDouble();
              final tKey = '$monthKey|$memberId';
              final rStr = remoteTimes[tKey];
              final lStr = localTimes[tKey];
              final rTime = rStr != null ? DateTime.tryParse(rStr) : null;
              final lTime = lStr != null ? DateTime.tryParse(lStr) : null;

              if (lTime == null && rTime == null) {
                if (!localMap.containsKey(memberId)) {
                  localMap[memberId] = remoteVal;
                }
              } else if (rTime != null && (lTime == null || rTime.isAfter(lTime))) {
                localMap[memberId] = remoteVal;
                localTimes[tKey] = rStr!;
                timesChanged = true;
              }
            }
            // Propagate revocations (memberId removed remotely with newer timestamp)
            for (final memberId in localMap.keys.toList()) {
              if (!remoteMap.containsKey(memberId)) {
                final tKey = '$monthKey|$memberId';
                final rStr = remoteTimes[tKey];
                final lStr = localTimes[tKey];
                final rTime = rStr != null ? DateTime.tryParse(rStr) : null;
                final lTime = lStr != null ? DateTime.tryParse(lStr) : null;
                if (rTime != null && (lTime == null || rTime.isAfter(lTime))) {
                  localMap.remove(memberId);
                  localTimes[tKey] = rStr!;
                  timesChanged = true;
                }
              }
            }
            await _prefs.setString('$_keyCustomPayments$monthKey', jsonEncode(localMap));
          }
        }
        if (timesChanged) {
          await _prefs.setString(_keyCustomPaymentTimes, jsonEncode(localTimes));
        }
      }

      // 14. Merge Forwarded Balances (Month-level timestamp-aware map replacement)
      if (map.containsKey('forwardedBalances') && map['forwardedBalances'] is Map) {
        final remoteForwarded = Map<String, dynamic>.from(map['forwardedBalances'] as Map);
        final localTimes = getForwardedBalanceTimes();
        final remoteTimes = map['forwardedBalanceTimes'] is Map
            ? Map<String, dynamic>.from(map['forwardedBalanceTimes'] as Map)
                .map((k, v) => MapEntry(k, v.toString()))
            : <String, String>{};
        bool timesChanged = false;

        for (final entry in remoteForwarded.entries) {
          final monthKey = entry.key;
          if (entry.value is Map) {
            final remoteMap = Map<String, dynamic>.from(entry.value as Map);
            final localMap = getForwardedBalances(monthKey);
            final rStr = remoteTimes[monthKey];
            final lStr = localTimes[monthKey];
            final rTime = rStr != null ? DateTime.tryParse(rStr) : null;
            final lTime = lStr != null ? DateTime.tryParse(lStr) : null;

            if (rTime != null && (lTime == null || rTime.isAfter(lTime))) {
              final nextMap = <String, double>{};
              for (final mEntry in remoteMap.entries) {
                if (mEntry.value is num) {
                  nextMap[mEntry.key] = (mEntry.value as num).toDouble();
                }
              }
              await _prefs.setString('$_keyForwardedBalances$monthKey', jsonEncode(nextMap));
              localTimes[monthKey] = rStr!;
              timesChanged = true;
            } else if (lTime == null && rTime == null) {
              for (final mEntry in remoteMap.entries) {
                if (mEntry.value is num && !localMap.containsKey(mEntry.key)) {
                  localMap[mEntry.key] = (mEntry.value as num).toDouble();
                }
              }
              await _prefs.setString('$_keyForwardedBalances$monthKey', jsonEncode(localMap));
            }
          }
        }
        if (timesChanged) {
          await _prefs.setString(_keyForwardedBalanceTimes, jsonEncode(localTimes));
        }
      }

      // 15. Merge Archived Settlements (Timestamp & delete-tombstone aware)
      final localDeletedArchived = getDeletedArchivedSettlementTimes();
      if (map.containsKey('deletedArchivedSettlementTimes') && map['deletedArchivedSettlementTimes'] is Map) {
        final remoteDel = Map<String, dynamic>.from(map['deletedArchivedSettlementTimes'] as Map);
        bool delChanged = false;
        for (final entry in remoteDel.entries) {
          final rStr = entry.value.toString();
          final lStr = localDeletedArchived[entry.key];
          final rTime = DateTime.tryParse(rStr);
          final lTime = lStr != null ? DateTime.tryParse(lStr) : null;
          if (rTime != null && (lTime == null || rTime.isAfter(lTime))) {
            localDeletedArchived[entry.key] = rStr;
            delChanged = true;
          }
        }
        if (delChanged) {
          await _prefs.setString(_keyDeletedArchivedSettlementTimes, jsonEncode(localDeletedArchived));
        }
      }
      if (map.containsKey('archivedSettlements') && map['archivedSettlements'] is List) {
        final remoteArchived = (map['archivedSettlements'] as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final localArchived = getArchivedSettlements();
        final archiveMap = <String, Map<String, dynamic>>{};
        for (final l in localArchived) {
          final mKey = l['monthKey']?.toString();
          if (mKey != null && mKey.isNotEmpty) archiveMap[mKey] = l;
        }
        for (final r in remoteArchived) {
          final mKey = r['monthKey']?.toString();
          if (mKey == null || mKey.isEmpty) continue;
          if (!archiveMap.containsKey(mKey)) {
            archiveMap[mKey] = r;
          } else {
            final l = archiveMap[mKey]!;
            final rTime = r['lastUpdated'] != null ? DateTime.tryParse(r['lastUpdated'].toString()) : null;
            final lTime = l['lastUpdated'] != null ? DateTime.tryParse(l['lastUpdated'].toString()) : null;
            if (lTime == null || (rTime != null && rTime.isAfter(lTime))) {
              archiveMap[mKey] = r;
            }
          }
        }
        // Apply deletion tombstones unless record was re-archived AFTER deletion
        archiveMap.removeWhere((mKey, rec) {
          final delStr = localDeletedArchived[mKey];
          if (delStr == null) return false;
          final delTime = DateTime.tryParse(delStr);
          if (delTime == null) return true;
          final recTime = rec['lastUpdated'] != null ? DateTime.tryParse(rec['lastUpdated'].toString()) : null;
          if (recTime == null) return true;
          return !recTime.isAfter(delTime);
        });
        await _prefs.setString(_keyArchivedSettlements, jsonEncode(archiveMap.values.toList()));
      } else if (localDeletedArchived.isNotEmpty) {
        // Remote had no list change, still ensure local deletions are respected if tombstone added above
        final remaining = getArchivedSettlements().where((rec) {
          final mKey = rec['monthKey']?.toString();
          if (mKey == null) return false;
          final delStr = localDeletedArchived[mKey];
          if (delStr == null) return true;
          final delTime = DateTime.tryParse(delStr);
          final recTime = rec['lastUpdated'] != null ? DateTime.tryParse(rec['lastUpdated'].toString()) : null;
          return delTime != null && recTime != null && recTime.isAfter(delTime);
        }).toList();
        await _prefs.setString(_keyArchivedSettlements, jsonEncode(remaining));
      }

      // 16. Merge Members (Deterministic conflict resolution via lastUpdated timestamps)
      if (map.containsKey('members') && map['members'] is List) {
        final remoteMembers = (map['members'] as List)
            .map((m) => Member.fromJson(Map<String, dynamic>.from(m as Map)))
            .toList();

        if (remoteMembers.isNotEmpty) {
          final localMembers = getMembers();
          final memberMap = <String, Member>{};

          // 1. Seed with local members first so local edits are preserved by default!
          for (final l in localMembers) {
            if (!localDeletedMembers.contains(l.id)) {
              memberMap[l.id] = l;
            }
          }

          // 2. Merge remote members: only overwrite local if remote is strictly newer!
          for (final r in remoteMembers) {
            if (localDeletedMembers.contains(r.id)) continue;
            if (!memberMap.containsKey(r.id)) {
              memberMap[r.id] = r;
            } else {
              final l = memberMap[r.id]!;
              final rTime = r.lastUpdated != null ? DateTime.tryParse(r.lastUpdated!) : null;
              final lTime = l.lastUpdated != null ? DateTime.tryParse(l.lastUpdated!) : null;

              if (lTime == null || (rTime != null && rTime.isAfter(lTime))) {
                String? resolvedPhoto = r.photoPath;
                if (resolvedPhoto != null && resolvedPhoto.startsWith('cloud_img:') &&
                    l.photoPath != null && l.photoPath!.startsWith('data:image')) {
                  final parts = resolvedPhoto.split(':');
                  if (parts.length >= 3 && ImageOptimizer.computeImageHash(l.photoPath!) == parts[2]) {
                    resolvedPhoto = l.photoPath;
                  }
                }
                memberMap[r.id] = r.copyWith(photoPath: resolvedPhoto);
              }
            }
          }

          final mergedMembers = memberMap.values.toList();
          await _prefs.setString(_keyMembers, jsonEncode(mergedMembers.map((m) => m.toJson()).toList()));
        }
      }

      // 17. Merge Settings (Never let unedited fresh-install defaults override remote settings!)
      if (map.containsKey('settings') && map['settings'] is Map) {
        final remoteSettings = CompanySettings.fromJson(Map<String, dynamic>.from(map['settings'] as Map));
        final localSettings = getSettings();

        final remoteTime = remoteSettings.lastUpdated != null ? DateTime.tryParse(remoteSettings.lastUpdated!) : null;
        final localTime = localSettings.lastUpdated != null ? DateTime.tryParse(localSettings.lastUpdated!) : null;
        final shouldUpdateFromRemote = localTime == null || (remoteTime != null && remoteTime.isAfter(localTime));

        if (shouldUpdateFromRemote) {
          final updatedSettings = localSettings.copyWith(
            companyName: remoteSettings.companyName.isNotEmpty ? remoteSettings.companyName : localSettings.companyName,
            accommodationName: remoteSettings.accommodationName.isNotEmpty ? remoteSettings.accommodationName : localSettings.accommodationName,
            allowancePerMember: remoteSettings.allowancePerMember,
            currency: remoteSettings.currency.isNotEmpty ? remoteSettings.currency : localSettings.currency,
            totalBathrooms: remoteSettings.totalBathrooms,
            membersPerBathroom: remoteSettings.membersPerBathroom,
            laundryMembersPerDay: remoteSettings.laundryMembersPerDay,
            gasAlertDaysThreshold: remoteSettings.gasAlertDaysThreshold,
            dutyReminderEnabled: remoteSettings.dutyReminderEnabled,
            dutyReminderTime: remoteSettings.dutyReminderTime,
            autoWhatsappChoreReminders: remoteSettings.autoWhatsappChoreReminders,
            githubReleaseRepo: remoteSettings.githubReleaseRepo.isNotEmpty
                ? remoteSettings.githubReleaseRepo
                : localSettings.githubReleaseRepo,
            companyBankIban: remoteSettings.companyBankIban.isNotEmpty ? remoteSettings.companyBankIban : localSettings.companyBankIban,
            companyBankAani: remoteSettings.companyBankAani.isNotEmpty ? remoteSettings.companyBankAani : localSettings.companyBankAani,
            companyBankHolder: remoteSettings.companyBankHolder.isNotEmpty ? remoteSettings.companyBankHolder : localSettings.companyBankHolder,
            lastUpdated: remoteSettings.lastUpdated ?? localSettings.lastUpdated,
          );
          await saveSettingsSilently(updatedSettings);
        }
      }

      // 18. Merge Product Catalogue (Deterministic conflict resolution & Base64 image preservation)
      if (map.containsKey('catalogue') && map['catalogue'] is List) {
        final remoteCatalogue = (map['catalogue'] as List)
            .map((c) => CatalogueItem.fromJson(Map<String, dynamic>.from(c as Map)))
            .toList();

        if (remoteCatalogue.isNotEmpty) {
          final localCatalogue = getCatalogue();
          final catMap = <String, CatalogueItem>{};

          // 1. Seed with local catalogue first so local edits are preserved!
          for (final l in localCatalogue) {
            if (!localDeletedCatalogue.contains(l.id)) {
              catMap[l.id] = l;
            }
          }

          // 2. Merge remote catalogue:
          for (final r in remoteCatalogue) {
            if (localDeletedCatalogue.contains(r.id)) continue;
            if (!catMap.containsKey(r.id)) {
              catMap[r.id] = r;
            } else {
              final l = catMap[r.id]!;
              final lHasBase64 = l.customImagePath != null && l.customImagePath!.startsWith('data:image');
              final rHasBase64 = r.customImagePath != null && r.customImagePath!.startsWith('data:image');
              final rHasCloudRef = r.customImagePath != null && r.customImagePath!.startsWith('cloud_img:');
              final rHasDeadLocalPath = r.customImagePath != null &&
                  (r.customImagePath!.startsWith('/data') || r.customImagePath!.startsWith('C:'));

              final rTime = r.lastUpdated != null ? DateTime.tryParse(r.lastUpdated!) : null;
              final lTime = l.lastUpdated != null ? DateTime.tryParse(l.lastUpdated!) : null;

              if (lHasBase64 && rHasDeadLocalPath) {
                // Strictly keep local real base64 image! Never overwrite with dead remote path
                catMap[r.id] = l;
              } else if (lHasBase64 && rHasCloudRef) {
                // Remote uses externalized image ref: preserve local base64 if same hash or keep remote changes + local image
                final parts = r.customImagePath!.split(':');
                final sameHash = parts.length >= 3 && ImageOptimizer.computeImageHash(l.customImagePath!) == parts[2];
                if (lTime == null || (rTime != null && rTime.isAfter(lTime))) {
                  catMap[r.id] = sameHash ? r.copyWith(customImagePath: l.customImagePath) : r;
                } else {
                  catMap[r.id] = l;
                }
              } else if (rHasBase64 && !lHasBase64) {
                // Remote has actual base64 image, accept remote!
                catMap[r.id] = r;
              } else if (lTime == null || (rTime != null && rTime.isAfter(lTime))) {
                catMap[r.id] = r;
              }
            }
          }

          final mergedCatalogue = catMap.values.toList();
          await _persistCatalogueList(mergedCatalogue);
        }
      }

      // 19. Merge Extra Custom Budgets (Timestamp & delete-tombstone aware)
      final localDeletedExtra = getDeletedExtraBudgetIds();
      if (map.containsKey('deletedExtraBudgetIds') && map['deletedExtraBudgetIds'] is List) {
        localDeletedExtra.addAll((map['deletedExtraBudgetIds'] as List).map((e) => e.toString()));
        await _prefs.setStringList(_keyDeletedExtraBudgetIds, localDeletedExtra.toList());
      }
      if (map.containsKey('extraBudgets') && map['extraBudgets'] is List) {
        final remoteExtra = (map['extraBudgets'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final localExtra = getExtraBudgets();
        final extraMap = <String, Map<String, dynamic>>{};
        for (final l in localExtra) {
          final id = l['id']?.toString();
          if (id != null && !localDeletedExtra.contains(id)) extraMap[id] = l;
        }
        for (final r in remoteExtra) {
          final id = r['id']?.toString();
          if (id == null || localDeletedExtra.contains(id)) continue;
          if (!extraMap.containsKey(id)) {
            extraMap[id] = r;
          } else {
            final l = extraMap[id]!;
            final rTime = r['lastUpdated'] != null ? DateTime.tryParse(r['lastUpdated'].toString()) : null;
            final lTime = l['lastUpdated'] != null ? DateTime.tryParse(l['lastUpdated'].toString()) : null;
            if (lTime == null || (rTime != null && rTime.isAfter(lTime))) {
              extraMap[id] = r;
            }
          }
        }
        await _prefs.setString(_keyExtraBudgets, jsonEncode(extraMap.values.toList()));
      } else if (localDeletedExtra.isNotEmpty) {
        final remaining = getExtraBudgets().where((e) => !localDeletedExtra.contains(e['id']?.toString())).toList();
        await _prefs.setString(_keyExtraBudgets, jsonEncode(remaining));
      }

      // 20. Merge Member Payment Ledger History & Opening Cleared Flags
      final localDeletedPayments = getDeletedPaymentIds();
      if (map.containsKey('deletedPaymentIds') && map['deletedPaymentIds'] is List) {
        localDeletedPayments.addAll((map['deletedPaymentIds'] as List).map((e) => e.toString()));
        await _prefs.setStringList(_keyDeletedPaymentIds, localDeletedPayments.toList());
      }
      if (map.containsKey('memberPaymentHistory') && map['memberPaymentHistory'] is List) {
        final remotePayments = (map['memberPaymentHistory'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final localPayments = getMemberPaymentHistory();
        final payMap = <String, Map<String, dynamic>>{};
        for (final l in localPayments) {
          final id = l['id']?.toString();
          if (id != null && !localDeletedPayments.contains(id)) payMap[id] = l;
        }
        for (final r in remotePayments) {
          final id = r['id']?.toString();
          if (id == null || localDeletedPayments.contains(id)) continue;
          if (!payMap.containsKey(id)) {
            payMap[id] = r;
          } else {
            final l = payMap[id]!;
            final rTime = r['lastUpdated'] != null ? DateTime.tryParse(r['lastUpdated'].toString()) : null;
            final lTime = l['lastUpdated'] != null ? DateTime.tryParse(l['lastUpdated'].toString()) : null;
            if (lTime == null || (rTime != null && rTime.isAfter(lTime))) {
              payMap[id] = r;
            }
          }
        }
        await _prefs.setString(_keyMemberPaymentHistory, jsonEncode(payMap.values.toList()));
      }
      if (map.containsKey('openingClearedMembers') && map['openingClearedMembers'] is List) {
        final cleared = getOpeningClearedMemberIds()
          ..addAll((map['openingClearedMembers'] as List).map((e) => e.toString()));
        await _prefs.setStringList(_keyOpeningClearedMembers, cleared.toList());
      }
      if (map.containsKey('trashItems') && map['trashItems'] is List) {
        final remoteTrash = (map['trashItems'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final localTrash = getTrashItems();
        final trashMap = <String, Map<String, dynamic>>{
          for (final l in localTrash)
            if (l['trashId'] != null) l['trashId'].toString(): l,
        };
        for (final r in remoteTrash) {
          final tid = r['trashId']?.toString();
          if (tid != null && !trashMap.containsKey(tid)) {
            trashMap[tid] = r;
          }
        }
        await _prefs.setString(_keyTrashItems, jsonEncode(trashMap.values.toList()));
      }
      if (map.containsKey('weeklyStaples') && map['weeklyStaples'] is List) {
        final remoteStaples = (map['weeklyStaples'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
        final localStaples = getWeeklyStaples();
        if (localStaples.isEmpty && remoteStaples.isNotEmpty) {
          await _prefs.setString(_keyWeeklyStaples, jsonEncode(remoteStaples));
        }
      }

      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('Merge accommodation JSON error: $e');
      return false;
    }
  }

  /// Returns distinct cloud image keys currently pending download on this device
  List<({String key, String hash})> getPendingCloudImageDownloads() {
    final seen = <String>{};
    final out = <({String key, String hash})>[];

    void scan(String? path) {
      if (path != null && path.startsWith('cloud_img:')) {
        final parts = path.split(':');
        if (parts.length >= 2) {
          final key = parts[1];
          final hash = parts.length >= 3 ? parts[2] : '';
          if (key.isNotEmpty &&
              !BundledCatalogueAssets.isBundledUpToDate(key, hash) &&
              seen.add(key)) {
            out.add((key: key, hash: hash));
          }
        }
      }
    }

    for (final c in getCatalogue()) {
      scan(c.customImagePath);
    }
    for (final m in getMembers()) {
      scan(m.photoPath);
    }
    for (final s in getShopping()) {
      scan(s.imagePath);
    }
    return out;
  }

  /// Resolves a downloaded externalized image into local device storage
  Future<bool> applyDownloadedCloudImage(String imageKey, String hash, String dataUri) async {
    if (!dataUri.startsWith('data:image')) return false;
    bool updatedAny = false;

    // 1. Update matching catalogue items
    final cat = getCatalogue();
    bool catChanged = false;
    final nextCat = cat.map((c) {
      final path = c.customImagePath;
      if (path != null && path.startsWith('cloud_img:$imageKey')) {
        catChanged = true;
        return c.copyWith(customImagePath: dataUri);
      }
      return c;
    }).toList();
    if (catChanged) {
      await _persistCatalogueList(nextCat);
      updatedAny = true;
    }

    // 2. Update matching members
    final mems = getMembers();
    bool memChanged = false;
    final nextMems = mems.map((m) {
      final path = m.photoPath;
      if (path != null && path.startsWith('cloud_img:$imageKey')) {
        memChanged = true;
        return m.copyWith(photoPath: dataUri);
      }
      return m;
    }).toList();
    if (memChanged) {
      await _prefs.setString(_keyMembers, jsonEncode(nextMems.map((m) => m.toJson()).toList()));
      updatedAny = true;
    }

    // 3. Update matching shopping items
    final shop = getShopping();
    bool shopChanged = false;
    final nextShop = shop.map((s) {
      final path = s.imagePath;
      if (path != null && path.startsWith('cloud_img:$imageKey')) {
        shopChanged = true;
        return s.copyWith(imagePath: dataUri);
      }
      return s;
    }).toList();
    if (shopChanged) {
      await _prefs.setString(_keyShopping, jsonEncode(nextShop.map((s) => s.toJson()).toList()));
      updatedAny = true;
    }

    if (hash.isNotEmpty) {
      final uploaded = getUploadedImageHashes();
      uploaded[imageKey] = hash;
      await saveUploadedImageHashes(uploaded);
    }

    if (updatedAny) notifyListeners();
    return updatedAny;
  }

  Future<bool> importAccommodationJson(String jsonStr, {bool isAuthoritative = true}) async {
    return await mergeAccommodationJson(jsonStr, isAuthoritativeRestore: isAuthoritative);
  }
}
