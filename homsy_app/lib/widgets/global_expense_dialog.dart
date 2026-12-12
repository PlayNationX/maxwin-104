import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:uuid/uuid.dart';
import '../constants/expense_categories.dart';
import '../models/catalogue_item.dart';
import '../models/expense_item.dart';
import '../services/audio_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/receipt_scanner_service.dart';
import '../services/storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/image_optimizer.dart';
import '../utils/malayalam_dictionary.dart';
import 'universal_image.dart';

Future<void> showGlobalExpenseDialog({
  required BuildContext context,
  required StorageService storage,
  ExpenseItem? existingExpense,
  String? defaultMonthKey,
  String? initialTitle,
  double? initialAmount,
  String? initialCategory,
  List<String>? initialProducts,
  ReceiptScanResult? preScannedResult,
  String? preScannedImagePath,
  bool markCartItemsBought = false,
  VoidCallback? onSaved,
}) async {
  final settings = storage.getSettings();
  final members = storage.getMembers();
  final loggedInMember = storage.getLoggedInMember();
  final catalogue = storage.getCatalogue();
  final isEditing = existingExpense != null;

  // Parse existing products if notes start with "Products: "
  List<String> startingProducts = [];
  String startingNotes = '';
  if (existingExpense != null && existingExpense.notes != null && existingExpense.notes!.isNotEmpty) {
    final n = existingExpense.notes!;
    if (n.startsWith('Products: ')) {
      final afterPrefix = n.substring('Products: '.length);
      final dotIdx = afterPrefix.indexOf(' • ');
      final prodPart = dotIdx != -1 ? afterPrefix.substring(0, dotIdx) : afterPrefix;
      startingProducts = prodPart
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
      if (dotIdx != -1) {
        startingNotes = afterPrefix.substring(dotIdx + 3).trim();
      }
    } else {
      startingNotes = n;
    }
  } else if (initialProducts != null && initialProducts.isNotEmpty) {
    startingProducts = List<String>.from(initialProducts);
  } else if (preScannedResult != null && preScannedResult.detectedItems.isNotEmpty) {
    startingProducts = List<String>.from(preScannedResult.detectedItems);
  }

  final amountCtrl = TextEditingController(
    text: existingExpense != null
        ? existingExpense.amount.toStringAsFixed(2)
        : (initialAmount != null && initialAmount > 0
            ? initialAmount.toStringAsFixed(2)
            : (preScannedResult?.amount != null ? preScannedResult!.amount!.toStringAsFixed(2) : '')),
  );

  final titleCtrl = TextEditingController(
    text: existingExpense?.title ??
        initialTitle ??
        (preScannedResult?.storeName != null && preScannedResult!.storeName!.isNotEmpty
            ? preScannedResult.storeName!
            : ''),
  );

  final notesCtrl = TextEditingController(text: startingNotes);
  final productInputCtrl = TextEditingController();

  String selectedCategory = existingExpense != null
      ? ExpenseCategories.normalize(existingExpense.category)
      : (initialCategory != null
          ? ExpenseCategories.normalize(initialCategory)
          : ExpenseCategories.inferFromText(
              '${titleCtrl.text} ${preScannedResult?.rawText ?? ""}',
              fallback: 'Grocery',
            ));

  final payerCandidates = members.where((m) => !m.isViewer).toList();
  final effectivePayers = payerCandidates.isNotEmpty ? payerCandidates : members;
  String paymentMethod = existingExpense?.paymentMethod ?? 'Company Credit Card';
  String paidByMemberId = (existingExpense != null && !existingExpense.isCompanyCard)
      ? existingExpense.paidByMemberId
      : (loggedInMember != null && !loggedInMember.isViewer
          ? loggedInMember.id
          : (effectivePayers.isNotEmpty ? effectivePayers.first.id : 'm1'));

  DateTime expenseDate = existingExpense?.date ?? preScannedResult?.date ?? DateTime.now();
  String? receiptPath = existingExpense?.receiptPath ?? preScannedImagePath;
  String? ocrText = existingExpense?.ocrText ?? preScannedResult?.rawText;
  bool isOcrScanning = false;

  String? ocrBanner = preScannedResult != null
      ? (preScannedResult.amount != null
          ? '✨ OCR Auto-Filled: ${settings.currency} ${preScannedResult.amount!.toStringAsFixed(2)} from ${preScannedResult.storeName ?? "Receipt"}!'
          : 'Receipt photo attached. Verify total amount.')
      : null;

  final isDark = AppTheme.isDark(context);

  await showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTheme.surfaceColor(context),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (ctx) {
      return StatefulBuilder(
        builder: (modalContext, setModalState) {
          Future<void> runReceiptOcr(ImageSource source) async {
            final picker = ImagePicker();
            final picked = await picker.pickImage(source: source, maxWidth: 1024, maxHeight: 1024, imageQuality: 82);
            if (picked == null) return;

            String encodedReceipt = picked.path;
            try {
              final bytes = await picked.readAsBytes();
              encodedReceipt = await ImageOptimizer.compressBytesToDataUri(bytes, maxDim: 480);
            } catch (_) {}

            setModalState(() {
              isOcrScanning = true;
              receiptPath = encodedReceipt;
              ocrBanner = 'Scanning receipt with OCR...';
            });

            try {
              final result = await ReceiptScannerService.scanReceipt(picked.path);
              setModalState(() {
                isOcrScanning = false;
                if (result.rawText.isNotEmpty) ocrText = result.rawText;
                if (result.amount != null) {
                  amountCtrl.text = result.amount!.toStringAsFixed(2);
                }
                if (result.storeName != null && result.storeName!.isNotEmpty && titleCtrl.text.trim().isEmpty) {
                  titleCtrl.text = result.storeName!;
                }
                if (result.date != null) {
                  expenseDate = result.date!;
                }
                if (result.detectedItems.isNotEmpty) {
                  for (final itm in result.detectedItems) {
                    if (!startingProducts.any((p) => p.toLowerCase() == itm.toLowerCase())) {
                      startingProducts.add(itm);
                    }
                  }
                }
                selectedCategory = ExpenseCategories.inferFromText(
                  '${titleCtrl.text} ${result.rawText}',
                  fallback: selectedCategory,
                );
                if (result.amount != null) {
                  final countTxt = result.detectedItems.isNotEmpty ? ' • ${result.detectedItems.length} items found' : '';
                  ocrBanner = '✨ OCR Auto-Filled: ${settings.currency} ${result.amount!.toStringAsFixed(2)}$countTxt';
                } else {
                  ocrBanner = 'Receipt photo attached. Please verify amount.';
                }
              });
            } catch (_) {
              setModalState(() {
                isOcrScanning = false;
                ocrBanner = 'Receipt attached. Please enter total manually.';
              });
            }
          }

          Future<void> showOcrPicker() async {
            await showModalBottomSheet(
              context: modalContext,
              useSafeArea: true,
              backgroundColor: AppTheme.surfaceColor(modalContext),
              shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
              builder: (oCtx) => SafeArea(
                top: false,
                bottom: true,
                minimum: const EdgeInsets.only(bottom: 16),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Scan Receipt (OCR Auto-Fill)',
                        style: TextStyle(
                          fontFamily: 'Poppins',
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                        ),
                      ),
                      const SizedBox(height: 12),
                      ListTile(
                        leading: const Icon(Icons.camera_alt_rounded, color: AppTheme.brightGreen),
                        title: const Text('Scan with Camera'),
                        onTap: () {
                          Navigator.pop(oCtx);
                          runReceiptOcr(ImageSource.camera);
                        },
                      ),
                      ListTile(
                        leading: const Icon(Icons.photo_library_rounded, color: AppTheme.brightBlue),
                        title: const Text('Choose from Gallery / Files'),
                        onTap: () {
                          Navigator.pop(oCtx);
                          runReceiptOcr(ImageSource.gallery);
                        },
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          // Compute live catalogue product suggestions as user types
          final query = productInputCtrl.text.trim().toLowerCase();
          final List<CatalogueItem> matchedSuggestions = query.isEmpty
              ? <CatalogueItem>[]
              : catalogue.where((c) {
                  final (eng, mal) = splitItemNameAndMalayalam(c.name, c.malayalamName);
                  return eng.toLowerCase().contains(query) ||
                      c.name.toLowerCase().contains(query) ||
                      mal.contains(query) ||
                      c.category.toLowerCase().contains(query);
                }).take(6).toList();

          final safeBottom = MediaQuery.viewPaddingOf(modalContext).bottom;
          final keyboardBottom = MediaQuery.viewInsetsOf(modalContext).bottom;

          return SafeArea(
            top: false,
            bottom: true,
            child: Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 18,
                bottom: keyboardBottom + safeBottom + 24,
              ),
              child: SingleChildScrollView(
                physics: const ClampingScrollPhysics(),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Header
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            AppTheme.neonBadge(
                              icon: isEditing ? Icons.edit_note_rounded : Icons.add_card_rounded,
                              color: isEditing ? AppTheme.brightOrange : AppTheme.brightGreen,
                              size: 38,
                              iconSize: 20,
                            ),
                            const SizedBox(width: 10),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  isEditing ? 'Edit Expense Record' : 'Add Expense',
                                  style: TextStyle(
                                    fontFamily: 'Poppins',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 17,
                                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                  ),
                                ),
                                Text(
                                  isEditing
                                      ? 'Admin update • syncs to all devices'
                                      : 'Unified bill entry, OCR scan & cart sync',
                                  style: const TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                                ),
                              ],
                            ),
                          ],
                        ),
                        IconButton(
                          icon: const Icon(Icons.close_rounded),
                          onPressed: () => Navigator.pop(ctx),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Receipt OCR Banner + Button
                    if (ocrBanner != null) ...[
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        margin: const EdgeInsets.only(bottom: 10),
                        decoration: BoxDecoration(
                          color: AppTheme.brightGreen.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.brightGreen.withOpacity(0.4)),
                        ),
                        child: Row(
                          children: [
                            if (isOcrScanning)
                              const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: AppTheme.brightGreen),
                              )
                            else
                              const Icon(Icons.auto_awesome_rounded, size: 16, color: AppTheme.brightGreen),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                ocrBanner!,
                                style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600, color: AppTheme.brightGreen),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],

                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(double.infinity, 44),
                        foregroundColor: AppTheme.emeraldGreen,
                        side: BorderSide(color: AppTheme.emeraldGreen.withOpacity(0.6)),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                      icon: const Icon(Icons.document_scanner_rounded, size: 18),
                      label: Text(
                        receiptPath != null ? '📷 Re-Scan Receipt Photo (OCR Auto-Fill)' : '📷 Scan Receipt Photo (OCR Auto-Fill)',
                        style: const TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w700, fontSize: 12.5),
                      ),
                      onPressed: showOcrPicker,
                    ),
                    const SizedBox(height: 14),

                    // Total Amount
                    const Text('Total Bill Amount', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: amountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: TextStyle(
                        fontFamily: 'Poppins',
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                      ),
                      decoration: InputDecoration(
                        prefixText: '${settings.currency} ',
                        hintText: '0.00',
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Store / Expense Title + Date Row
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Store / Expense Title', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 13)),
                              const SizedBox(height: 6),
                              TextField(
                                controller: titleCtrl,
                                onChanged: (val) {
                                  if (!isEditing && val.trim().length > 2) {
                                    final inferred = ExpenseCategories.inferFromText(val, fallback: selectedCategory);
                                    if (inferred != selectedCategory) {
                                      setModalState(() => selectedCategory = inferred);
                                    }
                                  }
                                },
                                style: TextStyle(fontFamily: 'Inter', color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.storefront_rounded, size: 18),
                                  hintText: 'e.g. Nesto, Gas Refill, WiFi',
                                  filled: true,
                                  fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Date', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 13)),
                              const SizedBox(height: 6),
                              InkWell(
                                onTap: () async {
                                  final picked = await showDatePicker(
                                    context: modalContext,
                                    initialDate: expenseDate,
                                    firstDate: DateTime(2024),
                                    lastDate: DateTime(2032),
                                  );
                                  if (picked != null) {
                                    setModalState(() => expenseDate = picked);
                                  }
                                },
                                borderRadius: BorderRadius.circular(14),
                                child: Container(
                                  height: 52,
                                  padding: const EdgeInsets.symmetric(horizontal: 10),
                                  decoration: BoxDecoration(
                                    color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                    borderRadius: BorderRadius.circular(14),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(Icons.calendar_today_rounded, size: 15, color: AppTheme.brightCyan),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          DateFormat('dd MMM yy').format(expenseDate),
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),

                    // Products in Purchase + Live Catalogue Suggestions with Thumbnails
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '🛒 Products in Purchase (${startingProducts.length})',
                          style: const TextStyle(fontFamily: 'Inter', fontSize: 13, fontWeight: FontWeight.w700),
                        ),
                        InkWell(
                          onTap: () {
                            final cartItems = storage.getShopping().where((s) => s.isInCart && !s.isBought).toList();
                            if (cartItems.isEmpty) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(content: Text('Shopping cart is empty right now.')),
                              );
                              return;
                            }
                            setModalState(() {
                              for (final ci in cartItems) {
                                if (!startingProducts.any((p) => p.toLowerCase() == ci.name.toLowerCase())) {
                                  startingProducts.add(ci.name);
                                }
                              }
                            });
                          },
                          borderRadius: BorderRadius.circular(8),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: AppTheme.brightCyan.withOpacity(0.14),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'Sync from Cart',
                              style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppTheme.brightCyan),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: productInputCtrl,
                            onChanged: (_) => setModalState(() {}),
                            onSubmitted: (val) {
                              final t = val.trim();
                              if (t.isNotEmpty) {
                                setModalState(() {
                                  if (!startingProducts.any((p) => p.toLowerCase() == t.toLowerCase())) {
                                    startingProducts.add(t);
                                  }
                                  productInputCtrl.clear();
                                });
                              }
                            },
                            style: TextStyle(fontSize: 13, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                            decoration: InputDecoration(
                              hintText: 'Type product name (e.g. Milk, Onion, Rice)...',
                              hintStyle: const TextStyle(fontSize: 12),
                              prefixIcon: const Icon(Icons.add_shopping_cart_rounded, size: 18, color: AppTheme.brightGreen),
                              filled: true,
                              fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.brightGreen,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            final t = productInputCtrl.text.trim();
                            if (t.isNotEmpty) {
                              setModalState(() {
                                if (!startingProducts.any((p) => p.toLowerCase() == t.toLowerCase())) {
                                  startingProducts.add(t);
                                }
                                productInputCtrl.clear();
                              });
                            }
                          },
                          child: const Text('+ Add', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5)),
                        ),
                      ],
                    ),

                    // Live Catalogue Suggestions List with Small Product Image
                    if (matchedSuggestions.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Container(
                        constraints: const BoxConstraints(maxHeight: 165),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF16151E) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.brightCyan.withOpacity(0.35)),
                        ),
                        child: ListView.separated(
                          shrinkWrap: true,
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          itemCount: matchedSuggestions.length,
                          separatorBuilder: (_, __) => Divider(
                            height: 1,
                            color: isDark ? Colors.white10 : Colors.black12,
                          ),
                          itemBuilder: (_, idx) {
                            final catItem = matchedSuggestions[idx];
                            final (eng, mal) = splitItemNameAndMalayalam(catItem.name, catItem.malayalamName);
                            final imgPath = catItem.customImagePath ?? catItem.assetPath;
                            return InkWell(
                              onTap: () {
                                setModalState(() {
                                  if (!startingProducts.any((p) => p.toLowerCase() == eng.toLowerCase())) {
                                    startingProducts.add(eng);
                                  }
                                  productInputCtrl.clear();
                                });
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 30,
                                      height: 30,
                                      decoration: BoxDecoration(
                                        color: isDark ? const Color(0xFF22212E) : Colors.white,
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child: (imgPath != null && imgPath.isNotEmpty)
                                            ? UniversalImage(
                                                imagePath: imgPath,
                                                width: 30,
                                                height: 30,
                                                fit: BoxFit.contain,
                                                placeholder: Center(child: Text(catItem.emoji ?? '🛒', style: const TextStyle(fontSize: 16))),
                                                errorWidget: Center(child: Text(catItem.emoji ?? '🛒', style: const TextStyle(fontSize: 16))),
                                              )
                                            : Center(child: Text(catItem.emoji ?? '🛒', style: const TextStyle(fontSize: 16))),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            eng,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                                            ),
                                          ),
                                          if (mal.isNotEmpty)
                                            Text(
                                              mal,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(fontSize: 10.5, color: Color(0xFFC4B5FD)),
                                            ),
                                        ],
                                      ),
                                    ),
                                    Text(
                                      catItem.category,
                                      style: const TextStyle(fontSize: 10, color: AppTheme.mutedSlate),
                                    ),
                                    const SizedBox(width: 6),
                                    const Icon(Icons.add_circle_outline_rounded, size: 18, color: AppTheme.brightGreen),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ],

                    const SizedBox(height: 8),
                    if (startingProducts.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF14131A) : const Color(0xFFF5F7F5),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Text(
                          'No products listed. Type item above (catalogue matches appear live) or tap Sync from Cart.',
                          style: TextStyle(fontSize: 11, color: AppTheme.mutedSlate),
                        ),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: startingProducts.map((p) {
                          final matched = catalogue.where((c) => c.name.toLowerCase() == p.toLowerCase()).firstOrNull;
                          final imgPath = matched?.customImagePath ?? matched?.assetPath;
                          return Chip(
                            avatar: (imgPath != null && imgPath.isNotEmpty)
                                ? ClipOval(
                                    child: UniversalImage(
                                      imagePath: imgPath,
                                      width: 18,
                                      height: 18,
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : (matched?.emoji != null ? Text(matched!.emoji!, style: const TextStyle(fontSize: 12)) : null),
                            label: Text(p, style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w600)),
                            deleteIcon: const Icon(Icons.close_rounded, size: 14),
                            onDeleted: () => setModalState(() => startingProducts.remove(p)),
                            backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 14),

                    // Global Expense Categories
                    const Text('Expense Category', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 38,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        children: ExpenseCategories.all.map((cat) {
                          final isSel = selectedCategory == cat;
                          final catColor = ExpenseCategories.colorFor(cat);
                          return Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              selected: isSel,
                              selectedColor: catColor,
                              backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                              label: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    ExpenseCategories.iconFor(cat),
                                    size: 14,
                                    color: isSel ? Colors.white : catColor,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    cat,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: isSel ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                    ),
                                  ),
                                ],
                              ),
                              onSelected: (val) {
                                if (val) setModalState(() => selectedCategory = cat);
                              },
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Payment Method
                    const Text('Payment Method', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: InkWell(
                            onTap: () => setModalState(() => paymentMethod = 'Company Credit Card'),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: paymentMethod == 'Company Credit Card'
                                    ? AppTheme.electricPurple
                                    : (isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2)),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.credit_card_rounded,
                                    size: 17,
                                    color: paymentMethod == 'Company Credit Card' ? Colors.white : AppTheme.mutedSlate,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Company Card',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: paymentMethod == 'Company Credit Card'
                                          ? Colors.white
                                          : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: InkWell(
                            onTap: () => setModalState(() => paymentMethod = 'Member Cash/Card'),
                            borderRadius: BorderRadius.circular(12),
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              decoration: BoxDecoration(
                                color: paymentMethod == 'Member Cash/Card'
                                    ? AppTheme.brightOrange
                                    : (isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2)),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    Icons.payments_outlined,
                                    size: 17,
                                    color: paymentMethod == 'Member Cash/Card' ? Colors.white : AppTheme.mutedSlate,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Personal / Cash',
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.bold,
                                      color: paymentMethod == 'Member Cash/Card'
                                          ? Colors.white
                                          : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    // Personal Payer Picker (excludes Viewers)
                    if (paymentMethod == 'Member Cash/Card' && effectivePayers.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      const Text('Paid By Flatmate:', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: AppTheme.mutedSlate)),
                      const SizedBox(height: 6),
                      SizedBox(
                        height: 36,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: effectivePayers.map((m) {
                            final sel = paidByMemberId == m.id;
                            return Padding(
                              padding: const EdgeInsets.only(right: 6),
                              child: ChoiceChip(
                                selected: sel,
                                label: Text(m.name, style: const TextStyle(fontSize: 11.5)),
                                selectedColor: AppTheme.brightOrange,
                                backgroundColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                                labelStyle: TextStyle(
                                  color: sel ? Colors.white : (isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                                  fontWeight: FontWeight.w600,
                                ),
                                onSelected: (v) {
                                  if (v) setModalState(() => paidByMemberId = m.id);
                                },
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),

                    // Expense Description
                    const Text('Description', style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.w600, fontSize: 13)),
                    const SizedBox(height: 6),
                    TextField(
                      controller: notesCtrl,
                      minLines: 2,
                      maxLines: 4,
                      style: TextStyle(fontSize: 12.5, color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark),
                      decoration: InputDecoration(
                        prefixIcon: const Padding(
                          padding: EdgeInsets.only(bottom: 18),
                          child: Icon(Icons.notes_rounded, size: 18, color: AppTheme.brightCyan),
                        ),
                        hintText: 'Add expense description, purpose, or remarks...',
                        filled: true,
                        fillColor: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
                        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      ),
                    ),

                    if (receiptPath != null && receiptPath!.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1B1A22) : const Color(0xFFF1F5F2),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.attachment_rounded, size: 18, color: AppTheme.brightGreen),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'Receipt attached • ${DateFormat('dd MMM yyyy').format(expenseDate)}',
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                            ),
                            TextButton(
                              onPressed: () => setModalState(() => receiptPath = null),
                              child: const Text('Remove', style: TextStyle(fontSize: 11, color: AppTheme.brightRed)),
                            ),
                          ],
                        ),
                      ),
                    ],

                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isEditing ? AppTheme.brightOrange : AppTheme.brightGreen,
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                        ),
                        onPressed: () async {
                          final amt = double.tryParse(amountCtrl.text.trim());
                          if (amt == null || amt <= 0) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Please enter a valid bill amount!'),
                                backgroundColor: AppTheme.brightRed,
                              ),
                            );
                            return;
                          }

                          final String rawTitle = titleCtrl.text.trim();
                          final String effectiveTitle = rawTitle.isNotEmpty
                              ? rawTitle
                              : (startingProducts.isNotEmpty
                                  ? '$selectedCategory (${startingProducts.take(2).join(", ")})'
                                  : '$selectedCategory Expense');

                          final String? combinedNotes;
                          if (startingProducts.isNotEmpty) {
                            combinedNotes = notesCtrl.text.trim().isNotEmpty
                                ? 'Products: ${startingProducts.join(", ")} • ${notesCtrl.text.trim()}'
                                : 'Products: ${startingProducts.join(", ")}';
                          } else {
                            combinedNotes = notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null;
                          }

                          final monthKey =
                              '${expenseDate.year}-${expenseDate.month.toString().padLeft(2, '0')}';
                          final splitIds = existingExpense?.splitMemberIds ??
                              members.where((m) => !m.isOnVacation && !m.isViewer).map((m) => m.id).toList();

                          final expItem = ExpenseItem(
                            id: existingExpense?.id ?? const Uuid().v4(),
                            title: effectiveTitle,
                            amount: amt,
                            paymentMethod: paymentMethod,
                            paidByMemberId: paymentMethod == 'Company Credit Card' ? 'company' : paidByMemberId,
                            splitMemberIds: splitIds.isNotEmpty
                                ? splitIds
                                : effectivePayers.map((m) => m.id).toList(),
                            category: selectedCategory,
                            date: expenseDate,
                            isSettled: existingExpense?.isSettled ?? false,
                            monthKey: monthKey,
                            receiptPath: receiptPath,
                            notes: combinedNotes,
                            ocrText: ocrText,
                          );

                          if (isEditing) {
                            await storage.updateExpense(expItem);
                          } else {
                            final allExp = storage.getExpenses();
                            await storage.saveExpenses([expItem, ...allExp]);
                          }

                          // Mark cart items as bought if applicable
                          if (markCartItemsBought || startingProducts.isNotEmpty) {
                            final pLower = startingProducts.map((p) => p.toLowerCase()).toSet();
                            final shopping = storage.getShopping();
                            bool shopChanged = false;
                            final updatedShop = shopping.map((s) {
                              if (!s.isBought && ((markCartItemsBought && s.isInCart) || pLower.contains(s.name.toLowerCase()))) {
                                shopChanged = true;
                                return s.copyWith(isBought: true, isInCart: false);
                              }
                              return s;
                            }).toList();
                            if (shopChanged) {
                              await storage.saveShopping(updatedShop);
                            }
                            for (final p in startingProducts) {
                              await storage.recordRecentlyUsed(p);
                            }
                          }

                          if (selectedCategory == 'Gas & Cooking Cylinder') {
                            await storage.setLastGasPurchaseDate(expenseDate);
                          }

                          CloudSyncService().syncNow(storage, pushFirst: true);
                          HapticFeedback.lightImpact();
                          await AudioService().playDoneSound();
                          onSaved?.call();

                          if (ctx.mounted) Navigator.pop(ctx);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text(isEditing
                                    ? '✅ Updated "$effectiveTitle" (${settings.currency} ${amt.toStringAsFixed(2)})'
                                    : '✅ Added "$effectiveTitle" (${settings.currency} ${amt.toStringAsFixed(2)})'),
                                backgroundColor: AppTheme.brightGreen,
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          }
                        },
                        child: Text(
                          isEditing ? 'Update Expense Record' : 'Save Expense',
                          style: const TextStyle(fontFamily: 'Poppins', fontWeight: FontWeight.bold, fontSize: 15),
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
