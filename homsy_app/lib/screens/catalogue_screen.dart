import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:uuid/uuid.dart';
import '../models/catalogue_item.dart';
import '../services/storage_service.dart';
import '../services/cloud_sync_service.dart';
import '../theme/app_theme.dart';
import '../widgets/universal_image.dart';
import '../utils/malayalam_dictionary.dart';
import '../utils/image_optimizer.dart';

class CatalogueScreen extends StatefulWidget {
  final StorageService storage;
  final Set<String> alreadyInListNames;

  const CatalogueScreen({
    super.key,
    required this.storage,
    this.alreadyInListNames = const {},
  });

  @override
  State<CatalogueScreen> createState() => _CatalogueScreenState();
}

class _CatalogueScreenState extends State<CatalogueScreen> with TickerProviderStateMixin {
  late List<CatalogueItem> _catalogue;
  final Set<CatalogueItem> _selectedItems = {};
  String _searchQuery = '';
  final TextEditingController _searchController = TextEditingController();
  late TabController _tabController;
  final ScrollController _categoryScrollController = ScrollController();
  double _lastScreenWidth = 400.0;
  bool get _isAdmin => widget.storage.getLoggedInMember()?.isAdmin ?? false;
  String get _selectedCategory => _categories[_tabController.index.clamp(0, _categories.length - 1)];

  final List<String> _categories = [
    'All',
    'Recent',
    'Fruits',
    'Vegetables',
    'Bakery & Pastry',
    'Dairy & Eggs',
    'Meat & Fish',
    'Nuts & Snacks',
    'Pantry & Spices',
    'Drinks',
    'Cleaning & Household',
  ];

  final Map<String, String> _categoryIcons = {
    'All': '✨',
    'Recent': '🕒',
    'Fruits': '🍎',
    'Vegetables': '🥬',
    'Bakery & Pastry': '🍞',
    'Dairy & Eggs': '🥛',
    'Meat & Fish': '🥩',
    'Nuts & Snacks': '🥜',
    'Pantry & Spices': '🌾',
    'Drinks': '🥤',
    'Cleaning & Household': '🧹',
  };

  @override
  void initState() {
    super.initState();
    _catalogue = widget.storage.getCatalogue();
    widget.storage.addListener(_onStorageChanged);
    _tabController = TabController(length: _categories.length, vsync: this);
    _tabController.addListener(_handleTabChanged);
  }

  @override
  void dispose() {
    widget.storage.removeListener(_onStorageChanged);
    _tabController.removeListener(_handleTabChanged);
    _tabController.dispose();
    _searchController.dispose();
    _categoryScrollController.dispose();
    super.dispose();
  }

  void _handleTabChanged() {
    if (!mounted) return;
    if (!_tabController.indexIsChanging) {
      AppTheme.triggerHaptic('light');
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _scrollToCategoryPill(_tabController.index);
      });
    }
  }

  void _onStorageChanged() {
    if (!mounted) return;
    final fresh = widget.storage.getCatalogue();
    bool changed = fresh.length != _catalogue.length;
    if (!changed) {
      for (int i = 0; i < fresh.length; i++) {
        final a = fresh[i];
        final b = _catalogue[i];
        if (a.id != b.id ||
            a.name != b.name ||
            a.malayalamName != b.malayalamName ||
            a.orderIndex != b.orderIndex ||
            a.customImagePath?.length != b.customImagePath?.length ||
            a.lastUpdated != b.lastUpdated) {
          changed = true;
          break;
        }
      }
    }
    if (changed) {
      setState(() {
        _catalogue = fresh;
      });
    }
  }

  void _load() {
    if (!mounted) return;
    setState(() {
      _catalogue = widget.storage.getCatalogue();
    });
  }

  bool _isItemAlreadyInList(CatalogueItem item) {
    if (widget.alreadyInListNames.isEmpty) return false;
    final raw = item.name.trim().toLowerCase();
    final (eng, _) = splitItemNameAndMalayalam(item.name, item.malayalamName);
    return widget.alreadyInListNames.contains(raw) ||
        widget.alreadyInListNames.contains(eng.trim().toLowerCase());
  }

  void _toggleSelect(CatalogueItem item) {
    if (_isItemAlreadyInList(item)) return;
    setState(() {
      if (_selectedItems.any((i) => i.id == item.id)) {
        _selectedItems.removeWhere((i) => i.id == item.id);
      } else {
        _selectedItems.add(item);
      }
    });
  }

  void _finishSelection() {
    Navigator.pop(context, _selectedItems.toList());
  }

  List<CatalogueItem> _getItemsForCategory(String category) {
    List<CatalogueItem> base;
    if (category == 'All') {
      base = List<CatalogueItem>.from(_catalogue);
    } else if (category == 'Recent') {
      final recentPurchased = widget.storage.getRecentlyPurchased();
      final recentNames = recentPurchased.map((r) => r.name.trim().toLowerCase()).toSet();
      base = _catalogue.where((item) => recentNames.contains(item.name.trim().toLowerCase())).toList();
    } else {
      base = _catalogue.where((item) => item.category == category).toList();
    }

    // Unselected/available items appear FIRST; already-in-list items move to bottom
    base.sort((a, b) {
      final aInList = _isItemAlreadyInList(a) ? 1 : 0;
      final bInList = _isItemAlreadyInList(b) ? 1 : 0;
      if (aInList != bInList) return aInList.compareTo(bInList);
      final cmp = a.orderIndex.compareTo(b.orderIndex);
      return cmp != 0 ? cmp : a.name.toLowerCase().compareTo(b.name.toLowerCase());
    });

    if (_searchQuery.isEmpty) return base;

    final q = _searchQuery.toLowerCase();
    return base.where((item) =>
      item.name.toLowerCase().contains(q) ||
      item.category.toLowerCase().contains(q) ||
      (item.malayalamName != null && item.malayalamName!.contains(q))
    ).toList();
  }

  void _onCategoryTapped(int index) {
    HapticFeedback.selectionClick();
    _tabController.animateTo(index, duration: const Duration(milliseconds: 280), curve: Curves.easeInOutCubic);
    _scrollToCategoryPill(index);
  }

  void _scrollToCategoryPill(int index) {
    if (!_categoryScrollController.hasClients || !mounted) return;
    const pillWidth = 108.0;
    final screenW = _lastScreenWidth;
    final targetOffset = (index * pillWidth) - (screenW / 2) + (pillWidth / 2);
    final maxScroll = _categoryScrollController.position.maxScrollExtent;
    final clamped = targetOffset.clamp(0.0, maxScroll);
    _categoryScrollController.animateTo(
      clamped,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
  }

  (String, String) _inferCategoryAndEmoji(String name) {
    final lower = name.toLowerCase().trim();
    if (lower.isEmpty) return (_selectedCategory != 'All' ? _selectedCategory : 'Fruits', '🍎');

    // Fruits
    if (lower.contains('apple') || lower.contains('banana') || lower.contains('grape') ||
        lower.contains('orange') || lower.contains('berry') || lower.contains('mango') ||
        lower.contains('melon') || lower.contains('lemon') || lower.contains('peach') ||
        lower.contains('pear') || lower.contains('cherry') || lower.contains('fruit') ||
        lower.contains('avocado') || lower.contains('date') || lower.contains('fig') ||
        lower.contains('plum') || lower.contains('kiwi') || lower.contains('watermelon') ||
        lower.contains('pineapple') || lower.contains('papaya') || lower.contains('guava')) {
      if (lower.contains('banana')) return ('Fruits', '🍌');
      if (lower.contains('grape')) return ('Fruits', '🍇');
      if (lower.contains('orange') || lower.contains('tangerine') || lower.contains('clementine')) return ('Fruits', '🍊');
      if (lower.contains('lemon') || lower.contains('lime')) return ('Fruits', '🍋');
      if (lower.contains('strawberry')) return ('Fruits', '🍓');
      if (lower.contains('cherry')) return ('Fruits', '🍒');
      if (lower.contains('peach')) return ('Fruits', '🍑');
      if (lower.contains('mango')) return ('Fruits', '🥭');
      if (lower.contains('watermelon') || lower.contains('melon')) return ('Fruits', '🍉');
      if (lower.contains('pineapple')) return ('Fruits', '🍍');
      if (lower.contains('avocado')) return ('Fruits', '🥑');
      return ('Fruits', '🍎');
    }

    // Vegetables
    if (lower.contains('tomato') || lower.contains('potato') || lower.contains('onion') ||
        lower.contains('garlic') || lower.contains('cucumber') || lower.contains('carrot') ||
        lower.contains('salad') || lower.contains('lettuce') || lower.contains('spinach') ||
        lower.contains('cabbage') || lower.contains('broccoli') || lower.contains('pepper') ||
        lower.contains('capsicum') || lower.contains('bell pepper') ||
        lower.contains('chilli') || lower.contains('ginger') || lower.contains('corn') ||
        lower.contains('pea') || lower.contains('bean') || lower.contains('eggplant') ||
        lower.contains('zucchini') || lower.contains('mushroom') || lower.contains('cauliflower') ||
        lower.contains('herb') || lower.contains('coriander') || lower.contains('mint') ||
        lower.contains('vegetable') || lower.contains('veg')) {
      if (lower.contains('capsicum') || lower.contains('bell pepper') || lower.contains('capsic')) return ('Vegetables', '🫑');
      if (lower.contains('pepper')) return ('Vegetables', '🫑');
      if (lower.contains('carrot')) return ('Vegetables', '🥕');
      if (lower.contains('corn')) return ('Vegetables', '🌽');
      if (lower.contains('chilli') || lower.contains('chili')) return ('Vegetables', '🌶️');
      if (lower.contains('potato')) return ('Vegetables', '🥔');
      if (lower.contains('tomato')) return ('Vegetables', '🍅');
      if (lower.contains('cucumber') || lower.contains('zucchini')) return ('Vegetables', '🥒');
      if (lower.contains('garlic')) return ('Vegetables', '🧄');
      if (lower.contains('onion')) return ('Vegetables', '🧅');
      if (lower.contains('broccoli')) return ('Vegetables', '🥦');
      if (lower.contains('mushroom')) return ('Vegetables', '🍄');
      return ('Vegetables', '🥬');
    }

    // Bakery & Pastry
    if (lower.contains('bread') || lower.contains('khubz') || lower.contains('roti') ||
        lower.contains('croissant') || lower.contains('cake') || lower.contains('pastry') ||
        lower.contains('donut') || lower.contains('bun') || lower.contains('toast') ||
        lower.contains('bagel') || lower.contains('muffin') || lower.contains('cookie') ||
        lower.contains('biscuit') || lower.contains('bakery') || lower.contains('pancake') ||
        lower.contains('waffle')) {
      if (lower.contains('croissant')) return ('Bakery & Pastry', '🥐');
      if (lower.contains('cake')) return ('Bakery & Pastry', '🍰');
      if (lower.contains('cookie') || lower.contains('biscuit')) return ('Bakery & Pastry', '🍪');
      if (lower.contains('donut')) return ('Bakery & Pastry', '🍩');
      return ('Bakery & Pastry', '🍞');
    }

    // Dairy & Eggs
    if (lower.contains('milk') || lower.contains('cheese') || lower.contains('egg') ||
        lower.contains('butter') || lower.contains('yogurt') || lower.contains('yoghurt') ||
        lower.contains('cream') || lower.contains('paneer') || lower.contains('laban') ||
        lower.contains('dairy') || lower.contains('mayo') || lower.contains('mayonnaise')) {
      if (lower.contains('egg')) return ('Dairy & Eggs', '🥚');
      if (lower.contains('cheese')) return ('Dairy & Eggs', '🧀');
      if (lower.contains('butter')) return ('Dairy & Eggs', '🧈');
      return ('Dairy & Eggs', '🥛');
    }

    // Meat & Fish
    if (lower.contains('chicken') || lower.contains('beef') || lower.contains('mutton') ||
        lower.contains('meat') || lower.contains('fish') || lower.contains('prawn') ||
        lower.contains('shrimp') || lower.contains('tuna') || lower.contains('salmon') ||
        lower.contains('sausage') || lower.contains('ham') || lower.contains('steak') ||
        lower.contains('lamb')) {
      if (lower.contains('chicken') || lower.contains('poultry')) return ('Meat & Fish', '🍗');
      if (lower.contains('fish') || lower.contains('tuna') || lower.contains('salmon')) return ('Meat & Fish', '🐟');
      if (lower.contains('prawn') || lower.contains('shrimp')) return ('Meat & Fish', '🦐');
      return ('Meat & Fish', '🥩');
    }

    // Drinks
    if (lower.contains('water') || lower.contains('juice') || lower.contains('tea') ||
        lower.contains('coffee') || lower.contains('soda') || lower.contains('cola') ||
        lower.contains('pepsi') || lower.contains('drink') || lower.contains('sprite') ||
        lower.contains('beverage')) {
      if (lower.contains('tea')) return ('Drinks', '🍵');
      if (lower.contains('coffee')) return ('Drinks', '☕');
      if (lower.contains('juice')) return ('Drinks', '🧃');
      if (lower.contains('water')) return ('Drinks', '💧');
      return ('Drinks', '🥤');
    }

    // Nuts & Snacks
    if (lower.contains('nut') || lower.contains('almond') || lower.contains('cashew') ||
        lower.contains('pistachio') || lower.contains('peanut') || lower.contains('walnut') ||
        lower.contains('chip') || lower.contains('crisp') || lower.contains('popcorn') ||
        lower.contains('snack') || lower.contains('chocolate') || lower.contains('candy')) {
      if (lower.contains('chocolate')) return ('Nuts & Snacks', '🍫');
      if (lower.contains('popcorn')) return ('Nuts & Snacks', '🍿');
      return ('Nuts & Snacks', '🥜');
    }

    // Cleaning & Household
    if (lower.contains('clean') || lower.contains('soap') || lower.contains('detergent') ||
        lower.contains('sponge') || lower.contains('tissue') || lower.contains('bleach') ||
        lower.contains('trash') || lower.contains('garbage') || lower.contains('bag') ||
        lower.contains('wash') || lower.contains('shampoo') || lower.contains('paste') ||
        lower.contains('brush') || lower.contains('mop') || lower.contains('broom') ||
        lower.contains('wipe')) {
      if (lower.contains('soap')) return ('Cleaning & Household', '🧼');
      if (lower.contains('tissue')) return ('Cleaning & Household', '🧻');
      return ('Cleaning & Household', '🧹');
    }

    // Pantry & Spices
    if (lower.contains('rice') || lower.contains('oil') || lower.contains('salt') ||
        lower.contains('sugar') || lower.contains('spice') || lower.contains('flour') ||
        lower.contains('pepper powder') || lower.contains('chilli powder') ||
        lower.contains('masala') || lower.contains('pasta') || lower.contains('noodle') ||
        lower.contains('sauce') || lower.contains('vinegar') || lower.contains('dal') ||
        lower.contains('lentil') || lower.contains('atta') || lower.contains('pantry')) {
      if (lower.contains('salt') || lower.contains('sugar')) return ('Pantry & Spices', '🧂');
      if (lower.contains('oil')) return ('Pantry & Spices', '🫒');
      return ('Pantry & Spices', '🌾');
    }

    return (_selectedCategory != 'All' ? _selectedCategory : 'Pantry & Spices', '🛒');
  }

  Future<void> _openAddOrEditItemModal([CatalogueItem? existing]) async {
    final currentMember = widget.storage.getLoggedInMember();
    if (!(currentMember?.isAdmin ?? false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can add or edit items in the catalogue!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final (initialEng, initialMal) = splitItemNameAndMalayalam(existing?.name ?? '', existing?.malayalamName);
    final nameController = TextEditingController(text: initialEng);
    final malayalamController = TextEditingController(text: initialMal);
    String category = existing?.category ?? (_selectedCategory == 'All' ? 'Fruits' : _selectedCategory);
    String? customPath = existing?.customImagePath;
    String emoji = (existing?.emoji != null && existing!.emoji != '🛒')
        ? existing.emoji!
        : (_inferCategoryAndEmoji(existing?.name ?? '').$2 != '🛒'
            ? _inferCategoryAndEmoji(existing?.name ?? '').$2
            : (_categoryIcons[category] ?? '🍎'));

    final isDark = AppTheme.isDark(context);
    final outerBottom = MediaQuery.viewPaddingOf(context).bottom;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: isDark ? AppTheme.charcoalSurface : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            final safeBottom = outerBottom > MediaQuery.viewPaddingOf(ctx).bottom
                ? outerBottom
                : MediaQuery.viewPaddingOf(ctx).bottom;
            return SafeArea(
              top: false,
              bottom: true,
              child: Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 24,
                  bottom: MediaQuery.viewInsetsOf(ctx).bottom + safeBottom + 28,
                ),
                child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          existing == null ? 'Add Product to Catalogue' : 'Edit Product',
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    TextField(
                      controller: nameController,
                      onChanged: (val) {
                        if (val.trim().isNotEmpty) {
                          final suggestedMal = suggestMalayalamName(val);
                          final (suggestedCat, suggestedEmoji) = _inferCategoryAndEmoji(val);
                          setModalState(() {
                            if (existing == null || malayalamController.text.isEmpty) {
                              malayalamController.text = suggestedMal;
                            }
                            if (existing == null) {
                              category = suggestedCat;
                              emoji = suggestedEmoji;
                            }
                          });
                        }
                      },
                      style: TextStyle(
                        fontFamily: 'Inter',
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Product Name (English)',
                        hintText: 'e.g. Red Apples, Chicken Tikka, Khubz',
                        helperText: existing == null ? 'Category & Malayalam name suggested automatically' : null,
                        helperStyle: const TextStyle(color: AppTheme.electricPurple, fontSize: 11),
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: malayalamController,
                      style: TextStyle(
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                        fontWeight: FontWeight.w600,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Malayalam Name (മലയാളം)',
                        hintText: 'e.g. തക്കാളി, ഉള്ളി, പച്ചമുളക്',
                        helperText: 'Auto-suggested from English. Tap to edit or correct if needed.',
                        helperStyle: const TextStyle(color: Color(0xFFC4B5FD), fontSize: 11),
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text('Category', style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: _categories.where((c) => c != 'All').map((cat) {
                        final isSel = category == cat;
                        return ChoiceChip(
                          label: Text('${_categoryIcons[cat] ?? ""} $cat'),
                          selected: isSel,
                          selectedColor: AppTheme.electricPurple,
                          backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          labelStyle: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isSel ? Colors.white : (isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted),
                          ),
                          onSelected: (val) {
                            if (val) setModalState(() => category = cat);
                          },
                        );
                      }).toList(),
                    ),
                    const SizedBox(height: 16),
                    const Text('Product Image / Icon', style: TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w600)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Container(
                          width: 64,
                          height: 64,
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: AppTheme.electricPurple.withOpacity(0.4)),
                          ),
                          child: Center(
                            child: (customPath != null && customPath!.isNotEmpty)
                                ? UniversalImage(
                                    imagePath: customPath,
                                    width: 56,
                                    height: 56,
                                    fit: BoxFit.cover,
                                    borderRadius: BorderRadius.circular(14),
                                    placeholder: Text(emoji, style: const TextStyle(fontSize: 32)),
                                    errorWidget: Text(emoji, style: const TextStyle(fontSize: 32)),
                                  )
                                : Text(emoji, style: const TextStyle(fontSize: 32)),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppTheme.electricPurple,
                              side: const BorderSide(color: AppTheme.electricPurple),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: const Icon(Icons.photo_camera_rounded, size: 18),
                            label: Text(customPath != null ? 'Change Photo / PNG' : 'Upload PNG Image'),
                            onPressed: () async {
                              final picker = ImagePicker();
                              final picked = await picker.pickImage(
                                source: ImageSource.gallery,
                                maxWidth: 400,
                                maxHeight: 400,
                                imageQuality: 80,
                              );
                              if (picked != null) {
                                try {
                                  final bytes = await picked.readAsBytes();
                                  final compressed = await ImageOptimizer.compressBytesToDataUri(bytes, maxDim: 160);
                                  setModalState(() {
                                    customPath = compressed;
                                  });
                                } catch (_) {
                                  setModalState(() {
                                    customPath = picked.path;
                                  });
                                }
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.electricPurple,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () async {
                          final name = nameController.text.trim();
                          final malName = malayalamController.text.trim();
                          if (name.isEmpty) return;

                          if (existing == null) {
                            final newItem = CatalogueItem(
                              id: const Uuid().v4(),
                              name: name,
                              malayalamName: malName.isNotEmpty ? malName : null,
                              category: category,
                              customImagePath: customPath,
                              emoji: emoji,
                            );
                            await widget.storage.addCatalogueItem(newItem);
                            CloudSyncService().syncNow(widget.storage, pushFirst: true);
                          } else {
                            final updated = existing.copyWith(
                              name: name,
                              malayalamName: malName.isNotEmpty ? malName : null,
                              category: category,
                              customImagePath: customPath,
                              emoji: emoji,
                            );
                            await widget.storage.updateCatalogueItem(updated);
                            CloudSyncService().syncNow(widget.storage, pushFirst: true);
                          }
                          _load();
                          if (ctx.mounted) Navigator.pop(ctx);
                        },
                        child: Text(
                          existing == null ? 'Add Product to Catalogue' : 'Save Changes',
                          style: const TextStyle(fontFamily: 'Inter', fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            );
          },
        );
      },
    );
  }

  void _showItemOptions(CatalogueItem item) {
    final currentMember = widget.storage.getLoggedInMember();
    if (!(currentMember?.isAdmin ?? false)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('🔒 Only an Admin can edit or delete catalogue items!'),
          backgroundColor: AppTheme.brightRed,
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }
    final isDark = AppTheme.isDark(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? AppTheme.charcoalSurface : Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: AppTheme.neonBadge(icon: Icons.edit_rounded, color: AppTheme.electricPurple),
              title: Text('Edit "${item.name}"', style: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600)),
              onTap: () {
                Navigator.pop(ctx);
                _openAddOrEditItemModal(item);
              },
            ),
            ListTile(
              leading: AppTheme.neonBadge(icon: Icons.delete_outline_rounded, color: AppTheme.neonRose),
              title: Text('Delete "${item.name}" from Catalogue', style: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, color: AppTheme.neonRose)),
              onTap: () async {
                final confirmed = await AppTheme.confirmDelete(
                  context,
                  title: 'Delete Product',
                  message: 'Are you sure you want to delete "${item.name}" from the catalogue?',
                );
                if (confirmed) {
                  if (ctx.mounted) Navigator.pop(ctx);
                  await widget.storage.deleteCatalogueItem(item.id);
                  CloudSyncService().syncNow(widget.storage, pushFirst: true);
                  _load();
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildItemVisual(CatalogueItem item, {double? size}) {
    final effectivePath = item.customImagePath ?? item.assetPath;
    final emojiSize = (size != null) ? (size * 0.68).clamp(44.0, 160.0) : 56.0;

    if (effectivePath != null && effectivePath.isNotEmpty) {
      return UniversalImage(
        imagePath: effectivePath,
        width: size,
        height: size,
        fit: BoxFit.contain,
        placeholder: Center(
          child: Text(item.emoji ?? '🍎', style: TextStyle(fontSize: emojiSize)),
        ),
        errorWidget: Center(
          child: Text(item.emoji ?? '🍎', style: TextStyle(fontSize: emojiSize)),
        ),
      );
    }
    return Center(
      child: Text(item.emoji ?? '🍎', style: TextStyle(fontSize: emojiSize)),
    );
  }

  void _openReorderModal() {
    if (!_isAdmin) return;
    final currentCat = _selectedCategory;
    final itemsToReorder = List<CatalogueItem>.from(_getItemsForCategory(currentCat));

    if (itemsToReorder.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('No products in this category to arrange!')),
      );
      return;
    }

    final isDark = AppTheme.isDark(context);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: AppTheme.surfaceColor(context),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return SafeArea(
              child: Container(
                height: MediaQuery.sizeOf(context).height * 0.80,
                padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Arrange Products Order',
                              style: TextStyle(
                                fontFamily: 'Poppins',
                                fontSize: 17,
                                fontWeight: FontWeight.bold,
                                color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                              ),
                            ),
                            Text(
                              '$currentCat Category • Drag handle or use arrows',
                              style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const Divider(height: 20),
                    Expanded(
                      child: ReorderableListView.builder(
                        itemCount: itemsToReorder.length,
                        onReorder: (oldIndex, newIndex) {
                          setSheetState(() {
                            if (oldIndex < newIndex) newIndex -= 1;
                            final item = itemsToReorder.removeAt(oldIndex);
                            itemsToReorder.insert(newIndex, item);
                          });
                        },
                        itemBuilder: (context, index) {
                          final item = itemsToReorder[index];
                          final (eng, mal) = splitItemNameAndMalayalam(item.name, item.malayalamName);
                          return Container(
                            key: ValueKey(item.id),
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 26,
                                  height: 26,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: AppTheme.electricPurple.withOpacity(0.15),
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '${index + 1}',
                                    style: const TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                      color: AppTheme.electricPurple,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                SizedBox(
                                  width: 34,
                                  height: 34,
                                  child: _buildItemVisual(item, size: 34),
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    mainAxisSize: MainAxisSize.min,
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
                                      if (mal.isNotEmpty)
                                        Text(
                                          mal,
                                          style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                        ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  icon: const Icon(Icons.arrow_upward_rounded, size: 18),
                                  tooltip: 'Move Up',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                  onPressed: index > 0
                                      ? () {
                                          setSheetState(() {
                                            final item = itemsToReorder.removeAt(index);
                                            itemsToReorder.insert(index - 1, item);
                                          });
                                        }
                                      : null,
                                ),
                                IconButton(
                                  icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                                  tooltip: 'Move Down',
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
                                  onPressed: index < itemsToReorder.length - 1
                                      ? () {
                                          setSheetState(() {
                                            final item = itemsToReorder.removeAt(index);
                                            itemsToReorder.insert(index + 1, item);
                                          });
                                        }
                                      : null,
                                ),
                                const SizedBox(width: 4),
                                const Icon(Icons.drag_handle_rounded, color: AppTheme.mutedSlate),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      height: 48,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.electricPurple,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        icon: const Icon(Icons.check_rounded, size: 20),
                        label: const Text(
                          'Save Products Order',
                          style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.bold, fontSize: 15),
                        ),
                        onPressed: () async {
                          final allItems = List<CatalogueItem>.from(widget.storage.getCatalogue());
                          final Map<String, int> orderMap = {};
                          for (int i = 0; i < itemsToReorder.length; i++) {
                            orderMap[itemsToReorder[i].id] = i;
                          }

                          final updatedCatalogue = allItems.map((c) {
                            if (orderMap.containsKey(c.id)) {
                              return c.copyWith(orderIndex: orderMap[c.id]);
                            }
                            return c;
                          }).toList();

                          await widget.storage.saveCatalogue(updatedCatalogue);
                          CloudSyncService().syncNow(widget.storage, pushFirst: true);
                          _load();
                          if (ctx.mounted) Navigator.pop(ctx);
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('✅ New product order saved for $currentCat!'),
                                backgroundColor: AppTheme.brightGreen,
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  void _showEnlargedProductDialog(CatalogueItem item, double cardVisualSize) {
    final isDark = AppTheme.isDark(context);
    final (eng, mal) = splitItemNameAndMalayalam(item.name, item.malayalamName);
    final enlargedSize = (cardVisualSize * 2.0).clamp(180.0, (_lastScreenWidth * 0.72).clamp(200.0, 420.0));

    showDialog(
      context: context,
      builder: (dCtx) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            final isSelected = _selectedItems.any((i) => i.id == item.id);
            return Dialog(
              backgroundColor: isDark ? AppTheme.charcoalSurface : Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
              insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppTheme.electricPurple.withOpacity(0.14),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${_categoryIcons[item.category] ?? "🛒"} ${item.category}',
                            style: const TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.electricPurple,
                            ),
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded, size: 22),
                          padding: EdgeInsets.zero,
                          constraints: const BoxConstraints(),
                          onPressed: () => Navigator.pop(dCtx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      width: enlargedSize + 24,
                      height: enlargedSize + 24,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF6F8FA),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: AppTheme.electricPurple.withOpacity(0.35)),
                      ),
                      child: InteractiveViewer(
                        minScale: 0.8,
                        maxScale: 3.5,
                        child: Center(
                          child: SizedBox(
                            width: enlargedSize,
                            height: enlargedSize,
                            child: _buildItemVisual(item, size: enlargedSize),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      eng,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                      ),
                    ),
                    if (mal.isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        mal,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                          color: isDark ? const Color(0xFFC4B5FD) : const Color(0xFF7C3AED),
                        ),
                      ),
                    ],
                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => Navigator.pop(dCtx),
                            style: OutlinedButton.styleFrom(
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            child: const Text('Close'),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: isSelected ? AppTheme.brightRed : AppTheme.electricPurple,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            ),
                            icon: Icon(isSelected ? Icons.remove_shopping_cart_rounded : Icons.add_shopping_cart_rounded, size: 16),
                            label: Text(isSelected ? 'Deselect' : 'Select', style: const TextStyle(fontWeight: FontWeight.bold)),
                            onPressed: () {
                              _toggleSelect(item);
                              setDialogState(() {});
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Widget _buildProductCard(
    CatalogueItem item,
    bool isSelected,
    bool isDark,
    bool isWide,
    double cardVisualSize,
  ) {
    final (eng, mal) = splitItemNameAndMalayalam(item.name, item.malayalamName);
    final bool alreadyInList = _isItemAlreadyInList(item);
    return GestureDetector(
      onTap: alreadyInList ? null : () => _toggleSelect(item),
      onLongPress: () => _showItemOptions(item),
      child: Opacity(
        opacity: alreadyInList ? 0.48 : 1.0,
        child: Column(
          children: [
            Expanded(
              child: Container(
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.charcoalSurface : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: alreadyInList
                        ? AppTheme.brightGreen.withOpacity(0.55)
                        : isSelected
                            ? AppTheme.electricPurple
                            : (isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                    width: (isSelected || alreadyInList) ? 1.8 : 1.0,
                  ),
                  boxShadow: (!alreadyInList && isSelected)
                      ? [
                          BoxShadow(
                            color: AppTheme.electricPurple.withOpacity(0.3),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Stack(
                  children: [
                    // Centered Perfectly-Fitted Product Visual
                    Center(
                      child: Padding(
                        padding: EdgeInsets.all(isWide ? 8.0 : 5.0),
                        child: FractionallySizedBox(
                          widthFactor: 0.88,
                          heightFactor: 0.88,
                          child: FittedBox(
                            fit: BoxFit.contain,
                            child: _buildItemVisual(item, size: cardVisualSize),
                          ),
                        ),
                      ),
                    ),

                    if (alreadyInList)
                      Positioned(
                        top: isWide ? 6 : 5,
                        right: isWide ? 6 : 5,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: AppTheme.brightGreen,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Text(
                            'IN LIST',
                            style: TextStyle(fontSize: 8.5, fontWeight: FontWeight.bold, color: Colors.black),
                          ),
                        ),
                      )
                    // Circular Checkmark Indicator on top-right when selected
                    else if (isSelected)
                      Positioned(
                        top: isWide ? 8 : 6,
                        right: isWide ? 8 : 6,
                        child: Container(
                          width: isWide ? 22 : 18,
                          height: isWide ? 22 : 18,
                          decoration: const BoxDecoration(
                            color: AppTheme.electricPurple,
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.check,
                            size: isWide ? 14 : 12,
                            color: Colors.white,
                          ),
                        ),
                      ),

                  // Small 2X Zoom Icon on bottom-right for every product
                  Positioned(
                    bottom: isWide ? 6 : 4,
                    right: isWide ? 6 : 4,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => _showEnlargedProductDialog(item, cardVisualSize),
                      child: Tooltip(
                        message: 'Zoom 2X',
                        child: Container(
                          width: isWide ? 26 : 22,
                          height: isWide ? 26 : 22,
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.black.withOpacity(0.55)
                                : Colors.white.withOpacity(0.88),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: isDark
                                  ? Colors.white.withOpacity(0.18)
                                  : Colors.black.withOpacity(0.12),
                            ),
                          ),
                          child: Icon(
                            Icons.zoom_in_rounded,
                            size: isWide ? 15 : 13,
                            color: isDark ? Colors.white70 : AppTheme.lightTextDark,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                ),
              ),
            ),
            const SizedBox(height: 5),
            // Product Title Below (English above, Malayalam below)
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  eng,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Inter',
                    fontSize: isWide ? 13 : 11.5,
                    fontWeight: (isSelected || alreadyInList) ? FontWeight.w700 : FontWeight.w600,
                    color: alreadyInList
                        ? AppTheme.brightGreen
                        : isSelected
                            ? AppTheme.electricPurple
                            : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                  ),
                ),
                if (mal.isNotEmpty) ...[
                  const SizedBox(height: 1.5),
                  Text(
                    mal,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: isWide ? 11.5 : 10,
                      fontWeight: FontWeight.w500,
                      color: isSelected
                          ? AppTheme.electricPurple.withOpacity(0.9)
                          : (isDark ? const Color(0xFFC4B5FD) : const Color(0xFF7C3AED)),
                    ),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryPage(
    String category,
    int crossAxisCount,
    double childRatio,
    bool isWide,
    bool isDark,
    double cardVisualSize,
  ) {
    final itemsForCat = _getItemsForCategory(category);

    if (itemsForCat.isEmpty) {
      return KeyedSubtree(
        key: ValueKey<String>('cat_page_$category'),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                category == 'Recent' ? '🕒' : '📦',
                style: const TextStyle(fontSize: 48),
              ),
              const SizedBox(height: 12),
              Text(
                category == 'Recent'
                    ? 'No recently purchased products yet.\nItems you purchase will appear here!'
                    : 'No products found in this category.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontSize: 13,
                  color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return KeyedSubtree(
      key: ValueKey<String>('cat_page_$category'),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: GridView.builder(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: crossAxisCount,
              childAspectRatio: childRatio,
              mainAxisSpacing: 14,
              crossAxisSpacing: isWide ? 12 : 10,
            ),
            itemCount: itemsForCat.length,
            itemBuilder: (context, index) {
              final item = itemsForCat[index];
              final isSelected = _selectedItems.any((i) => i.id == item.id);
              return _buildProductCard(item, isSelected, isDark, isWide, cardVisualSize);
            },
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);
    final screenW = MediaQuery.sizeOf(context).width;
    _lastScreenWidth = screenW;

    // Columns: 3 for mobile (<600), 5 for tablet (native >=600 or web 600-899), 6 for web (>=900)
    final int crossAxisCount;
    if (screenW < 600) {
      crossAxisCount = 3;
    } else if (kIsWeb && screenW >= 900) {
      crossAxisCount = 6;
    } else {
      crossAxisCount = 5;
    }
    final isWide = crossAxisCount >= 5;
    final double childRatio = crossAxisCount == 3
        ? 0.76
        : (crossAxisCount == 5 ? 0.84 : 0.88);
    final double spacing = isWide ? 12.0 : 10.0;
    final double effectiveW = screenW.clamp(280.0, 1200.0);
    final double cardWidth = (effectiveW - 32.0 - (crossAxisCount - 1) * spacing) / crossAxisCount;
    final double cardVisualSize = (cardWidth * 0.82).clamp(64.0, 140.0);

    return Scaffold(
      backgroundColor: AppTheme.bg(context),
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top Bar: [X] [Search Products...] [Sync] [Done]
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    icon: Icon(
                      Icons.close_rounded,
                      size: 24,
                      color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                    ),
                    onPressed: () => Navigator.pop(context),
                  ),
                  const SizedBox(width: 4),
                  Expanded(
                    child: Container(
                      height: 42,
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF181720) : const Color(0xFFF1F5F2),
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(
                          color: isDark ? AppTheme.faintBorder : Colors.transparent,
                        ),
                      ),
                      child: TextField(
                        controller: _searchController,
                        onChanged: (val) => setState(() => _searchQuery = val),
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Search products...',
                          hintStyle: TextStyle(
                            fontFamily: 'Inter',
                            fontSize: 13,
                            color: isDark ? AppTheme.mutedSlate : const Color(0xFF88A092),
                          ),
                          prefixIcon: Icon(
                            Icons.search_rounded,
                            size: 19,
                            color: isDark ? AppTheme.mutedSlate : const Color(0xFF88A092),
                          ),
                          suffixIcon: _searchQuery.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Icons.clear_rounded, size: 16),
                                  onPressed: () {
                                    _searchController.clear();
                                    setState(() => _searchQuery = '');
                                  },
                                )
                              : null,
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.symmetric(vertical: 10),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ListenableBuilder(
                    listenable: CloudSyncService(),
                    builder: (context, _) {
                      final isSyncing = CloudSyncService().state == CloudSyncState.syncing;
                      return IconButton(
                        tooltip: 'Sync Products Live',
                        icon: isSyncing
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.brightCyan),
                              )
                            : const Icon(Icons.sync_rounded, color: AppTheme.brightCyan, size: 22),
                        onPressed: () async {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('🔄 Syncing product catalogue live...'), duration: Duration(milliseconds: 900)),
                          );
                          final ok = await CloudSyncService().syncNow(widget.storage);
                          _load();
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(ok ? '✅ Product catalogue synchronized!' : '⚠️ Sync failed. Check network.'),
                                backgroundColor: ok ? AppTheme.brightGreen : AppTheme.brightRed,
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          }
                        },
                      );
                    },
                  ),
                  const SizedBox(width: 4),
                  // "Done" Electric Purple Button
                  InkWell(
                    onTap: _finishSelection,
                    borderRadius: BorderRadius.circular(20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 9),
                      decoration: BoxDecoration(
                        color: AppTheme.electricPurple,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: AppTheme.electricPurple.withOpacity(0.35),
                            blurRadius: 10,
                            offset: const Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Text(
                        _selectedItems.isEmpty ? 'Done' : 'Done (${_selectedItems.length})',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // Horizontal Category Selector Pills (Static Row inside SingleChildScrollView -> Zero Sliver slot/parent bugs)
            SizedBox(
              height: 40,
              child: AnimatedBuilder(
                animation: _tabController,
                builder: (context, _) {
                  final activeIndex = _tabController.index;
                  return SingleChildScrollView(
                    controller: _categoryScrollController,
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      children: List.generate(_categories.length, (index) {
                        final cat = _categories[index];
                        final isSelected = activeIndex == index;
                        final iconStr = _categoryIcons[cat] ?? '';

                        return Padding(
                          key: ValueKey<String>('pill_$cat'),
                          padding: EdgeInsets.only(right: index == _categories.length - 1 ? 0 : 8),
                          child: InkWell(
                            onTap: () => _onCategoryTapped(index),
                            borderRadius: BorderRadius.circular(20),
                            child: Container(
                              padding: EdgeInsets.symmetric(horizontal: isSelected ? 16 : 13, vertical: 8),
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? AppTheme.electricPurple
                                    : (isDark ? const Color(0xFF131218) : Colors.white),
                                borderRadius: BorderRadius.circular(20),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: AppTheme.electricPurple.withOpacity(0.38),
                                          blurRadius: 8,
                                          offset: const Offset(0, 2),
                                        ),
                                      ]
                                    : null,
                                border: Border.all(
                                  color: isSelected
                                      ? AppTheme.electricPurple
                                      : (isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
                                  width: isSelected ? 1.5 : 1,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (iconStr.isNotEmpty && cat != 'All') ...[
                                    Text(iconStr, style: const TextStyle(fontSize: 12)),
                                    const SizedBox(width: 6),
                                  ],
                                  Text(
                                    cat,
                                    style: TextStyle(
                                      fontFamily: 'Inter',
                                      fontSize: 12,
                                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                                      color: isSelected
                                          ? Colors.white
                                          : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      }),
                    ),
                  );
                },
              ),
            ),

            const SizedBox(height: 12),

            // Section Header: [|] [🍎 Fruits 51] + [Edit Order] + [+ Add Item]
            AnimatedBuilder(
              animation: _tabController,
              builder: (context, _) {
                final currentCat = _categories[_tabController.index];
                final currentCount = _getItemsForCategory(currentCat).length;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Container(
                        width: 3.5,
                        height: 16,
                        decoration: BoxDecoration(
                          color: AppTheme.electricPurple,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          '${_categoryIcons[currentCat] ?? "✨"} $currentCat',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Poppins',
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$currentCount',
                        style: const TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.mutedSlate,
                        ),
                      ),
                      const Spacer(),
                      if (_isAdmin) ...[
                        InkWell(
                          onTap: _openReorderModal,
                          borderRadius: BorderRadius.circular(10),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: AppTheme.electricPurple.withOpacity(0.12),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(color: AppTheme.electricPurple.withOpacity(0.35)),
                            ),
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.swap_vert_rounded, size: 15, color: AppTheme.electricPurple),
                                SizedBox(width: 3),
                                Text(
                                  'Edit Order',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.electricPurple,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      // Add New Product Action
                      InkWell(
                        onTap: () => _openAddOrEditItemModal(),
                        borderRadius: BorderRadius.circular(12),
                        child: const Padding(
                          padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                          child: Row(
                            children: [
                              Icon(Icons.add_circle_outline_rounded, size: 16, color: AppTheme.electricPurple),
                              SizedBox(width: 4),
                              Text(
                                'Add Item',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.electricPurple,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),

            const SizedBox(height: 8),

            // Swipeable Category TabBarView & Responsive Grid (3 Mobile, 5 Tablet, 6 Web)
            Expanded(
              child: TabBarView(
                controller: _tabController,
                physics: const BouncingScrollPhysics(),
                children: _categories
                    .map((cat) => _buildCategoryPage(cat, crossAxisCount, childRatio, isWide, isDark, cardVisualSize))
                    .toList(),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
