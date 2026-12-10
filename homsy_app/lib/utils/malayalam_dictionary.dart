// Malayalam Grocery Dictionary & Auto-Suggestion Engine
// Maps English grocery & supermarket product names to authentic Malayalam terms.

const Map<String, String> _malayalamGroceryMap = {
  // --- Vegetables (പച്ചക്കറികൾ) ---
  'tomato': 'തക്കാളി',
  'tomatoes': 'തക്കാളി',
  'potato': 'ഉരുളക്കിഴങ്ങ്',
  'potatoes': 'ഉരുളക്കിഴങ്ങ്',
  'onion': 'സവാള / ഉള്ളി',
  'onions': 'സവാള / ഉള്ളി',
  'small onion': 'ചെറിയ ഉള്ളി',
  'shallots': 'ചെറിയ ഉള്ളി',
  'garlic': 'വെളുത്തുള്ളി',
  'ginger': 'ഇഞ്ചി',
  'cucumber': 'വെള്ളരിക്ക',
  'carrot': 'കാരറ്റ്',
  'carrots': 'കാരറ്റ്',
  'eggplant': 'വഴുതനങ്ങ',
  'brinjal': 'വഴുതനങ്ങ',
  'aubergine': 'വഴുതനങ്ങ',
  'green chili': 'പച്ചമുളക്',
  'green chilies': 'പച്ചമുളക്',
  'chili': 'മുളക്',
  'chilli': 'മുളക്',
  'capsicum': 'കാപ്സിക്കം',
  'bell pepper': 'കാപ്സിക്കം',
  'bitter gourd': 'പാവയ്ക്ക',
  'elephant foot yam': 'ചേന',
  'yam': 'ചേന',
  'beetroot': 'ബീറ്റ്റൂട്ട്',
  'broccoli': 'ബ്രോക്കോളി',
  'spinach': 'ചീര',
  'cabbage': 'കാബേജ്',
  'cauliflower': 'കോളിഫ്ലവർ',
  'mushroom': 'കൂൺ',
  'mushrooms': 'കൂൺ',
  'sweet corn': 'ചോളം',
  'corn': 'ചോളം',
  'ladies finger': 'വെണ്ടയ്ക്ക',
  'okra': 'വെണ്ടയ്ക്ക',
  'pumpkin': 'മത്തങ്ങ',
  'ash gourd': 'കുമ്പളങ്ങ',
  'snake gourd': 'പടവലങ്ങ',
  'bottle gourd': 'ചുരയ്ക്ക',
  'drumstick': 'മുരിങ്ങക്കായ',
  'raw banana': 'നേന്ത്രക്കായ / പച്ചക്കായ',
  'green banana': 'പച്ചക്കായ',
  'coriander': 'മല്ലിയില',
  'coriander leaves': 'മല്ലിയില',
  'mint': 'പുതിനയില',
  'mint leaves': 'പുതിനയില',
  'curry leaves': 'കറിവേപ്പില',
  'lettuce': 'ലെറ്റൂസ്',

  // --- Fruits (പഴങ്ങൾ) ---
  'apple': 'ആപ്പിൾ',
  'gala apple': 'ഗാല ആപ്പിൾ',
  'granny smith': 'ഗ്രാനി സ്മിത്ത് ആപ്പിൾ',
  'banana': 'പഴം',
  'orange': 'ഓറഞ്ച്',
  'blood orange': 'ബ്ലഡ് ഓറഞ്ച്',
  'clementine': 'ഓറഞ്ച്',
  'grapefruit': 'മുസംബി / ഗ്രേപ്ഫ്രൂട്ട്',
  'lemon': 'ചെറുനാരങ്ങ',
  'lime': 'നാരങ്ങ',
  'mango': 'മാമ്പഴം',
  'watermelon': 'തണ്ണിമത്തൻ',
  'cantaloupe': 'തണ്ണിമത്തൻ / ഷമാം',
  'melon': 'തണ്ണിമത്തൻ / ഷമാം',
  'grape': 'മുന്തിരി',
  'grapes': 'മുന്തിരി',
  'black grape': 'കറുത്ത മുന്തിരി',
  'red grapes': 'ചുവന്ന മുന്തിരി',
  'strawberry': 'സ്ട്രോബെറി',
  'blueberry': 'ബ്ലൂബെറി',
  'blackberry': 'ബ്ലാക്ക്‌ബെറി',
  'cranberry': 'ക്രാൻബെറി',
  'cherry': 'ചെറി',
  'pineapple': 'കൈതച്ചക്ക',
  'papaya': 'പപ്പായ',
  'guava': 'പേരയ്ക്ക',
  'pomegranate': 'മാതളനാരങ്ങ',
  'coconut': 'തേങ്ങ',
  'avocado': 'ആവക്കാഡോ',
  'kiwi': 'കിവി',
  'date': 'ഈന്തപ്പഴം',
  'dates': 'ഈന്തപ്പഴം',
  'fig': 'അത്തിപ്പഴം',
  'dragon fruit': 'ഡ്രാഗൺ ഫ്രൂട്ട്',
  'apricot': 'ആപ്രിക്കോട്ട്',
  'asian pear': 'പിയർ പഴം',
  'gooseberry': 'നെല്ലിക്ക',

  // --- Dairy & Eggs (പാൽ & മുട്ട) ---
  'eggs': 'മുട്ട',
  'egg': 'മുട്ട',
  'fresh milk': 'പാൽ',
  'milk': 'പാൽ',
  'butter': 'വെണ്ണ',
  'cheese': 'ചീസ്',
  'cheese slices': 'ചീസ് സ്ലൈസ്',
  'paneer': 'പനീർ',
  'yoghurt': 'തൈര്',
  'yogurt': 'തൈര്',
  'curd': 'തൈര്',
  'laban': 'മോര്',
  'evaporated milk': 'പാൽ (റെയിൻബോ ടിൻ)',
  'cream': 'ക്രീം',
  'ghee': 'നെയ്യ്',

  // --- Meat & Fish (മാംസം & മത്സ്യം) ---
  'fresh chicken': 'കോഴിയിറച്ചി / ചിക്കൻ',
  'chicken': 'ചിക്കൻ',
  'chicken breast': 'ചിക്കൻ ബ്രെസ്റ്റ്',
  'chicken sausages': 'ചിക്കൻ സോസേജ്',
  'sausage': 'സോസേജ്',
  'mutton': 'മട്ടൺ / ആട്ടിറച്ചി',
  'lamb': 'മട്ടൺ / ആട്ടിറച്ചി',
  'beef': 'ബീഫ്',
  'beef cubes': 'ബീഫ് കഷ്ണങ്ങൾ',
  'fish': 'മീൻ',
  'salmon': 'സാൽമൺ മീൻ',
  'tuna': 'ട്യൂണ മീൻ',
  'tuna flakes': 'ട്യൂണ ടിൻ',
  'prawns': 'ചെമ്മീൻ',
  'shrimp': 'ചെമ്മീൻ',

  // --- Bakery & Pastry (ബേക്കറി) ---
  'arabic khubz': 'കുബ്ബൂസ്',
  'khubz': 'കുബ്ബൂസ്',
  'bread': 'ബ്രെഡ്',
  'sliced toast bread': 'ടോസ്റ്റ് ബ്രെഡ്',
  'brown bread': 'ബ്രൗൺ ബ്രെഡ്',
  'croissant': 'ക്രൊസന്റ്',
  'burger buns': 'ബർഗർ ബൺ',
  'buns': 'ബൺ',
  'tortilla wraps': 'ടോർട്ടില റാപ്സ്',
  'tortilla': 'ടോർട്ടില',
  'tea biscuits': 'ബിസ്ക്കറ്റ്',
  'biscuits': 'ബിസ്ക്കറ്റ്',
  'cake': 'കേക്ക്',
  'roti': 'റൊട്ടി / ചപ്പാത്തി',
  'chapati': 'ചപ്പാത്തി',

  // --- Pantry & Spices (പലവ്യഞ്ജനങ്ങൾ & മസാലകൾ) ---
  'basmati rice': 'ബസ്മതി അരി',
  'rice': 'അരി',
  'white sugar': 'പഞ്ചസാര',
  'sugar': 'പഞ്ചസാര',
  'table salt': 'ഉപ്പ്',
  'salt': 'ഉപ്പ്',
  'turmeric': 'മഞ്ഞൾപ്പൊടി',
  'turmeric powder': 'മഞ്ഞൾപ്പൊടി',
  'red chili powder': 'മുളകുപൊടി',
  'chili powder': 'മുളകുപൊടി',
  'coriander powder': 'മല്ലിപ്പൊടി',
  'garam masala': 'ഗരം മസാല',
  'cooking oil': 'പാചക എണ്ണ / വെളിച്ചെണ്ണ',
  'oil': 'എണ്ണ',
  'coconut oil': 'വെളിച്ചെണ്ണ',
  'sunflower oil': 'സൺഫ്ലവർ ഓയിൽ',
  'atta': 'ആട്ടപ്പൊടി',
  'chakki fresh atta': 'ഗോതമ്പ് ആട്ടപ്പൊടി',
  'wheat flour': 'ഗോതമ്പ് പൊടി',
  'maida': 'മൈദ',
  'lentils': 'പരിപ്പ്',
  'masoor daal': 'മസൂർ പരിപ്പ്',
  'toor daal': 'തുവരപ്പരിപ്പ്',
  'chana daal': 'കടലപ്പരിപ്പ്',
  'green gram': 'ചെറുപയർ',
  'tea': 'ചായപ്പൊടി',
  'tea dust': 'ചായപ്പൊടി',
  'instant coffee': 'കാപ്പിപ്പൊടി',
  'coffee': 'കാപ്പിപ്പൊടി',
  'black pepper': 'കുരുമുളക്',
  'pepper': 'കുരുമുളക്',
  'cardamom': 'ഏലക്ക',
  'cloves': 'ഗ്രാമ്പൂ',
  'cinnamon': 'കറുവപ്പട്ട',
  'mustard': 'കടുക്',
  'cumin': 'ജീരകം',
  'fennel': 'പെരുംജീരകം',
  'fenugreek': 'ഉലുവ',

  // --- Nuts & Snacks (അണ്ടിപ്പരിപ്പുകൾ & സ്നാക്സ്) ---
  'almonds': 'ബദാം',
  'almond': 'ബദാം',
  'cashews': 'കശുവണ്ടി',
  'cashew': 'കശുവണ്ടി',
  'peanuts': 'നിലക്കടല',
  'roasted peanuts': 'വറുത്ത നിലക്കടല',
  'pistachios': 'പിസ്ത',
  'potato chips': 'പൊട്ടറ്റോ ചിപ്സ്',
  'chips': 'ചിപ്സ്',
  'chocolate': 'ചോക്ലേറ്റ്',
  'chocolate bar': 'ചോക്ലേറ്റ്',

  // --- Drinks & Water (പാനീയങ്ങൾ & കുടിവെള്ളം) ---
  '5-gallon drinking water can': 'കുടിവെള്ളം (5 ഗാലൺ കാൻ)',
  'water can': 'കുടിവെള്ള കാൻ',
  'bottled water pack': 'കുപ്പിവെള്ളം പാക്ക്',
  'water bottle': 'കുപ്പിവെള്ളം',
  'water': 'വെള്ളം',
  'orange juice': 'ഓറഞ്ച് ജ്യൂസ്',
  'juice': 'ജ്യൂസ്',
  'soft drinks can': 'കൂൾ ഡ്രിങ്ക്സ് / സോഡ',
  'soft drink': 'കൂൾ ഡ്രിങ്ക്സ്',

  // --- Cleaning & Household (വൃത്തിയാക്കൽ & വീട്ടുസാധനങ്ങൾ) ---
  'dishwashing liquid': 'ഡിഷ് വാഷ് ലിക്വിഡ്',
  'fairy dishwashing liquid': 'ഫെയറി ഡിഷ് വാഷ്',
  'floor disinfectant': 'ഫ്ലോർ ക്ലീനർ',
  'dettol floor disinfectant': 'ഡെറ്റോൾ ഫ്ലോർ ക്ലീനർ',
  'toilet cleaner': 'ടോയ്‌ലറ്റ് ക്ലീനർ',
  'harpic': 'ഹാർപിക് ടോയ്‌ലറ്റ് ക്ലീനർ',
  'bleach': 'ബ്ലീച്ച് / ക്ലോറോക്സ്',
  'garbage bags': 'വേസ്റ്റ് ബാഗ്',
  'heavy duty garbage bags': 'വേസ്റ്റ് ബാഗ് റോൾ',
  'sponges': 'സ്പോഞ്ച് സ്ക്രബർ',
  'scrub sponges': 'സ്പോഞ്ച് സ്ക്രബർ',
  'toilet paper': 'ടോയ്‌ലറ്റ് പേപ്പർ റോൾ',
  'toilet roll': 'ടോയ്‌ലറ്റ് പേപ്പർ റോൾ',
  'washing powder': 'വാഷിംഗ് പൗഡർ',
  'detergent': 'ഡിറ്റർജന്റ് പൗഡർ',
  'air freshener': 'എയർ ഫ്രഷ്നർ സ്പ്രേ',
  'air freshener spray': 'എയർ ഫ്രഷ്നർ സ്പ്രേ',
  'soap': 'സോപ്പ്',
  'toothpaste': 'ടൂത്ത് പേസ്റ്റ്',
  'shampoo': 'ഷാംപൂ',
};

/// Auto-suggests a Malayalam name for any given English grocery name.
/// Matches exact phrases, multi-word stems, or individual keywords.
/// Returns empty string if no match is found so user can freely input.
String suggestMalayalamName(String englishName) {
  final clean = englishName.trim().toLowerCase();
  if (clean.isEmpty) return '';

  // 1. Exact match
  if (_malayalamGroceryMap.containsKey(clean)) {
    return _malayalamGroceryMap[clean]!;
  }

  // 2. Substring or multi-word match (longest match first)
  final sortedKeys = _malayalamGroceryMap.keys.toList()
    ..sort((a, b) => b.length.compareTo(a.length));

  for (final key in sortedKeys) {
    if (clean.contains(key)) {
      return _malayalamGroceryMap[key]!;
    }
  }

  // 3. Word-by-word token match
  final words = clean.split(RegExp(r'[\s,/()\-]+')).where((w) => w.length > 2);
  for (final word in words) {
    if (_malayalamGroceryMap.containsKey(word)) {
      return _malayalamGroceryMap[word]!;
    }
  }

  return '';
}

/// Splits or resolves an item's display name into English and Malayalam parts.
/// If an explicit [explicitMalayalam] is given, it is used.
/// If the raw [rawName] contains bracketed Malayalam (e.g. "Beetroot (ബീറ്റ്റൂട്ട്)"),
/// it cleanly splits them.
/// Otherwise, it auto-suggests Malayalam from the English name.
(String english, String malayalam) splitItemNameAndMalayalam(String rawName, [String? explicitMalayalam]) {
  if (explicitMalayalam != null && explicitMalayalam.trim().isNotEmpty) {
    final cleanEng = rawName.replaceAll(RegExp(r'\s*\([^\)]*[\u0D00-\u0D7F]+[^\)]*\)'), '').trim();
    return (cleanEng.isEmpty ? rawName.trim() : cleanEng, explicitMalayalam.trim());
  }

  // Check if rawName contains Malayalam in parentheses: e.g. "Beetroot (ബീറ്റ്റൂട്ട്)" or "Onion (ഉള്ളി)"
  final parenMatch = RegExp(r'^(.*?)\s*\(([\u0D00-\u0D7F\s/]+)\)\s*$').firstMatch(rawName.trim());
  if (parenMatch != null) {
    final eng = parenMatch.group(1)?.trim() ?? rawName.trim();
    final mal = parenMatch.group(2)?.trim() ?? '';
    return (eng, mal);
  }

  // Auto-suggest from dictionary
  final suggested = suggestMalayalamName(rawName);
  return (rawName.trim(), suggested);
}
