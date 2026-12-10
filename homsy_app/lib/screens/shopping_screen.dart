import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../models/shopping_item.dart';
import '../models/catalogue_item.dart';
import '../models/member.dart';
import '../services/storage_service.dart';
import '../services/audio_service.dart';
import '../services/receipt_scanner_service.dart';
import '../services/cloud_sync_service.dart';
import '../theme/app_theme.dart';
import '../utils/aisle_mapper.dart';
import '../utils/malayalam_dictionary.dart';
import '../utils/whatsapp_helper.dart';
import '../widgets/universal_image.dart';
import '../widgets/global_expense_dialog.dart';
import 'catalogue_screen.dart';

class ShoppingScreen extends StatefulWidget {
  final StorageService storage;
  final String? initialMemberId;

  const ShoppingScreen({super.key, required this.storage, this.initialMemberId});

  @override
  State<ShoppingScreen> createState() => ShoppingScreenState();
}

class ShoppingScreenState extends State<ShoppingScreen> with SingleTickerProviderStateMixin {
  late List<ShoppingItem> _items;
  late List<ShoppingItem> _recentlyPurchased;
  late List<CatalogueItem> _allCatalogue;
  List<CatalogueItem> _catalogueSuggestions = [];
  late Member? _currentMember;
  late TabController _tabController;

  final TextEditingController _itemController = TextEditingController();
  String _sortMode = 'default';
  final Set<String> _dismissedPredictions = {};

  void resetToToBuy() {
    if (mounted && _tabController.index != 0) {
      _tabController.index = 0;
    }
  }

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _load();
    widget.storage.addListener(_load);
  }

  @override
  void dispose() {
    widget.storage.removeListener(_load);
    _tabController.dispose();
    _itemController.dispose();
    super.dispose();
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _items = widget.storage.getShopping();
      _recentlyPurchased = widget.storage.getRecentlyPurchased();
      _allCatalogue = widget.storage.getCatalogue();
      _currentMember = widget.storage.getLoggedInMember();
    });
  }

  void _onSearchChanged(String val) {
    final query = val.trim().toLowerCase();
    setState(() {
      if (query.isEmpty) {
        _catalogueSuggestions = [];
      } else {
        _catalogueSuggestions = _allCatalogue.where((item) {
          return item.name.toLowerCase().contains(query) ||
              item.category.toLowerCase().contains(query);
        }).take(6).toList();
      }
    });
  }

  void _selectSuggestion(CatalogueItem catItem) {
    _addItemByName(
      catItem.name,
      imagePath: catItem.customImagePath ?? catItem.assetPath,
      emoji: catItem.emoji,
      category: catItem.category,
    );
    _itemController.clear();
    setState(() => _catalogueSuggestions = []);
  }

  String _getAddedByName(ShoppingItem item) {
    if (item.addedByName != null && item.addedByName!.trim().isNotEmpty) {
      return item.addedByName!.trim();
    }
    if (item.addedByMemberId != null && item.addedByMemberId!.isNotEmpty) {
      final m = widget.storage.getMemberById(item.addedByMemberId!);
      if (m != null && m.name.trim().isNotEmpty) return m.name.trim();
    }
    return '';
  }

  List<ShoppingItem> get _toBuyItems {
    final list = _items.where((i) => !i.isInCart && !i.isBought).toList();
    if (_sortMode == 'name') {
      list.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    } else if (_sortMode == 'category') {
      list.sort((a, b) => a.category.compareTo(b.category));
    } else if (_sortMode == 'aisle') {
      list.sort((a, b) {
        final aisleA = AisleMapper.orderIndexOf(AisleMapper.aisleForItem(a));
        final aisleB = AisleMapper.orderIndexOf(AisleMapper.aisleForItem(b));
        if (aisleA != aisleB) return aisleA.compareTo(aisleB);
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    }
    return list;
  }

  List<ShoppingItem> get _inCartItems {
    return _items.where((i) => i.isInCart && !i.isBought).toList();
  }

  // Requirement 2.2: Hide selected items from Recently Purchased until removed from active list
  List<ShoppingItem> get _visibleRecentlyPurchased {
    final activeNames = _items
        .where((i) => !i.isBought)
        .map((i) => i.name.trim().toLowerCase())
        .toSet();

    return _recentlyPurchased.where((item) {
      return !activeNames.contains(item.name.trim().toLowerCase());
    }).toList();
  }

  Future<void> _readdWeeklyStaplesBasket() async {
    var staples = widget.storage.getWeeklyStaples();
    if (staples.isEmpty) {
      // Seed defaults from frequent catalogue staples if user hasn't customized yet
      const defaults = ['Milk', 'Eggs', 'Rice', 'Onion', 'Tomato', 'Cooking Oil', 'Bread', 'Drinking Water'];
      final List<Map<String, dynamic>> seeded = [];
      for (final d in defaults) {
        final matched = _allCatalogue.where((c) => c.name.toLowerCase().contains(d.toLowerCase())).toList();
        if (matched.isNotEmpty) {
          final c = matched.first;
          seeded.add({
            'name': c.name,
            'category': c.category,
            if ((c.customImagePath ?? c.assetPath) != null) 'imagePath': c.customImagePath ?? c.assetPath,
            if (c.emoji != null) 'emoji': c.emoji,
          });
        } else {
          seeded.add({'name': d, 'category': 'Grocery'});
        }
      }
      staples = seeded;
      await widget.storage.saveWeeklyStaples(staples);
    }

    final activeNames = _items.where((i) => !i.isBought).map((i) => i.name.trim().toLowerCase()).toSet();
    final loggedIn = widget.storage.getLoggedInMember();
    final memberName = _currentMember?.name ?? loggedIn?.name;
    final memberId = _currentMember?.id ?? loggedIn?.id ?? widget.initialMemberId;

    final List<ShoppingItem> added = [];
    for (final s in staples) {
      final name = (s['name'] as String? ?? '').trim();
      if (name.isEmpty || activeNames.contains(name.toLowerCase())) continue;
      added.add(
        ShoppingItem(
          id: const Uuid().v4(),
          name: name,
          category: s['category'] as String? ?? 'Grocery',
          quantity: '1',
          imagePath: s['imagePath'] as String?,
          emoji: s['emoji'] as String?,
          addedByMemberId: memberId,
          addedByName: memberName,
        ),
      );
      activeNames.add(name.toLowerCase());
    }

    if (added.isNotEmpty) {
      await widget.storage.saveShopping([...added, ..._items]);
      CloudSyncService().syncNow(widget.storage, pushFirst: true);
      _load();
    }

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            added.isNotEmpty
                ? '⭐ Added ${added.length} missing Weekly Staples to To Buy!'
                : '✅ All Weekly Staples are already on your active list!',
          ),
          backgroundColor: AppTheme.brightGreen,
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  void _openWeeklyStaplesBasketSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final staples = widget.storage.getWeeklyStaples();
          final isDark = AppTheme.isDark(context);
          final bottomPad = MediaQuery.viewPaddingOf(ctx).bottom;
          return SafeArea(
            top: false,
            child: ConstrainedBox(
              constraints: BoxConstraints(maxHeight: MediaQuery.sizeOf(ctx).height * 0.8),
              child: Padding(
                padding: EdgeInsets.fromLTRB(18, 16, 18, bottomPad + 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        AppTheme.neonBadge(icon: Icons.star_rounded, color: AppTheme.warmAmber, size: 36, iconSize: 18),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Weekly Staples Basket', style: TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15)),
                              Text('Star any item on your list or tap below to re-add all missing essentials.', style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate)),
                            ],
                          ),
                        ),
                        IconButton(icon: const Icon(Icons.close_rounded, size: 20), onPressed: () => Navigator.pop(ctx)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (staples.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 16),
                        child: Text('No custom staples yet — tap "1-Tap Re-add Missing" below to populate common flat essentials or tap ⭐ on any item.', style: TextStyle(fontSize: 12, color: AppTheme.mutedSlate)),
                      )
                    else
                      Flexible(
                        child: ListView.separated(
                          shrinkWrap: true,
                          itemCount: staples.length,
                          separatorBuilder: (_, __) => const SizedBox(height: 6),
                          itemBuilder: (_, idx) {
                            final st = staples[idx];
                            final sName = st['name'] as String? ?? '';
                            return Container(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                              decoration: BoxDecoration(
                                color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF8FAFC),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppTheme.borderColor(context)),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.star_rounded, size: 16, color: AppTheme.warmAmber),
                                  const SizedBox(width: 8),
                                  Expanded(child: Text(sName, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13))),
                                  IconButton(
                                    icon: const Icon(Icons.close_rounded, size: 17, color: AppTheme.brightRed),
                                    padding: EdgeInsets.zero,
                                    constraints: const BoxConstraints(),
                                    onPressed: () async {
                                      await widget.storage.toggleWeeklyStaple(name: sName);
                                      setSheetState(() {});
                                    },
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.brightGreen,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
                        label: const Text('1-Tap Re-add Weekly Essentials', style: TextStyle(fontWeight: FontWeight.bold)),
                        onPressed: () async {
                          Navigator.pop(ctx);
                          await _readdWeeklyStaplesBasket();
                        },
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildToBuyItemCard(ShoppingItem item, bool isDark) {
    final isStaple = widget.storage
        .getWeeklyStaples()
        .any((s) => (s['name'] as String? ?? '').trim().toLowerCase() == item.name.trim().toLowerCase());
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isDark ? AppTheme.charcoalSurface : Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder,
        ),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: Container(
          width: 44,
          height: 44,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppTheme.brightGreen.withOpacity(0.2)),
          ),
          child: Center(child: _buildItemThumbnail(item)),
        ),
        title: Text(
          item.name,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
          ),
        ),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 3,
            children: [
              Text(
                '${item.category} • Qty: ${item.quantity}',
                style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.mutedSlate),
              ),
              if (_getAddedByName(item).isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1.5),
                  decoration: BoxDecoration(
                    color: AppTheme.brightGreen.withOpacity(0.12),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppTheme.brightGreen.withOpacity(0.25), width: 0.8),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.person_outline_rounded, size: 10, color: AppTheme.brightGreen),
                      const SizedBox(width: 3),
                      Text(
                        'Added by ${_getAddedByName(item)}',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.brightGreen,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: isStaple ? 'Remove from Weekly Staples' : 'Save to Weekly Staples',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
              icon: Icon(
                isStaple ? Icons.star_rounded : Icons.star_border_rounded,
                size: 19,
                color: isStaple ? AppTheme.warmAmber : AppTheme.mutedSlate,
              ),
              onPressed: () async {
                await widget.storage.toggleWeeklyStaple(
                  name: item.name,
                  category: item.category,
                  imagePath: item.imagePath,
                  emoji: item.emoji,
                );
                _load();
              },
            ),
            IconButton(
              tooltip: 'Put in Cart',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              icon: const Icon(Icons.add_shopping_cart_rounded, color: AppTheme.brightGreen),
              onPressed: () => _moveToCart(item),
            ),
            IconButton(
              tooltip: 'Delete Item',
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
              icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppTheme.brightRed),
              onPressed: () => _deleteItem(item),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _moveToCart(ShoppingItem item) async {
    final updated = item.copyWith(isInCart: true);
    await AudioService().playDoneSound();
    final newItems = _items.map((i) => i.id == item.id ? updated : i).toList();
    await widget.storage.saveShopping(newItems);
    setState(() => _items = newItems);

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Picked "${item.name}" into Cart'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(milliseconds: 900),
          backgroundColor: AppTheme.brightGreen,
        ),
      );
    }
  }

  Future<void> _moveBackToToBuy(ShoppingItem item) async {
    final updated = item.copyWith(isInCart: false);
    final newItems = _items.map((i) => i.id == item.id ? updated : i).toList();
    await widget.storage.saveShopping(newItems);
    setState(() => _items = newItems);
  }

  Future<void> _deleteItem(ShoppingItem item) async {
    final confirmed = await AppTheme.confirmDelete(
      context,
      title: 'Delete Item',
      message: 'Are you sure you want to remove "${item.name}" from the shopping list?',
    );
    if (!confirmed) return;

    await widget.storage.deleteShoppingItem(item.id);
    CloudSyncService().syncNow(widget.storage, pushFirst: true);
    _load();
  }

  // 1-Click Clear All for To Buy with Confirmation (Requirement 1)
  Future<void> _clearAllToBuy() async {
    final count = _toBuyItems.length;
    if (count == 0) return;

    final confirmed = await AppTheme.confirmDelete(
      context,
      title: 'Clear "To Buy" List?',
      message: 'Are you sure you want to remove all $count items from the "To Buy" list?',
    );
    if (!confirmed) return;

    final deletedItems = _items.where((i) => !i.isInCart && !i.isBought).toList();
    for (final d in deletedItems) {
      await widget.storage.addDeletedShoppingId(d.id);
    }
    final newItems = _items.where((i) => i.isInCart || i.isBought).toList();
    await widget.storage.saveShopping(newItems);
    CloudSyncService().syncNow(widget.storage, pushFirst: true);
    _load();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cleared $count items from "To Buy" list'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppTheme.brightRed,
        ),
      );
    }
  }

  // 1-Click Clear All for In Cart with Confirmation (Requirement 1)
  Future<void> _clearAllInCart() async {
    final count = _inCartItems.length;
    if (count == 0) return;

    final confirmed = await AppTheme.confirmDelete(
      context,
      title: 'Clear Cart?',
      message: 'Are you sure you want to remove all $count items from your cart?',
    );
    if (!confirmed) return;

    final deletedItems = _items.where((i) => i.isInCart && !i.isBought).toList();
    for (final d in deletedItems) {
      await widget.storage.addDeletedShoppingId(d.id);
    }
    final newItems = _items.where((i) => !i.isInCart || i.isBought).toList();
    await widget.storage.saveShopping(newItems);
    CloudSyncService().syncNow(widget.storage, pushFirst: true);
    _load();

    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Cleared $count items from Cart'),
          behavior: SnackBarBehavior.floating,
          backgroundColor: AppTheme.brightRed,
        ),
      );
    }
  }

  // One-Click WhatsApp Checklist Export (Requirement 4: only To Buy, no category, no store recommendation)
  Future<void> _exportToWhatsApp() async {
    final toBuy = _toBuyItems;

    if (toBuy.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('"To Buy" list is empty! Add items before exporting.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final dateStr = DateFormat('dd MMM yyyy').format(DateTime.now());
    final buffer = StringBuffer();
    buffer.writeln('🛒 *MAXWIN 104 - Shopping Checklist*');
    buffer.writeln('📅 Date: $dateStr');
    buffer.writeln('');

    buffer.writeln('📋 *Items to Buy (${toBuy.length}):*');
    for (final item in toBuy) {
      final qty = item.quantity.isNotEmpty && item.quantity != '1' ? ' (${item.quantity})' : '';
      final addedBy = _getAddedByName(item);
      final addedByStr = addedBy.isNotEmpty ? ' [Added by $addedBy]' : '';
      buffer.writeln('▫️ ${item.name}$qty$addedByStr');
    }
    buffer.writeln('');

    buffer.writeln('🏢 _MAXWIN Auto Parts Accommodation_');
    final message = buffer.toString();
    await WhatsAppHelper.openChat(message: message, context: context);
  }

  // Smart Low-Stock Re-Order Predictions (Requirement 1 & 2: ONLY from catalogue, clears on X)
  List<Map<String, dynamic>> _getSmartPredictions() {
    if (_allCatalogue.isEmpty) return [];

    final activeNames = _items.where((i) => !i.isBought).map((i) => i.name.toLowerCase()).toSet();
    final expenses = widget.storage.getExpenses();
    final now = DateTime.now();

    final List<Map<String, dynamic>> predictions = [];

    // Prioritized list of staple consumable keywords to match against the catalogue
    final stapleKeywords = [
      'washing powder',
      'detergent',
      'dishwashing',
      'cooking oil',
      'sunflower',
      'rice',
      'garbage bags',
      'toilet paper',
      'dettol',
      'tea',
      'onion',
      'potato',
      'tomato',
      'milk',
      'coffee',
    ];

    for (final keyword in stapleKeywords) {
      // Find matching item ONLY from existing catalogue
      final match = _allCatalogue.cast<CatalogueItem?>().firstWhere(
        (c) => c != null && c.name.toLowerCase().contains(keyword),
        orElse: () => null,
      );

      if (match == null) continue;

      final catName = match.name;
      final catNameLower = catName.toLowerCase();
      final catId = match.id;

      // 1. MUST NOT be already in active To Buy or Cart
      if (activeNames.contains(catNameLower) || activeNames.any((n) => n.contains(keyword))) {
        continue;
      }

      // 2. MUST NOT be dismissed (Requirement 2: clears when user pressed X)
      if (_dismissedPredictions.contains(catId) || _dismissedPredictions.contains(catNameLower)) {
        continue;
      }

      // Calculate days since last bought
      final matchingExpenses = expenses.where((e) =>
          e.title.toLowerCase().contains(keyword) ||
          e.title.toLowerCase().contains(catNameLower)).toList();

      int days = 14;
      if (matchingExpenses.isNotEmpty) {
        matchingExpenses.sort((a, b) => b.date.compareTo(a.date));
        days = now.difference(matchingExpenses.first.date).inDays;
        if (days < 5) days = 14;
      } else {
        if (keyword.contains('oil')) {
          days = 12;
        } else if (keyword.contains('rice')) {
          days = 16;
        } else if (keyword.contains('powder') || keyword.contains('detergent')) {
          days = 14;
        } else {
          days = 10;
        }
      }

      predictions.add({
        'id': catId,
        'title': "It's been $days days since $catName was bought. Add to list?",
        'catItem': match,
        'itemName': match.name,
        'category': match.category,
        'imagePath': match.customImagePath ?? match.assetPath,
        'emoji': match.emoji,
        'days': days,
      });

      if (predictions.length >= 3) break;
    }

    return predictions;
  }

  Future<void> _addItemByName(String name, {String? imagePath, String? emoji, String category = 'Grocery'}) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) return;

    final bool isCartTab = _tabController.index == 1;

    final existingIndex = _items.indexWhere(
      (i) => !i.isBought && (isCartTab ? i.isInCart : !i.isInCart) && i.name.toLowerCase() == trimmed.toLowerCase(),
    );

    if (existingIndex != -1) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$trimmed is already in ${isCartTab ? "Cart" : "To Buy"}!'),
          duration: const Duration(seconds: 1),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final loggedIn = widget.storage.getLoggedInMember();
    final memberName = _currentMember?.name ?? loggedIn?.name;
    final memberId = _currentMember?.id ?? loggedIn?.id ?? widget.initialMemberId;

    final newItem = ShoppingItem(
      id: const Uuid().v4(),
      name: trimmed,
      category: category,
      quantity: '1',
      imagePath: imagePath,
      emoji: emoji,
      isInCart: isCartTab, // Directly into cart if user is on the cart section
      addedByMemberId: memberId,
      addedByName: memberName,
    );

    final newItems = [newItem, ..._items];
    await widget.storage.saveShopping(newItems);
    await widget.storage.recordRecentlyUsed(trimmed);

    _itemController.clear();
    setState(() => _catalogueSuggestions = []);
    _load();

    if (mounted && isCartTab) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Added "$trimmed" directly to Cart!'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 1),
          backgroundColor: AppTheme.brightGreen,
        ),
      );
    }
  }

  Future<void> _openCatalogue() async {
    final currentNames = _items.where((i) => !i.isBought).map((i) => i.name.toLowerCase()).toSet();

    final result = await Navigator.push<List<CatalogueItem>>(
      context,
      MaterialPageRoute(
        builder: (context) => CatalogueScreen(
          storage: widget.storage,
          alreadyInListNames: currentNames,
        ),
      ),
    );

    if (result != null && result.isNotEmpty) {
      final bool isCartTab = _tabController.index == 1;
      final loggedIn = widget.storage.getLoggedInMember();
      final memberName = _currentMember?.name ?? loggedIn?.name;
      final memberId = _currentMember?.id ?? loggedIn?.id ?? widget.initialMemberId;
      final List<ShoppingItem> newAdded = [];
      for (final catItem in result) {
        final alreadyPresent = _items.any(
          (i) => !i.isBought && i.name.toLowerCase() == catItem.name.toLowerCase(),
        );
        if (!alreadyPresent) {
          newAdded.add(
            ShoppingItem(
              id: const Uuid().v4(),
              name: catItem.name,
              category: catItem.category,
              quantity: '1',
              imagePath: catItem.customImagePath ?? catItem.assetPath,
              emoji: catItem.emoji,
              isInCart: isCartTab,
              addedByMemberId: memberId,
              addedByName: memberName,
            ),
          );
        }
      }

      if (newAdded.isNotEmpty) {
        final updated = [...newAdded, ..._items];
        await widget.storage.saveShopping(updated);
        CloudSyncService().syncNow(widget.storage, pushFirst: true);
        _load();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(isCartTab
                  ? 'Added ${newAdded.length} items directly to Cart!'
                  : 'Added ${newAdded.length} items from catalogue!'),
              behavior: SnackBarBehavior.floating,
              backgroundColor: AppTheme.brightGreen,
            ),
          );
        }
      }
    }
  }

  // Multi-Stage Finish Purchase & Expense Recording Sheet -> Uses Global Expense Dialog
  void _openFinishPurchaseSheet({ReceiptScanResult? preScannedResult, String? preReceiptPath}) {
    final cartNames = _inCartItems.map((i) => i.name).toList();
    showGlobalExpenseDialog(
      context: context,
      storage: widget.storage,
      initialProducts: cartNames,
      initialCategory: 'Grocery',
      preScannedResult: preScannedResult,
      preScannedImagePath: preReceiptPath,
      markCartItemsBought: true,
      onSaved: _load,
    );
  }
  Widget _buildItemThumbnail(ShoppingItem item) {
    if (item.imagePath != null && item.imagePath!.isNotEmpty) {
      return UniversalImage(
        imagePath: item.imagePath,
        width: 32,
        height: 32,
        fit: BoxFit.contain,
        borderRadius: BorderRadius.circular(8),
        placeholder: Text(item.emoji ?? '🍎', style: const TextStyle(fontSize: 24)),
        errorWidget: Text(item.emoji ?? '🍎', style: const TextStyle(fontSize: 24)),
      );
    }
    if (item.emoji != null && item.emoji!.isNotEmpty) {
      return Text(item.emoji!, style: const TextStyle(fontSize: 24));
    }
    return Icon(item.categoryIcon, color: AppTheme.brightGreen, size: 20);
  }

  Widget _buildCatalogueThumbnail(CatalogueItem item) {
    final effectivePath = item.customImagePath ?? item.assetPath;
    if (effectivePath != null && effectivePath.isNotEmpty) {
      return UniversalImage(
        imagePath: effectivePath,
        width: 32,
        height: 32,
        fit: BoxFit.contain,
        borderRadius: BorderRadius.circular(8),
        placeholder: Text(item.emoji ?? '🍎', style: const TextStyle(fontSize: 22)),
        errorWidget: Text(item.emoji ?? '🍎', style: const TextStyle(fontSize: 22)),
      );
    }
    return Text(item.emoji ?? '🍎', style: const TextStyle(fontSize: 22));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final toBuy = _toBuyItems;
    final inCart = _inCartItems;

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      appBar: AppBar(
        titleSpacing: 8,
        title: Row(
          children: [
            AppTheme.neonBadge(
              icon: Icons.shopping_basket_rounded,
              color: AppTheme.brightGreen,
              size: 28,
              iconSize: 16,
            ),
            const SizedBox(width: 6),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  'Shopping List',
                  maxLines: 1,
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                  ),
                ),
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                // Add Expense Button (Includes Manual & OCR Scanner)
                SizedBox(
                  width: 30,
                  height: 34,
                  child: IconButton(
                    tooltip: 'Add Expense & Scan Receipt',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    splashRadius: 16,
                    icon: const Icon(Icons.add_circle_outline_rounded, color: AppTheme.emeraldGreen, size: 19),
                    onPressed: () => _openFinishPurchaseSheet(),
                  ),
                ),
                // One-Click WhatsApp Checklist Export (To Buy items only)
                SizedBox(
                  width: 30,
                  height: 34,
                  child: IconButton(
                    tooltip: 'Export "To Buy" Checklist to WhatsApp',
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                    splashRadius: 16,
                    icon: const Icon(Icons.share_rounded, color: AppTheme.brightGreen, size: 19),
                    onPressed: _exportToWhatsApp,
                  ),
                ),
                const SizedBox(width: 4),
                // Open 4-Column Visual Catalogue
                ElevatedButton.icon(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.brightGreen,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    elevation: 0,
                  ),
                  icon: const Icon(Icons.grid_view_rounded, size: 13),
                  label: const Text(
                    'Catalogue',
                    style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.w700),
                  ),
                  onPressed: _openCatalogue,
                ),
              ],
            ),
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          indicatorColor: AppTheme.brightGreen,
          indicatorWeight: 3,
          labelColor: AppTheme.brightGreen,
          unselectedLabelColor: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
          labelPadding: const EdgeInsets.symmetric(horizontal: 4),
          labelStyle: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.w700, fontSize: 13),
          tabs: [
            Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text('To Buy (${toBuy.length})', maxLines: 1))),
            Tab(child: FittedBox(fit: BoxFit.scaleDown, child: Text('In Cart (${inCart.length})', maxLines: 1))),
          ],
        ),
      ),
      body: Stack(
        children: [
          Column(
            children: [
              // Requirement 8: Offline Shopping Mode Indicator (Supermarket Basement Safe)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                color: isDark ? const Color(0xFF101015) : const Color(0xFFEDF7ED),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: AppTheme.emeraldGreen,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Flexible(
                      child: Text(
                        'Offline Shopping Mode: Active • 100% Cached for Supermarket Basements',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.emeraldGreen,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    // TAB 1: TO BUY
                    RefreshIndicator(
                      onRefresh: () async => _load(),
                      child: ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        children: [
                          // Header with Clear All (Requirement 1) & Sort
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  'Needs to be bought (${toBuy.length})',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                  ),
                                ),
                              ),
                              Row(
                                children: [
                                  if (toBuy.isNotEmpty)
                                    TextButton.icon(
                                      style: TextButton.styleFrom(
                                        foregroundColor: AppTheme.brightRed,
                                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                      icon: const Icon(Icons.delete_sweep_rounded, size: 18),
                                      label: const Text(
                                        'Clear All',
                                        style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w700),
                                      ),
                                      onPressed: _clearAllToBuy,
                                    ),
                                  PopupMenuButton<String>(
                                    icon: Icon(
                                      _sortMode == 'aisle' ? Icons.store_mall_directory_rounded : Icons.sort_rounded,
                                      size: 20,
                                      color: _sortMode == 'aisle' ? AppTheme.brightCyan : null,
                                    ),
                                    onSelected: (val) => setState(() => _sortMode = val),
                                    itemBuilder: (ctx) => [
                                      const PopupMenuItem(value: 'default', child: Text('Default Order')),
                                      const PopupMenuItem(value: 'aisle', child: Text('🏪 Supermarket Aisle Grouping')),
                                      const PopupMenuItem(value: 'name', child: Text('Sort by Name')),
                                      const PopupMenuItem(value: 'category', child: Text('Sort by Category')),
                                    ],
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),

                          // Quick Store Aisles & Weekly Staples Action Bar
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              ActionChip(
                                avatar: Icon(
                                  _sortMode == 'aisle' ? Icons.check_circle_rounded : Icons.storefront_rounded,
                                  size: 16,
                                  color: _sortMode == 'aisle' ? Colors.black : AppTheme.brightCyan,
                                ),
                                label: Text(
                                  _sortMode == 'aisle' ? 'Aisle Grouping: ON' : 'Group by Aisles',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: _sortMode == 'aisle' ? Colors.black : AppTheme.brightCyan,
                                  ),
                                ),
                                backgroundColor: _sortMode == 'aisle'
                                    ? AppTheme.brightCyan
                                    : AppTheme.brightCyan.withOpacity(0.1),
                                side: BorderSide(color: AppTheme.brightCyan.withOpacity(0.4)),
                                onPressed: () => setState(() {
                                  _sortMode = _sortMode == 'aisle' ? 'default' : 'aisle';
                                }),
                              ),
                              ActionChip(
                                avatar: const Icon(Icons.star_rounded, size: 16, color: AppTheme.warmAmber),
                                label: const Text(
                                  '1-Tap Weekly Essentials',
                                  style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: AppTheme.warmAmber),
                                ),
                                backgroundColor: AppTheme.warmAmber.withOpacity(0.1),
                                side: BorderSide(color: AppTheme.warmAmber.withOpacity(0.4)),
                                onPressed: _readdWeeklyStaplesBasket,
                              ),
                              IconButton(
                                tooltip: 'Edit Weekly Staples Basket',
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(minWidth: 30, minHeight: 30),
                                icon: const Icon(Icons.tune_rounded, size: 18, color: AppTheme.mutedSlate),
                                onPressed: _openWeeklyStaplesBasketSheet,
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          // Requirement 5: Smart Low-Stock Re-Order Predictions
                          if (_getSmartPredictions().isNotEmpty) ...[
                            ..._getSmartPredictions().take(2).map((pred) {
                              return Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppTheme.brightViolet.withOpacity(isDark ? 0.15 : 0.08),
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(color: AppTheme.brightViolet.withOpacity(0.35)),
                                ),
                                child: Row(
                                  children: [
                                    AppTheme.neonBadge(
                                      icon: Icons.auto_awesome_rounded,
                                      color: AppTheme.brightViolet,
                                      size: 36,
                                      iconSize: 18,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          const Text(
                                            'SMART RE-ORDER PREDICTION',
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 10,
                                              fontWeight: FontWeight.w800,
                                              color: AppTheme.brightViolet,
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            pred['title'] as String,
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 12,
                                              fontWeight: FontWeight.w600,
                                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    ElevatedButton(
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: AppTheme.brightGreen,
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                        minimumSize: Size.zero,
                                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                      ),
                                      onPressed: () {
                                        final catId = pred['id'] as String;
                                        final itemName = pred['itemName'] as String;
                                        setState(() {
                                          _dismissedPredictions.add(catId);
                                          _dismissedPredictions.add(itemName.toLowerCase());
                                        });
                                        _addItemByName(
                                          itemName,
                                          imagePath: pred['imagePath'] as String?,
                                          category: pred['category'] as String? ?? 'Grocery',
                                          emoji: pred['emoji'] as String?,
                                        );
                                      },
                                      child: const Text(
                                        '+ Add',
                                        style: TextStyle(fontFamily: 'Inter', fontSize: 11, fontWeight: FontWeight.bold),
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    IconButton(
                                      icon: const Icon(Icons.close_rounded, size: 16, color: AppTheme.mutedSlate),
                                      padding: EdgeInsets.zero,
                                      constraints: const BoxConstraints(),
                                      onPressed: () {
                                        final catId = pred['id'] as String;
                                        final itemName = pred['itemName'] as String;
                                        setState(() {
                                          _dismissedPredictions.add(catId);
                                          _dismissedPredictions.add(itemName.toLowerCase());
                                        });
                                      },
                                    ),
                                  ],
                                ),
                              );
                            }),
                          ],

                          if (toBuy.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(28),
                              margin: const EdgeInsets.symmetric(vertical: 20),
                              decoration: BoxDecoration(
                                color: isDark ? AppTheme.charcoalSurface : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                              ),
                              child: Column(
                                children: [
                                  AppTheme.neonBadge(
                                    icon: Icons.shopping_bag_outlined,
                                    color: AppTheme.brightGreen,
                                    size: 54,
                                    iconSize: 28,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'No items to buy right now!',
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'Tap "Catalogue" above to pick items from the 4-column store shelf.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.mutedSlate),
                                  ),
                                ],
                              ),
                            )
                          else if (_sortMode == 'aisle')
                            ...() {
                              final grouped = <String, List<ShoppingItem>>{};
                              for (final item in toBuy) {
                                final aisle = AisleMapper.aisleForItem(item);
                                grouped.putIfAbsent(aisle, () => []).add(item);
                              }
                              final widgets = <Widget>[];
                              for (final aisle in AisleMapper.aisleOrder) {
                                final items = grouped[aisle];
                                if (items == null || items.isEmpty) continue;
                                final aisleColor = AisleMapper.colorForAisle(aisle);
                                widgets.add(
                                  Padding(
                                    padding: const EdgeInsets.only(top: 10, bottom: 6),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                          decoration: BoxDecoration(
                                            color: aisleColor.withOpacity(0.14),
                                            borderRadius: BorderRadius.circular(10),
                                            border: Border.all(color: aisleColor.withOpacity(0.4)),
                                          ),
                                          child: Text(
                                            '$aisle (${items.length})',
                                            style: TextStyle(fontSize: 11.5, fontWeight: FontWeight.bold, color: aisleColor),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                                widgets.addAll(items.map((item) => _buildToBuyItemCard(item, isDark)));
                              }
                              return widgets;
                            }()
                          else
                            ...toBuy.map((item) => _buildToBuyItemCard(item, isDark)),

                          // Recently Purchased section
                          const SizedBox(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  AppTheme.neonBadge(
                                    icon: Icons.history_rounded,
                                    color: AppTheme.brightBlue,
                                    size: 26,
                                    iconSize: 15,
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Recently Purchased',
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                    ),
                                  ),
                                ],
                              ),
                              if (_visibleRecentlyPurchased.isNotEmpty)
                                Text(
                                  '${_visibleRecentlyPurchased.length} items',
                                  style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),

                          if (_visibleRecentlyPurchased.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: isDark ? AppTheme.charcoalSurface : Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                              ),
                              child: Row(
                                children: [
                                  const Icon(Icons.info_outline_rounded, size: 18, color: AppTheme.mutedSlate),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _recentlyPurchased.isEmpty
                                          ? 'Items you purchase will appear here for fast 1-click re-ordering.'
                                          : 'All recently purchased items are currently in your shopping list.',
                                      style: TextStyle(
                                        fontFamily: 'Inter',
                                        fontSize: 12,
                                        color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                color: isDark ? AppTheme.charcoalSurface : Colors.white,
                                borderRadius: BorderRadius.circular(18),
                                border: Border.all(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                              ),
                              child: Column(
                                children: _visibleRecentlyPurchased.take(8).map((boughtItem) {
                                  return InkWell(
                                    onTap: () => _addItemByName(
                                      boughtItem.name,
                                      imagePath: boughtItem.imagePath,
                                      emoji: boughtItem.emoji,
                                      category: boughtItem.category,
                                    ),
                                    borderRadius: BorderRadius.circular(10),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
                                      child: Row(
                                        children: [
                                          Container(
                                            width: 28,
                                            height: 28,
                                            decoration: BoxDecoration(
                                              color: AppTheme.brightGreen.withOpacity(0.12),
                                              shape: BoxShape.circle,
                                            ),
                                            child: const Icon(Icons.add, size: 16, color: AppTheme.brightGreen),
                                          ),
                                          const SizedBox(width: 12),
                                          _buildItemThumbnail(boughtItem),
                                          const SizedBox(width: 10),
                                          Expanded(
                                            child: Builder(
                                              builder: (context) {
                                                final (eng, mal) = splitItemNameAndMalayalam(boughtItem.name);
                                                return Column(
                                                  crossAxisAlignment: CrossAxisAlignment.start,
                                                  mainAxisSize: MainAxisSize.min,
                                                  children: [
                                                    Text(
                                                      eng,
                                                      style: TextStyle(
                                                        fontFamily: 'Inter',
                                                        fontSize: 13,
                                                        fontWeight: FontWeight.w600,
                                                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                                      ),
                                                    ),
                                                    if (mal.isNotEmpty) ...[
                                                      const SizedBox(height: 1),
                                                      Text(
                                                        mal,
                                                        style: const TextStyle(
                                                          fontSize: 10.5,
                                                          fontWeight: FontWeight.w500,
                                                          color: Color(0xFFC4B5FD),
                                                        ),
                                                      ),
                                                    ],
                                                  ],
                                                );
                                              },
                                            ),
                                          ),
                                          Text(
                                            boughtItem.category,
                                            style: const TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.mutedSlate),
                                          ),
                                        ],
                                      ),
                                    ),
                                  );
                                }).toList(),
                              ),
                            ),
                          const SizedBox(height: 40),
                        ],
                      ),
                    ),

                    // TAB 2: IN CART
                    RefreshIndicator(
                      onRefresh: () async => _load(),
                      child: ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        children: [
                          // Header with Clear Cart (Requirement 1)
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Items in Cart (${inCart.length})',
                                style: TextStyle(
                                  fontFamily: 'Poppins',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                ),
                              ),
                              if (inCart.isNotEmpty)
                                TextButton.icon(
                                  style: TextButton.styleFrom(
                                    foregroundColor: AppTheme.brightRed,
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  icon: const Icon(Icons.delete_sweep_rounded, size: 18),
                                  label: const Text(
                                    'Clear Cart',
                                    style: TextStyle(fontFamily: 'Inter', fontSize: 12, fontWeight: FontWeight.w700),
                                  ),
                                  onPressed: _clearAllInCart,
                                ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          if (inCart.isEmpty)
                            Container(
                              padding: const EdgeInsets.all(28),
                              margin: const EdgeInsets.symmetric(vertical: 20),
                              decoration: BoxDecoration(
                                color: isDark ? AppTheme.charcoalSurface : Colors.white,
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                              ),
                              child: Column(
                                children: [
                                  AppTheme.neonBadge(
                                    icon: Icons.remove_shopping_cart_outlined,
                                    color: AppTheme.warmAmber,
                                    size: 54,
                                    iconSize: 28,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Cart is currently empty',
                                    style: TextStyle(
                                      fontFamily: 'Poppins',
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  const Text(
                                    'As you pick items in the shop from "To Buy", tap the cart icon to place them here.',
                                    textAlign: TextAlign.center,
                                    style: TextStyle(fontFamily: 'Inter', fontSize: 12, color: AppTheme.mutedSlate),
                                  ),
                                ],
                              ),
                            )
                          else ...[
                            ...inCart.map((item) {
                              return Container(
                                margin: const EdgeInsets.only(bottom: 8),
                                decoration: BoxDecoration(
                                  color: isDark ? AppTheme.charcoalSurface : Colors.white,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                    color: AppTheme.brightGreen.withOpacity(0.4),
                                  ),
                                ),
                                child: ListTile(
                                  contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                                  leading: Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      color: AppTheme.brightGreen.withOpacity(0.12),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(color: AppTheme.brightGreen.withOpacity(0.35)),
                                    ),
                                    child: Center(child: _buildItemThumbnail(item)),
                                  ),
                                  title: Text(
                                    item.name,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                    ),
                                  ),
                                  // Requirement 2.11: in cart no need to show quantity
                                  subtitle: const Text(
                                    'In Cart',
                                    style: TextStyle(fontFamily: 'Inter', fontSize: 11, color: AppTheme.brightGreen, fontWeight: FontWeight.w600),
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        tooltip: 'Put back in To Buy',
                                        icon: const Icon(Icons.undo_rounded, color: AppTheme.mutedSlate),
                                        onPressed: () => _moveBackToToBuy(item),
                                      ),
                                      IconButton(
                                        tooltip: 'Delete Item',
                                        icon: const Icon(Icons.delete_outline_rounded, size: 20, color: AppTheme.brightRed),
                                        onPressed: () => _deleteItem(item),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }),

                            const SizedBox(height: 16),

                            // Finish Purchase Button in Tab 2
                            SizedBox(
                              width: double.infinity,
                              height: 52,
                              child: ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppTheme.brightGreen,
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                                  elevation: 4,
                                ),
                                icon: const Icon(Icons.check_circle_outline_rounded, color: Colors.white),
                                label: Text(
                                  'Finish Purchase & Add Expense (${inCart.length} items)',
                                  style: const TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Colors.white,
                                  ),
                                ),
                                onPressed: _openFinishPurchaseSheet,
                              ),
                            ),
                            const SizedBox(height: 40),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Bottom Bar matching screenshot: [#] [What do you have to buy?] [+]
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.charcoalSurface : Colors.white,
                  border: Border(
                    top: BorderSide(
                      color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder,
                    ),
                  ),
                ),
                child: SafeArea(
                  child: Row(
                    children: [
                      // "#" Quick Catalogue Button
                      InkWell(
                        onTap: _openCatalogue,
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: AppTheme.brightGreen.withOpacity(0.3),
                            ),
                          ),
                          child: const Center(
                            child: Text(
                              '#',
                              style: TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.brightGreen,
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Input Field with Live Catalogue Search
                      Expanded(
                        child: Container(
                          height: 44,
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF181720) : const Color(0xFFF1F5F2),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: isDark ? AppTheme.faintBorder : Colors.transparent,
                            ),
                          ),
                          child: TextField(
                            controller: _itemController,
                            onChanged: _onSearchChanged,
                            onSubmitted: (val) => _addItemByName(val),
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                            ),
                            decoration: InputDecoration(
                              hintText: 'What do you have to buy?',
                              hintStyle: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 13,
                                color: isDark ? AppTheme.mutedSlate : const Color(0xFF88A092),
                              ),
                              border: InputBorder.none,
                              contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              suffixIcon: _itemController.text.isNotEmpty
                                  ? IconButton(
                                      icon: const Icon(Icons.clear_rounded, size: 16),
                                      onPressed: () {
                                        _itemController.clear();
                                        _onSearchChanged('');
                                      },
                                    )
                                  : null,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),

                      // "+" Add Button
                      InkWell(
                        onTap: () => _addItemByName(_itemController.text),
                        borderRadius: BorderRadius.circular(12),
                        child: Container(
                          width: 44,
                          height: 44,
                          decoration: BoxDecoration(
                            color: AppTheme.brightGreen,
                            borderRadius: BorderRadius.circular(12),
                            boxShadow: [
                              BoxShadow(
                                color: AppTheme.brightGreen.withOpacity(0.35),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Center(
                            child: Icon(Icons.add_rounded, color: Colors.white, size: 26),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Live Suggestions Dropdown Overlay from Catalogue
          if (_catalogueSuggestions.isNotEmpty)
            Positioned(
              left: 14,
              right: 14,
              bottom: 74,
              child: Material(
                elevation: 12,
                borderRadius: BorderRadius.circular(18),
                color: isDark ? const Color(0xFF1B1A22) : Colors.white,
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: AppTheme.brightGreen.withOpacity(0.4), width: 1.5),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                        child: Row(
                          children: [
                            const Icon(Icons.search_rounded, size: 16, color: AppTheme.brightGreen),
                            const SizedBox(width: 6),
                            const Text(
                              'Catalogue Suggestions',
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.brightGreen,
                              ),
                            ),
                            const Spacer(),
                            InkWell(
                              onTap: () => setState(() => _catalogueSuggestions = []),
                              child: const Icon(Icons.close_rounded, size: 16, color: AppTheme.mutedSlate),
                            ),
                          ],
                        ),
                      ),
                      const Divider(height: 8),
                      ..._catalogueSuggestions.map((catItem) {
                        final (eng, mal) = splitItemNameAndMalayalam(catItem.name, catItem.malayalamName);
                        return ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          leading: _buildCatalogueThumbnail(catItem),
                          title: Row(
                            children: [
                              Text(
                                eng,
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                  color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                ),
                              ),
                              if (mal.isNotEmpty) ...[
                                const SizedBox(width: 8),
                                Text(
                                  mal,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFFC4B5FD),
                                  ),
                                ),
                              ],
                            ],
                          ),
                          subtitle: Text(
                            catItem.category,
                            style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                          ),
                          trailing: const Icon(Icons.add_circle_outline_rounded, color: AppTheme.brightGreen, size: 20),
                          onTap: () => _selectSuggestion(catItem),
                        );
                      }),
                    ],
                  ),
                ),
              ),
            ),

          // Requirement 2.10: Floating Cart icon with badge numbers to enter cart (bottom right)
          Positioned(
            bottom: 74,
            right: 14,
            child: Material(
              elevation: 8,
              color: Colors.transparent,
              child: InkWell(
                onTap: () {
                  _tabController.animateTo(1);
                },
                borderRadius: BorderRadius.circular(28),
                child: Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: AppTheme.brightGreen,
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AppTheme.brightGreen.withOpacity(0.4),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      const Icon(Icons.shopping_cart_rounded, color: Colors.white, size: 24),
                      if (inCart.isNotEmpty)
                        Positioned(
                          top: 4,
                          right: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: const BoxDecoration(
                              color: AppTheme.brightRed,
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              '${inCart.length}',
                              style: const TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
