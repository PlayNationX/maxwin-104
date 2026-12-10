import 'package:flutter/material.dart';
import '../theme/app_theme.dart';

class QuickAddCatalogSheet extends StatefulWidget {
  final Function(String itemName) onItemTap;
  final Set<String> currentItemNames;

  const QuickAddCatalogSheet({
    super.key,
    required this.onItemTap,
    required this.currentItemNames,
  });

  @override
  State<QuickAddCatalogSheet> createState() => _QuickAddCatalogSheetState();
}

class _QuickAddCatalogSheetState extends State<QuickAddCatalogSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _filter = '';
  final Set<String> _justAdded = {};

  static const List<String> catalogItems = [
    'Eggs', 'Yoghurt', 'Coffee',
    'Tomatoes', 'Vegetables', 'Bread',
    'Avocado', 'Oat Milk', 'Chicken Breast',
    'Cheese', 'Mushrooms', 'Beef',
    'Parmigiano', 'Oranges & Bananas', 'Flour',
    'Butter', 'Rice', 'Minced Meat',
    'Ice Cream', 'Tomato Paste', 'Dragonfruit',
    'Detergent', 'Salt', 'Lemons',
    'Ground Coriander', 'Fish', 'Onion Powder',
    'Sugar', 'Baking Paper', 'Raspberries',
    'Tea', 'Broccoli', 'Soya Milk',
    'Sour Cream', 'Laminaria', 'Wild Mushrooms',
    'Watermelon', 'Gelatine', 'Spinach',
    'Lentils', 'Grapes', 'Walnuts',
    'Pasta', 'Chocolate bar', 'Crisps',
    'Yeast', 'Oil', 'Spaghetti',
    'Ginger', 'Sweetcorn', 'Salmon Fillets',
    'Olives', 'Bacon', 'Chickpeas',
    'Pizza', 'Orange juice', 'Tofu',
    'Lasagna', 'Mayonnaise', 'Strawberries',
    'Toast', 'Black Pepper', 'Corn chips',
    'Sunflower Oil', 'Cocoa butter', 'Eggplant',
    'Oranges', 'Margarine', 'Chicken',
    'Pear', 'Berries', 'Buns',
    'Condensed Milk', 'Garlic Cloves', 'Melon',
    'Balsamic Vinegar', 'Pine Nuts', 'Honey',
    'Provolone', 'Rosemary', 'Water',
    'Cornstarch', 'Sausages', 'Sachet Garbage Bags',
    'Wine', 'Snack', 'Whipped Cream',
    'Cat food', 'Jam', 'Potato Gnocchi',
    'Plum Tomatoes', 'Bordeaux Red', 'Port Salut',
    'Halloumi Cheese', 'Nuts', 'Tortilla',
    'Ricotta Cheese', 'Lime', 'Dates',
    'Hummus', 'Sparkling water', 'Vinegar',
    'Kidney Beans', 'Oregano', 'Tomato',
    'Ham', 'Milk Choc', 'Pesto Rosso',
    'Apple Juice', 'Sweet Greens', 'Cinnamon',
    'Vanilla Yoghurt', 'Greek Tomatoes', 'Mango',
    'Cauliflower', 'Lemon Juice', 'Corn Flakes',
    'Blueberries', 'Falafel', 'Feta Cheese',
    'Pistachio', 'Multivitamin', 'Salted Butter',
    'Seeds', 'Radishes', 'Cucumber',
    'Dumplings', 'Trout', 'Sesame',
    'Paprika', 'Burger', 'Tarragon',
    'Cabbage', 'Soy Sauce', 'Duck meat',
    'Waffles', 'Mineral water', 'Fair Honey',
    'Sparkling Wine', 'Wet Wipes', 'Almond Milk',
    'Tomato Sauce', 'Camembert', 'Pork Chops',
    'Calzone', 'Gin', 'Plantain',
    'Mustard Pot', 'Mandarins', 'Washed Rice',
    'Yellow Apple', 'Liver Sausage', 'Artichoke',
    'Pizza Dough', 'Couscous', 'Crabmeat',
    'Vanilla essence', 'Tahini paste', 'Chopped Tomatoes',
    'Cheddar', 'Baking Powder', 'Spring Onion',
    'Garlic Butter', 'Coffee Filter', 'Thyme',
    'Onion Flakes', 'Salsa', 'Peaches',
    'Onion', 'Baby food', 'Brie',
    'Garlic Powder', 'Halva', 'Chicken Breasts',
    'Pork Sausage', 'Raisins', 'Prawns',
    'Ramen Noodles', 'Avocado toast', 'Pecan Nuts',
  ];

  @override
  Widget build(BuildContext context) {
    final filtered = catalogItems.where((item) {
      if (_filter.isEmpty) return true;
      return item.toLowerCase().contains(_filter.toLowerCase());
    }).toList();

    return Container(
      height: MediaQuery.of(context).size.height * 0.88,
      decoration: const BoxDecoration(
        color: Color(0xFFF3F6F4),
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        children: [
          const SizedBox(height: 10),
          // Drag handle
          Center(
            child: Container(
              width: 44,
              height: 5,
              decoration: BoxDecoration(
                color: const Color(0xFFBDC7C1),
                borderRadius: BorderRadius.circular(10),
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Search bar + Done button (as in screenshot)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    decoration: BoxDecoration(
                      color: const Color(0xFFE4F2EB), // Light mint green from screenshot
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => setState(() => _filter = val),
                      style: const TextStyle(fontFamily: 'Inter', fontSize: 14),
                      decoration: InputDecoration(
                        hintText: 'What do you have to buy?',
                        hintStyle: TextStyle(
                          color: const Color(0xFF2C3E50).withOpacity(0.45),
                          fontFamily: 'Inter',
                          fontSize: 14,
                        ),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'Done',
                    style: TextStyle(
                      fontFamily: 'Poppins',
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: Color(0xFF2C3E50),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 3-column Grid of 1-Click quick add items
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 2.3,
              ),
              itemCount: filtered.length,
              itemBuilder: (context, index) {
                final item = filtered[index];
                final isAlreadyInList = widget.currentItemNames.contains(item.toLowerCase());
                final isRecentlyAdded = _justAdded.contains(item);

                return Material(
                  color: isRecentlyAdded
                      ? const Color(0xFFE8F5E9)
                      : isAlreadyInList
                          ? const Color(0xFFF1F5F2)
                          : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  elevation: 0,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      widget.onItemTap(item);
                      setState(() {
                        _justAdded.add(item);
                      });
                      ScaffoldMessenger.of(context).clearSnackBars();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text('Added $item to shopping list'),
                          duration: const Duration(milliseconds: 700),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 4),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isRecentlyAdded
                              ? AppTheme.primary
                              : const Color(0xFFE2EBE5),
                          width: isRecentlyAdded ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          if (isRecentlyAdded || isAlreadyInList) ...[
                            Icon(
                              Icons.check_rounded,
                              size: 14,
                              color: isRecentlyAdded
                                  ? AppTheme.primary
                                  : const Color(0xFF88A092),
                            ),
                            const SizedBox(width: 3),
                          ],
                          Flexible(
                            child: Text(
                              item,
                              textAlign: TextAlign.center,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontFamily: 'Inter',
                                fontSize: 11.5,
                                fontWeight: FontWeight.w500,
                                color: isRecentlyAdded
                                    ? AppTheme.primary
                                    : const Color(0xFF2C3E50),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
