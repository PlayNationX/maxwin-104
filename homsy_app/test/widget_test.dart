import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:homsy_app/main.dart';
import 'package:homsy_app/constants/app_release_config.dart';
import 'package:homsy_app/services/app_update_service.dart';
import 'package:homsy_app/services/storage_service.dart';
import 'package:homsy_app/utils/malayalam_dictionary.dart';
import 'package:homsy_app/models/catalogue_item.dart';
import 'package:homsy_app/models/chore_item.dart';
import 'package:homsy_app/models/member.dart';
import 'package:homsy_app/models/shopping_item.dart';
import 'package:homsy_app/models/sticky_note.dart';
import 'package:homsy_app/services/rotation_service.dart';
import 'package:homsy_app/services/settlement_service.dart';
import 'package:homsy_app/services/audio_service.dart';
import 'package:homsy_app/models/company_settings.dart';
import 'package:homsy_app/widgets/global_expense_dialog.dart';
import 'package:homsy_app/constants/expense_categories.dart';
import 'package:homsy_app/models/expense_item.dart';
import 'package:homsy_app/utils/bundled_catalogue_assets.dart';
import 'package:homsy_app/utils/aisle_mapper.dart';
import 'package:homsy_app/utils/whatsapp_helper.dart';
import 'package:homsy_app/services/urgent_reminder_service.dart';
import 'package:homsy_app/widgets/fridge_qr_poster_dialog.dart';
import 'package:homsy_app/widgets/member_vacation_dialog.dart';
import 'package:homsy_app/screens/catalogue_screen.dart';
import 'package:homsy_app/screens/dashboard_screen.dart';
import 'package:homsy_app/screens/members_screen.dart';
import 'package:homsy_app/screens/shopping_screen.dart';
import 'package:homsy_app/screens/tasks_screen.dart';
import 'package:homsy_app/screens/finances_screen.dart';
import 'package:homsy_app/screens/settings_screen.dart';

void main() {
  testWidgets('MAXWIN accommodation app smoke test', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();

    await tester.pumpWidget(HomsyApp(storage: storage));
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.textContaining('MAXWIN'), findsWidgets);
  });

  test('Fresh Storage initializes with 0 fake members so cloud data is never overwritten', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();

    expect(storage.getMembers(), isEmpty);
    expect(storage.getStickyNotes(), isEmpty);
    expect(storage.getLoggedInMember(), isNull);
  });

  test('Malayalam dictionary auto-suggests and splits names cleanly', () {
    expect(suggestMalayalamName('Tomato'), 'തക്കാളി');
    expect(suggestMalayalamName('Capsicum'), 'കാപ്സിക്കം');
    expect(suggestMalayalamName('Onion'), 'സവാള / ഉള്ളി');
    expect(suggestMalayalamName('Fresh Chicken'), 'കോഴിയിറച്ചി / ചിക്കൻ');

    final (eng1, mal1) = splitItemNameAndMalayalam('Beetroot (ബീറ്റ്റൂട്ട്)');
    expect(eng1, 'Beetroot');
    expect(mal1, 'ബീറ്റ്റൂട്ട്');

    final (eng2, mal2) = splitItemNameAndMalayalam('Tomato (തക്കാളി)');
    expect(eng2, 'Tomato');
    expect(mal2, 'തക്കാളി');

    final (eng3, mal3) = splitItemNameAndMalayalam('Potato');
    expect(eng3, 'Potato');
    expect(mal3, 'ഉരുളക്കിഴങ്ങ്');
  });

  test('CatalogueItem serializes and deserializes malayalamName correctly', () {
    const item = CatalogueItem(
      id: 'c1',
      name: 'Onion',
      malayalamName: 'ഉള്ളി',
      category: 'Vegetables',
    );

    final json = item.toJson();
    expect(json['malayalamName'], 'ഉള്ളി');

    final revived = CatalogueItem.fromJson(json);
    expect(revived.malayalamName, 'ഉള്ളി');
    expect(revived.name, 'Onion');
  });

  test('Member PIN security: No default 1234 backdoor', () {
    const defaultMember = Member(id: 'm1', name: 'Test', colorValue: 0xFF123456);
    expect(defaultMember.pin, isEmpty);

    const sabith = Member(id: 'm1', name: 'SABITH (Admin)', colorValue: 0xFF123456, pin: '5603');
    expect(sabith.pin == '1234', isFalse);
    expect(sabith.pin == '5603', isTrue);
  });

  test('ShoppingItem tracks addedByName and addedByMemberId correctly', () {
    final item = ShoppingItem(
      id: 's1',
      name: 'Mutton',
      category: 'Meat & Fish',
      quantity: '1',
      addedByMemberId: 'm1',
      addedByName: 'Sabith',
    );

    final json = item.toJson();
    expect(json['addedByName'], 'Sabith');
    expect(json['addedByMemberId'], 'm1');

    final revived = ShoppingItem.fromJson(json);
    expect(revived.addedByName, 'Sabith');
    expect(revived.addedByMemberId, 'm1');
    expect(revived.name, 'Mutton');
  });

  test('StorageService hasRealGasPurchase returns false when no gas cylinder expense exists', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();

    expect(storage.hasRealGasPurchase(), isFalse);
  });

  test('Member outstanding balance persists positive and negative values correctly', () {
    const memberOwes = Member(
      id: 'm1',
      name: 'Aslam',
      colorValue: 0xFF22C55E,
      outstandingBalance: 150.0,
    );
    final jsonOwes = memberOwes.toJson();
    expect(jsonOwes['outstandingBalance'], 150.0);
    final revivedOwes = Member.fromJson(jsonOwes);
    expect(revivedOwes.outstandingBalance, 150.0);

    const memberCredit = Member(
      id: 'm2',
      name: 'Ratheesh',
      colorValue: 0xFF3B82F6,
      outstandingBalance: -75.50,
    );
    final jsonCredit = memberCredit.toJson();
    expect(jsonCredit['outstandingBalance'], -75.50);
    final revivedCredit = Member.fromJson(jsonCredit);
    expect(revivedCredit.outstandingBalance, -75.50);
  });

  test('Laundry rotation with odd member count keeps fixed jodies and 1 stable single', () {
    final oddMembers = [
      const Member(id: 'm1', name: 'Member 1', colorValue: 0xFF111111, laundryOrderIndex: 0),
      const Member(id: 'm2', name: 'Member 2', colorValue: 0xFF222222, laundryOrderIndex: 1),
      const Member(id: 'm3', name: 'Member 3', colorValue: 0xFF333333, laundryOrderIndex: 2),
      const Member(id: 'm4', name: 'Member 4', colorValue: 0xFF444444, laundryOrderIndex: 3),
      const Member(id: 'm5', name: 'Member 5', colorValue: 0xFF555555, laundryOrderIndex: 4),
    ];

    // Day 0: Jodi 1 (m1 & m2)
    final d0 = RotationService.getDutiesForDate(DateTime(2026, 1, 1), oddMembers);
    expect(d0.laundryMembers.length, 2);
    expect(d0.laundryMembers[0].id, 'm1');
    expect(d0.laundryMembers[1].id, 'm2');

    // Day 1: Jodi 2 (m3 & m4)
    final d1 = RotationService.getDutiesForDate(DateTime(2026, 1, 2), oddMembers);
    expect(d1.laundryMembers.length, 2);
    expect(d1.laundryMembers[0].id, 'm3');
    expect(d1.laundryMembers[1].id, 'm4');

    // Day 2: Jodi 3 (m5 single)
    final d2 = RotationService.getDutiesForDate(DateTime(2026, 1, 3), oddMembers);
    expect(d2.laundryMembers.length, 1);
    expect(d2.laundryMembers[0].id, 'm5');

    // Day 3: Loops back to Jodi 1 (m1 & m2 never separated)
    final d3 = RotationService.getDutiesForDate(DateTime(2026, 1, 4), oddMembers);
    expect(d3.laundryMembers.length, 2);
    expect(d3.laundryMembers[0].id, 'm1');
    expect(d3.laundryMembers[1].id, 'm2');
  });

  test('3 Rooms cleaning rotation rotates weekly per room', () {
    final members = [
      const Member(id: 'm1', name: 'R1 Cleaner 1', colorValue: 0xFF111111, roomNumber: 1, roomOrderIndex: 0, offDay: 'Friday'),
      const Member(id: 'm2', name: 'R1 Cleaner 2', colorValue: 0xFF222222, roomNumber: 1, roomOrderIndex: 1, offDay: 'Friday'),
      const Member(id: 'm3', name: 'R2 Cleaner 1', colorValue: 0xFF333333, roomNumber: 2, roomOrderIndex: 0, offDay: 'Sunday'),
      const Member(id: 'm4', name: 'R3 Cleaner 1', colorValue: 0xFF444444, roomNumber: 3, roomOrderIndex: 0, offDay: 'Friday'),
    ];

    // Weekly cleaners for Week 0
    final r1W0 = RotationService.getWeeklyRoomCleaner(1, DateTime(2026, 1, 9), members); // Friday
    expect(r1W0?.id, 'm1');

    // Weekly cleaners for Week 1
    final r1W1 = RotationService.getWeeklyRoomCleaner(1, DateTime(2026, 1, 16), members); // Next Friday
    expect(r1W1?.id, 'm2');

    // Weekly cleaner for Room 2
    final r2 = RotationService.getWeeklyRoomCleaner(2, DateTime(2026, 1, 9), members);
    expect(r2?.id, 'm3');
  });

  test('StorageService extra budget operations work correctly', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();

    expect(storage.getExtraBudgets('2026-12'), isEmpty);
    expect(storage.getTotalExtraBudget('2026-12'), 0.0);

    await storage.addExtraBudget(
      monthKey: '2026-12',
      amount: 450.0,
      description: 'Ramadan Allowance',
      createdBy: 'Admin',
    );
    await storage.addExtraBudget(
      monthKey: '2026-12',
      amount: 150.0,
      description: 'Sponsor Deposit',
      createdBy: 'Admin',
    );

    final list = storage.getExtraBudgets('2026-12');
    expect(list.length, 2);
    expect(storage.getTotalExtraBudget('2026-12'), 600.0);

    // Delete one
    await storage.deleteExtraBudget(list[0]['id'].toString());
    expect(storage.getExtraBudgets('2026-12').length, 1);
    expect(storage.getTotalExtraBudget('2026-12'), 150.0);
  });

  testWidgets('CatalogueScreen swipes across all categories without framework assertion errors and supports 2X zoom', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();

    // Mobile size (390x844 @ 1x) -> should use 3 columns
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(MaterialApp(home: CatalogueScreen(storage: storage)));
    await tester.pumpAndSettle();

    final gridFinder = find.byType(GridView);
    expect(gridFinder, findsWidgets);
    final mobileGrid = tester.widget<GridView>(gridFinder.first);
    final mobileDelegate = mobileGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(mobileDelegate.crossAxisCount, 3);

    // Tap zoom icon on first product to verify 2X enlarge dialog opens cleanly
    final zoomFinder = find.byIcon(Icons.zoom_in_rounded);
    expect(zoomFinder, findsWidgets);
    await tester.tap(zoomFinder.first);
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.text('Close'));
    await tester.pumpAndSettle();

    // Swipe across categories multiple times & trigger storage notifyListeners mid-swipe
    for (int i = 0; i < 6; i++) {
      await tester.drag(find.byType(TabBarView), const Offset(-320, 0));
      await tester.pump(const Duration(milliseconds: 80));
      storage.notifyListeners();
      await tester.pumpAndSettle();
    }
    expect(tester.takeException(), isNull);

    // Tablet size (768x1024 @ 1x) -> should use 5 columns
    tester.view.physicalSize = const Size(768, 1024);
    tester.view.devicePixelRatio = 1.0;
    await tester.pumpWidget(MaterialApp(home: CatalogueScreen(storage: storage)));
    await tester.pumpAndSettle();
    final tabletGrid = tester.widget<GridView>(find.byType(GridView).first);
    final tabletDelegate = tabletGrid.gridDelegate as SliverGridDelegateWithFixedCrossAxisCount;
    expect(tabletDelegate.crossAxisCount, 5);
  });

  test('StorageService externalizes and restores cloud images without losing local data', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();

    const fakeB64 = 'data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';
    await storage.addCatalogueItem(
      const CatalogueItem(
        id: 'test_onion',
        name: 'Test Onion',
        category: 'Vegetables',
        customImagePath: fakeB64,
        emoji: '🧅',
      ),
    );

    final externalMap = <String, Map<String, String>>{};
    final lightweightJson = storage.exportAccommodationJson(
      overrideTimestamp: '2026-12-01T22:00:00Z',
      externalizeImages: true,
      outExternalImages: externalMap,
    );

    expect(externalMap.containsKey('cat_test_onion'), true);
    expect(externalMap['cat_test_onion']!['data'], fakeB64);

    final decoded = jsonDecode(lightweightJson) as Map<String, dynamic>;
    final catList = decoded['catalogue'] as List;
    final exportedItem = catList.firstWhere((e) => e['id'] == 'test_onion');
    expect((exportedItem['customImagePath'] as String).startsWith('cloud_img:cat_test_onion:'), true);

    // Simulate a second device merging lightweight core JSON then applying single image
    SharedPreferences.setMockInitialValues({});
    final device2 = await StorageService.init();
    await device2.mergeAccommodationJson(lightweightJson);
    final pending = device2.getPendingCloudImageDownloads();
    expect(pending.any((p) => p.key == 'cat_test_onion'), true);

    await device2.applyDownloadedCloudImage(
      'cat_test_onion',
      externalMap['cat_test_onion']!['hash']!,
      fakeB64,
    );
    expect(device2.getPendingCloudImageDownloads().any((p) => p.key == 'cat_test_onion'), false);
    final restored = device2.getCatalogue().firstWhere((c) => c.id == 'test_onion');
    expect(restored.customImagePath, fakeB64);
  });

  test('AudioService disables sound when settings use Mute tone', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();

    await storage.saveSettings(storage.getSettings().copyWith(soundChimeTone: 'Mute'));
    expect(AudioService().soundEnabled, isFalse);

    await storage.saveSettings(storage.getSettings().copyWith(soundChimeTone: 'Bright Success'));
    expect(AudioService().soundEnabled, isTrue);

    AudioService().toggleSound();
    expect(AudioService().soundEnabled, isFalse);
  });

  test('BundledCatalogueAssets resolves bundled assets offline and skips duplicate cloud downloads', () async {
    expect(BundledCatalogueAssets.paths.length, 108);
    final firstEntry = BundledCatalogueAssets.paths.entries.first;
    final cloudRef = 'cloud_img:${firstEntry.key}:${BundledCatalogueAssets.hashes[firstEntry.key]}';
    expect(BundledCatalogueAssets.resolveBundledAsset(cloudRef), firstEntry.value);
    expect(
      BundledCatalogueAssets.isBundledUpToDate(
        firstEntry.key,
        BundledCatalogueAssets.hashes[firstEntry.key]!,
      ),
      isTrue,
    );

    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    await storage.addCatalogueItem(
      CatalogueItem(
        id: 'bundled_check',
        name: 'Bundled Check',
        category: 'Vegetables',
        customImagePath: cloudRef,
      ),
    );
    final pending = storage.getPendingCloudImageDownloads();
    expect(pending.any((p) => p.key == firstEntry.key), isFalse);
  });

  test('14+ members fixed weekday laundry covers Monday..Sunday and keeps pairs on vacation', () {
    final members = List.generate(
      14,
      (i) => Member(
        id: 'm${i + 1}',
        name: 'Member ${i + 1}',
        colorValue: 0xFF22C55E,
        kitchenOrderIndex: i,
        laundryOrderIndex: i,
        laundryDay: (i ~/ 2) + 1, // Mon=1 .. Sun=7
        isOnVacation: i == 0, // Member 1 on vacation
      ),
    );

    // Sunday (2026-12-06 is a Sunday -> weekday == 7) shows Members 13 & 14
    final sundayDuties = RotationService.getDutiesForDate(DateTime(2026, 12, 6), members);
    expect(sundayDuties.laundryMembers.map((m) => m.id).toList(), ['m13', 'm14']);

    // Monday (2026-12-07 is a Monday -> weekday == 1) STILL shows Member 1 & 2 (no auto shift)
    final mondayDuties = RotationService.getDutiesForDate(DateTime(2026, 12, 7), members);
    expect(mondayDuties.laundryMembers.map((m) => m.id).toList(), ['m1', 'm2']);

    // Kitchen skips Member 1 (on vacation) while active members stay sorted cleanly
    expect(sundayDuties.kitchenMember?.id, isNot('m1'));

    // Adding a 15th member on Wednesday preserves 3 on Wed without disrupting others
    final with15th = [
      ...members,
      const Member(id: 'm15', name: 'Member 15', colorValue: 0xFF3B82F6, laundryOrderIndex: 14, laundryDay: 3),
    ];
    final wedDuties = RotationService.getDutiesForDate(DateTime(2026, 12, 9), with15th);
    expect(wedDuties.laundryMembers.map((m) => m.id).toList(), ['m5', 'm6', 'm15']);
  });

  test('Payment ledger supports partial Paid/Received, Edit/Delete, and updateExpense', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();

    // Company owes Sabith 997.29; Company pays 500 -> remaining 497.29
    await storage.addMemberPaymentEntry(
      monthKey: '2026-12',
      memberId: 'sabith',
      memberName: 'SABITH',
      type: 'paid_to_member',
      amount: 500.0,
      date: DateTime(2026, 12, 7),
      note: 'Partial Cash Transfer',
      recordedBy: 'Admin',
    );
    expect(storage.getPaidToMemberTotal('2026-12', 'sabith'), 500.0);
    expect(-997.29 + storage.getPaidToMemberTotal('2026-12', 'sabith'), closeTo(-497.29, 0.001));

    final entry = storage.getMemberPaymentHistory('2026-12', 'sabith').first;
    await storage.updateMemberPaymentEntry({...entry, 'amount': 600.0});
    expect(storage.getPaidToMemberTotal('2026-12', 'sabith'), 600.0);

    await storage.deleteMemberPaymentEntry(entry['id'] as String);
    expect(storage.getPaidToMemberTotal('2026-12', 'sabith'), 0.0);

    // updateExpense replaces title & amount cleanly
    final exp = ExpenseItem(
      id: 'exp_1',
      title: 'Old Title',
      amount: 42.0,
      paymentMethod: 'Company Credit Card',
      paidByMemberId: 'company',
      splitMemberIds: ['sabith'],
      category: ExpenseCategories.all.first,
      date: DateTime(2026, 12, 7),
      monthKey: '2026-12',
    );
    await storage.saveExpenses([exp]);
    await storage.updateExpense(exp.copyWith(title: 'Updated Nesto', amount: 88.50, category: ExpenseCategories.normalize('Wifi Bill')));
    final loaded = storage.getExpenses().firstWhere((e) => e.id == 'exp_1');
    expect(loaded.title, 'Updated Nesto');
    expect(loaded.amount, 88.50);
    expect(loaded.category, 'Internet & WiFi');
  });

  test('Fresh install syncs remote company allowance without resetting cloud to 250 AED', () async {
    // Device 1 has allowance updated to 350.0 several days ago
    SharedPreferences.setMockInitialValues({});
    final dev1 = await StorageService.init();
    await dev1.updateCompanyAllowance(350.0);
    const oldTs = '2026-12-01T09:00:00.000Z';
    final dev1Json = dev1.exportAccommodationJson(overrideTimestamp: oldTs);
    final decoded = jsonDecode(dev1Json) as Map<String, dynamic>;
    (decoded['settings'] as Map<String, dynamic>)['lastUpdated'] = oldTs;

    // Device 2 is freshly installed NOW (default 250.0, unedited)
    SharedPreferences.setMockInitialValues({});
    final dev2 = await StorageService.init();
    expect(dev2.getSettings().lastUpdated, isNull);

    await dev2.mergeAccommodationJson(jsonEncode(decoded));
    expect(dev2.getSettings().allowancePerMember, 350.0);
  });

  test('7-Day Soft-Delete Trash Bin restores deleted expenses cleanly', () async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();

    final exp = ExpenseItem(
      id: 'exp_trash_1',
      title: 'Trash Test Expense',
      amount: 120.0,
      paymentMethod: 'Company Credit Card',
      paidByMemberId: 'company',
      splitMemberIds: const ['m1'],
      category: 'Grocery',
      date: DateTime(2026, 12, 8),
      monthKey: '2026-12',
    );
    await storage.saveExpenses([exp]);
    await storage.moveExpenseToTrash(exp, deletedBy: 'Admin');

    expect(storage.getExpenses(), isEmpty);
    expect(storage.getTrashItems().length, 1);

    final trashId = storage.getTrashItems().first['trashId'] as String;
    final restored = await storage.restoreTrashItem(trashId);
    expect(restored, isTrue);
    expect(storage.getExpenses().length, 1);
    expect(storage.getExpenses().first.title, 'Trash Test Expense');
    expect(storage.getTrashItems(), isEmpty);
  });

  test('AisleMapper, Weekly Staples, WhatsAppHelper & UrgentReminderService behave accurately', () async {
    expect(
      AisleMapper.aisleForItem(ShoppingItem(id: '1', name: 'Tomato', category: 'Vegetables')),
      '🥬 Produce (Fruits & Veg)',
    );
    expect(
      AisleMapper.aisleForItem(ShoppingItem(id: '2', name: 'Dettol', category: 'Cleaning & Household')),
      '🧹 Household & Cleaning',
    );
    expect(WhatsAppHelper.normalizePhoneDigits('0555780414'), '971555780414');

    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    expect(await storage.toggleWeeklyStaple(name: 'Fresh Milk', category: 'Dairy & Eggs'), isTrue);
    expect(storage.getWeeklyStaples().length, 1);
    expect(await storage.toggleWeeklyStaple(name: 'Fresh Milk'), isFalse);
    expect(storage.getWeeklyStaples(), isEmpty);

    await storage.saveExpenses([
      ExpenseItem(
        id: 'gas1',
        title: 'Cooking Gas Refill',
        amount: 95.0,
        paymentMethod: 'Company Credit Card',
        paidByMemberId: 'company',
        splitMemberIds: const ['m1'],
        category: 'Gas & Cooking Cylinder',
        date: DateTime(2026, 11, 1),
        monthKey: '2026-11',
      ),
    ]);
    final alerts = UrgentReminderService.evaluateAlerts(storage, nowOverride: DateTime(2026, 12, 10));
    expect(alerts.any((a) => a.actionType == 'gas'), isTrue);
  });

  testWidgets('CatalogueScreen makes already-in-list items unselectable and sorts them below unselected items', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    await storage.saveCatalogue([
      const CatalogueItem(id: 'a1', name: 'Apple', category: 'Fruits', orderIndex: 0),
      const CatalogueItem(id: 'a2', name: 'Banana', category: 'Fruits', orderIndex: 1),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: CatalogueScreen(
          storage: storage,
          alreadyInListNames: const {'apple'},
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('IN LIST'), findsOneWidget);

    // Tapping Apple (already in list) should NOT select it
    await tester.tap(find.text('Apple').first);
    await tester.pump();
    expect(find.textContaining('Done (1)'), findsNothing);

    // Banana (unselected) should appear above Apple in grid order
    final bananaY = tester.getTopLeft(find.text('Banana').first).dy;
    final appleY = tester.getTopLeft(find.text('Apple').first).dy;
    expect(bananaY <= appleY, isTrue);

    // Tapping Banana selects it cleanly
    await tester.tap(find.text('Banana').first);
    await tester.pump();
    expect(find.text('Done (1)'), findsOneWidget);
  });

  testWidgets('All main screens render cleanly at 320x640 with 1.25x text scale without RenderFlex overflow', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final members = List.generate(14, (i) {
      return Member(
        id: 'm${i + 1}',
        name: i == 0 ? 'SABITH (Admin)' : (i == 1 ? 'GIREESH KUMAR' : 'MEMBER ${i + 1}'),
        role: i == 0 ? 'Admin' : 'Member',
        colorValue: 0xFF10B981,
        phoneNumber: '+9715000000${i.toString().padLeft(2, '0')}',
        offDay: i.isEven ? 'Friday' : 'Sunday',
        bathroomGroup: i < 7 ? 1 : 2,
        roomNumber: (i % 3) + 1,
        kitchenOrderIndex: i,
        laundryOrderIndex: i,
        laundryDay: (i ~/ 2) + 1,
        roomOrderIndex: i ~/ 3,
      );
    });
    await storage.saveMembers(members);
    await storage.setLoggedInMemberId(members.first.id);

    final now = DateTime.now();
    final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    await storage.addExtraBudget(
      monthKey: monthKey,
      amount: 100.0,
      description: 'Extra Gas Allowance',
      createdBy: 'SABITH (Admin)',
    );
    await storage.saveExpenses([
      ExpenseItem(
        id: 'e1',
        title: 'Fresh Vegetables & Chicken Supply',
        amount: 1744.18,
        paymentMethod: 'Company Credit Card',
        paidByMemberId: 'company',
        splitMemberIds: members.map((m) => m.id).toList(),
        category: ExpenseCategories.all.first,
        date: now,
        monthKey: monthKey,
      ),
    ]);

    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    String currentStep = 'init';
    final capturedErrors = <String>[];
    final prevOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      final full = details.toString();
      if (!full.contains('Unable to load asset') && !full.contains('HTTP request failed')) {
        final lines = full.split('\n').where((l) =>
            l.contains('overflowed') ||
            l.contains('lib/screens/') ||
            l.contains('The relevant error-causing widget was:') ||
            l.contains('Text(')).take(6).join(' | ');
        capturedErrors.add('[$currentStep] $lines');
      }
    };

    try {
      Widget wrapNarrow(Widget child) {
        return MaterialApp(
          builder: (context, c) => MediaQuery(
            data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(1.25)),
            child: c!,
          ),
          home: child,
        );
      }

      // 1. DashboardScreen
      currentStep = 'Dashboard';
      await tester.pumpWidget(wrapNarrow(DashboardScreen(storage: storage, onNavigateToTab: (_, {int? subTabIndex}) {})));
      await tester.pump(const Duration(milliseconds: 500));

      // 2. ShoppingScreen
      currentStep = 'Shopping';
      await tester.pumpWidget(wrapNarrow(ShoppingScreen(storage: storage)));
      await tester.pump(const Duration(milliseconds: 500));

      // 3. TasksScreen across Today's Duty, 7-Day & Heatmap, Bathrooms & Rooms, Logbook
      currentStep = 'Tasks:Today';
      await tester.pumpWidget(wrapNarrow(TasksScreen(storage: storage)));
      await tester.pump(const Duration(milliseconds: 500));

      currentStep = 'Tasks:7Day';
      await tester.tap(find.text('7-Day & Heatmap'));
      await tester.pump(const Duration(milliseconds: 400));

      currentStep = 'Tasks:BathRooms';
      await tester.tap(find.text('Bathrooms & Rooms'));
      await tester.pump(const Duration(milliseconds: 400));

      currentStep = 'Tasks:Logbook';
      await tester.tap(find.text('Logbook'));
      await tester.pump(const Duration(milliseconds: 400));

      // 4. FinancesScreen across Budget & Graphs, Transactions, Settlement tabs
      currentStep = 'Finances:Budget';
      await tester.pumpWidget(wrapNarrow(FinancesScreen(storage: storage)));
      await tester.pump(const Duration(milliseconds: 500));

      currentStep = 'Finances:Transactions';
      await tester.tap(find.text('Transactions'));
      await tester.pump(const Duration(milliseconds: 400));

      currentStep = 'Finances:Settlement';
      await tester.tap(find.text('Settlement'));
      await tester.pump(const Duration(milliseconds: 400));

      // 5. SettingsScreen
      currentStep = 'Settings';
      await tester.pumpWidget(wrapNarrow(SettingsScreen(storage: storage)));
      await tester.pump(const Duration(milliseconds: 500));
    } finally {
      FlutterError.onError = prevOnError;
    }

    expect(capturedErrors, isEmpty, reason: 'Found layout/overflow errors:\n${capturedErrors.join('\n')}');
  });

  testWidgets('Individual member payment reminder Ping works for pending members who owe company', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    final members = List.generate(4, (i) {
      return Member(
        id: 'm${i + 1}',
        name: i == 0 ? 'SABITH (Admin)' : 'MEMBER ${i + 1}',
        role: i == 0 ? 'Admin' : 'Member',
        colorValue: 0xFF10B981,
        phoneNumber: '+97150000000${i + 1}',
        outstandingBalance: i == 0 ? 0.0 : 250.0,
      );
    });
    await storage.saveMembers(members);
    await storage.setLoggedInMemberId(members.first.id);

    final now = DateTime.now();
    final monthKey = '${now.year}-${now.month.toString().padLeft(2, '0')}';
    await storage.saveExpenses([
      ExpenseItem(
        id: 'e_over',
        title: 'Big Grocery',
        amount: 2000.0,
        paymentMethod: 'Company Credit Card',
        paidByMemberId: 'company',
        splitMemberIds: members.map((m) => m.id).toList(),
        category: ExpenseCategories.all.first,
        date: now,
        monthKey: monthKey,
      ),
    ]);

    await tester.pumpWidget(MaterialApp(home: FinancesScreen(storage: storage)));
    await tester.pump(const Duration(milliseconds: 500));

    await tester.tap(find.text('Settlement'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    // Scroll Settlement ListView until Member 2 is comfortably centered above sticky summary bar
    final verticalScrollable = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    await tester.scrollUntilVisible(
      find.text('MEMBER 3'),
      150.0,
      scrollable: verticalScrollable.last,
    );
    await tester.pump(const Duration(milliseconds: 300));

    final pingFinder = find.text('Ping');
    expect(pingFinder, findsWidgets);
    await tester.tap(pingFinder.first);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.textContaining('Reminder Card:'), findsOneWidget);
    expect(find.textContaining('Net Balance Owed:'), findsOneWidget);
    expect(find.text('Send WhatsApp'), findsOneWidget);
  });

  testWidgets('Printable Fridge QR Poster dialog opens cleanly without LayoutBuilder/IntrinsicWidth error', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    await storage.saveMembers([
      const Member(id: 'm1', name: 'SABITH (Admin)', role: 'Admin', colorValue: 0xFF10B981),
    ]);
    await storage.setLoggedInMemberId('m1');

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () => showFridgeQrPosterDialog(ctx, storage),
                child: const Text('Open Poster'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.text('Open Poster'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('Printable Fridge QR Poster'), findsOneWidget);
    expect(find.text('Save A4 PDF'), findsOneWidget);
  });

  test('Chore rotations, done states, unticks & accepted swaps sync deterministically across devices without auto-reverting', () async {
    final tOld = '2026-12-09T10:00:00.000Z';
    // Setup Device A & Device B with identical initial state at tOld
    final m1 = Member(
      id: 'm1',
      name: 'SABITH',
      colorValue: 0xFF10B981,
      offDay: 'Friday',
      bathroomGroup: 1,
      roomNumber: 1,
      kitchenOrderIndex: 0,
      laundryOrderIndex: 0,
      laundryDay: 1,
      bathroomOrderIndex: 0,
      roomOrderIndex: 0,
      lastUpdated: tOld,
    );
    final m2 = Member(
      id: 'm2',
      name: 'ABEESH',
      colorValue: 0xFF3B82F6,
      offDay: 'Sunday',
      bathroomGroup: 2,
      roomNumber: 2,
      kitchenOrderIndex: 1,
      laundryOrderIndex: 1,
      laundryDay: 2,
      bathroomOrderIndex: 0,
      roomOrderIndex: 0,
      lastUpdated: tOld,
    );

    SharedPreferences.setMockInitialValues({});
    final storageA = await StorageService.init();
    await storageA.saveMembers([m1, m2]);

    final exportedInitial = storageA.exportAccommodationJson();

    SharedPreferences.setMockInitialValues({});
    final storageB = await StorageService.init();
    await storageB.mergeAccommodationJson(exportedInitial, isAuthoritativeRestore: true);

    final oldTS = storageA.getMembers().first.lastUpdated!;

    // 1. Device A edits chore rotations (swap Kitchen & change m2 laundryDay + roomNumber)
    final updatedMembers = [
      storageA.getMembers()[0].copyWith(kitchenOrderIndex: 1, laundryDay: 3),
      storageA.getMembers()[1].copyWith(kitchenOrderIndex: 0, roomNumber: 3, bathroomGroup: 1, bathroomOrderIndex: 1),
    ];
    await storageA.saveMembers(updatedMembers);

    // saveMembers must advance lastUpdated on edited members
    final afterA = storageA.getMembers();
    expect(afterA[0].lastUpdated != oldTS, isTrue);
    expect(afterA[1].lastUpdated != oldTS, isTrue);

    // Merging older Device B JSON into Device A must NOT overwrite Device A's new rotation!
    final staleBJson = storageB.exportAccommodationJson();
    await storageA.mergeAccommodationJson(staleBJson);
    expect(storageA.getMemberById('m1')!.kitchenOrderIndex, 1);
    expect(storageA.getMemberById('m1')!.laundryDay, 3);
    expect(storageA.getMemberById('m2')!.roomNumber, 3);

    // Merging Device A JSON into Device B MUST update Device B's chore rotations!
    await storageB.mergeAccommodationJson(storageA.exportAccommodationJson());
    expect(storageB.getMemberById('m1')!.kitchenOrderIndex, 1);
    expect(storageB.getMemberById('m1')!.laundryDay, 3);
    expect(storageB.getMemberById('m2')!.kitchenOrderIndex, 0);
    expect(storageB.getMemberById('m2')!.bathroomGroup, 1);
    expect(storageB.getMemberById('m2')!.roomNumber, 3);

    // 2. Chore tick & untick + ChoreLog pruning syncs cleanly across devices
    await storageA.setChoreDone('2026-12-10', 'kitchen', true);
    await storageA.addChoreLog(
      ChoreLog(
        id: 'log1',
        dutyName: 'Kitchen Cleaning',
        memberName: 'SABITH',
        dateStr: '2026-12-10',
        timestamp: DateTime.now().toUtc().subtract(const Duration(seconds: 5)),
      ),
    );
    await storageB.mergeAccommodationJson(storageA.exportAccommodationJson());
    expect(storageB.isChoreDone('2026-12-10', 'kitchen'), isTrue);
    expect(storageB.getChoreLogs().any((l) => l.dutyName == 'Kitchen Cleaning'), isTrue);

    // Now untick on Device A and verify Device B clears BOTH checkbox and stale log
    await Future.delayed(const Duration(milliseconds: 10));
    await storageA.setChoreDone('2026-12-10', 'kitchen', false);
    await storageA.removeChoreLogForDuty('2026-12-10', 'Kitchen Cleaning');
    await storageB.mergeAccommodationJson(storageA.exportAccommodationJson());
    expect(storageB.isChoreDone('2026-12-10', 'kitchen'), isFalse);
    expect(storageB.getChoreLogs().any((l) => l.dutyName == 'Kitchen Cleaning'), isFalse);

    // 3. Accepted swap never gets reverted to 'pending' by a stale remote snapshot
    const pendingSwap = DutySwap(
      id: 'sw1',
      type: 'Kitchen',
      fromMemberId: 'm1',
      toMemberId: 'm2',
      fromMemberName: 'SABITH',
      toMemberName: 'ABEESH',
      dateStr: '2026-12-10',
      status: 'pending',
    );
    await storageB.saveDutySwaps([pendingSwap]);
    await storageA.saveDutySwaps([pendingSwap.copyWith(status: 'accepted')]);
    await storageA.mergeAccommodationJson(storageB.exportAccommodationJson());
    expect(storageA.getDutySwaps().first.status, 'accepted');

    // 4. RotationService day/week indices are deterministic regardless of time-of-day
    final morning = DateTime(2026, 3, 29, 0, 5);
    final night = DateTime(2026, 3, 29, 23, 55);
    expect(RotationService.getDayIndex(morning), RotationService.getDayIndex(night));
    expect(RotationService.getWeekIndex(morning), RotationService.getWeekIndex(night));
  });

  test('Strict monthly purchase boundaries & ongoing-month OOP held until month-end', () {
    final settings = CompanySettings(allowancePerMember: 250.0);
    const ratheesh = Member(
      id: 'm_ratheesh',
      name: 'RATHEESH',
      colorValue: 0xFF8B5CF6,
      offDay: 'Friday',
      bathroomGroup: 1,
      outstandingBalance: 250.0,
    );
    const sabith = Member(
      id: 'm_sabith',
      name: 'SABITH',
      colorValue: 0xFF10B981,
      offDay: 'Friday',
      bathroomGroup: 1,
      outstandingBalance: 0.0,
    );

    final expenses = [
      // November purchase (1-30 Nov) -> AED 600 total -> AED 100 overspend -> AED 50 each
      ExpenseItem(
        id: 'nov1',
        title: 'Nov Groceries',
        amount: 600.0,
        category: 'Grocery',
        date: DateTime(2026, 11, 20),
        monthKey: '2026-11',
        paymentMethod: 'Company Credit Card',
        paidByMemberId: 'company',
        splitMemberIds: const ['m_ratheesh', 'm_sabith'],
      ),
      // December purchases (1-31 Dec) -> AED 150 total (< 500 budget, 0 overspend), Ratheesh paid 50 out-of-pocket
      ExpenseItem(
        id: 'dec1',
        title: 'Dec Supplies',
        amount: 100.0,
        category: 'Grocery',
        date: DateTime(2026, 12, 5),
        // Intentionally wrong stored monthKey to verify calendar-date strictness:
        monthKey: '2026-11',
        paymentMethod: 'Company Credit Card',
        paidByMemberId: 'company',
        splitMemberIds: const ['m_ratheesh', 'm_sabith'],
      ),
      ExpenseItem(
        id: 'dec2',
        title: 'Dec Fresh Produce',
        amount: 50.0,
        category: 'Grocery',
        date: DateTime(2026, 12, 10),
        monthKey: '2026-12',
        paymentMethod: 'Member Cash/Card',
        paidByMemberId: 'm_ratheesh',
        splitMemberIds: const ['m_ratheesh', 'm_sabith'],
      ),
    ];

    // 1. Check strict calendar filtering on November 2026
    final novSummary = SettlementService.calculate(
      targetMonthKey: '2026-11',
      members: [ratheesh, sabith],
      settings: settings,
      expenses: expenses,
      extraBudgets: const [],
      overspendPaymentsByMonth: const {},
      customPaymentsByMonth: const {},
      forwardedBalancesByMonth: const {},
      memberPaymentHistory: const [],
      archivedSettlements: const [],
      openingClearedMemberIds: const {},
      now: DateTime(2026, 12, 10),
    );
    expect(novSummary.totalSpent, closeTo(600.0, 0.01));
    expect(novSummary.totalOverspend, closeTo(100.0, 0.01));
    final rNov = novSummary.memberCalculations.firstWhere((c) => c.member.id == 'm_ratheesh');
    expect(rNov.netAmountToPay, closeTo(300.0, 0.01)); // 250 opening + 50 Nov overspend share

    // 2. Ongoing December (today = Dec 10): Dec 50 out-of-pocket does NOT reduce 300.0 due!
    final decOngoing = SettlementService.calculate(
      targetMonthKey: '2026-12',
      members: [ratheesh, sabith],
      settings: settings,
      expenses: expenses,
      extraBudgets: const [],
      overspendPaymentsByMonth: const {},
      customPaymentsByMonth: const {},
      forwardedBalancesByMonth: const {},
      memberPaymentHistory: const [],
      archivedSettlements: const [],
      openingClearedMemberIds: const {},
      now: DateTime(2026, 12, 10),
    );
    expect(decOngoing.isOngoing, isTrue);
    expect(decOngoing.totalSpent, closeTo(150.0, 0.01));
    final rDecOngoing = decOngoing.memberCalculations.firstWhere((c) => c.member.id == 'm_ratheesh');
    expect(rDecOngoing.outOfPocketPaid, closeTo(50.0, 0.01));
    expect(rDecOngoing.netAmountToPay, closeTo(300.0, 0.01)); // Still 300 due during ongoing Dec!

    // 3. After December ends (Jan 2): NOT paid -> reduces from (old + new) = 300 - 50 = 250!
    final decClosedUnpaid = SettlementService.calculate(
      targetMonthKey: '2026-12',
      members: [ratheesh, sabith],
      settings: settings,
      expenses: expenses,
      extraBudgets: const [],
      overspendPaymentsByMonth: const {},
      customPaymentsByMonth: const {},
      forwardedBalancesByMonth: const {},
      memberPaymentHistory: const [],
      archivedSettlements: const [],
      openingClearedMemberIds: const {},
      now: DateTime(2027, 1, 2),
    );
    expect(decClosedUnpaid.isClosed, isTrue);
    final rDecClosedUnpaid = decClosedUnpaid.memberCalculations.firstWhere((c) => c.member.id == 'm_ratheesh');
    expect(rDecClosedUnpaid.netAmountToPay, closeTo(250.0, 0.01));

    // 4. After December ends (Jan 2): DID pay 300 during Dec -> company owes Ratheesh AED 50!
    final decClosedPaid = SettlementService.calculate(
      targetMonthKey: '2026-12',
      members: [ratheesh, sabith],
      settings: settings,
      expenses: expenses,
      extraBudgets: const [],
      overspendPaymentsByMonth: const {
        '2026-12': {'m_ratheesh': true},
      },
      customPaymentsByMonth: const {},
      forwardedBalancesByMonth: const {},
      memberPaymentHistory: [
        {
          'id': 'p_ratheesh_300',
          'monthKey': '2026-12',
          'memberId': 'm_ratheesh',
          'memberName': 'RATHEESH',
          'type': 'received_from_member',
          'amount': 300.0,
          'date': DateTime(2026, 12, 12).toIso8601String(),
        },
      ],
      archivedSettlements: const [],
      openingClearedMemberIds: const {},
      now: DateTime(2027, 1, 2),
    );
    final rDecClosedPaid = decClosedPaid.memberCalculations.firstWhere((c) => c.member.id == 'm_ratheesh');
    expect(rDecClosedPaid.netAmountToPay, closeTo(-50.0, 0.01));
    expect(rDecClosedPaid.isPaid, isFalse);
  });

  test('Gireesh paying 88.06 in Dec clears BOTH Nov and Dec statements without double-counting', () {
    final settings = CompanySettings(allowancePerMember: 250.0);
    const gireesh = Member(
      id: 'm_gireesh',
      name: 'GIREESH',
      colorValue: 0xFF06B6D4,
      offDay: 'Friday',
      bathroomGroup: 1,
      outstandingBalance: 88.06,
    );
    const ratheesh = Member(
      id: 'm_ratheesh',
      name: 'RATHEESH',
      colorValue: 0xFF8B5CF6,
      offDay: 'Friday',
      bathroomGroup: 1,
      outstandingBalance: 306.46,
    );

    final history = [
      {
        'id': 'p_gireesh_1',
        'monthKey': '2026-12',
        'memberId': 'm_gireesh',
        'memberName': 'GIREESH',
        'type': 'received_from_member',
        'amount': 88.06,
        'date': DateTime(2026, 12, 10).toIso8601String(),
        'note': 'Full settlement',
      },
    ];
    final opMap = {
      '2026-12': {'m_gireesh': true},
    };

    // November statement MUST show Gireesh PAID with clearing entry attached
    final nov = SettlementService.calculate(
      targetMonthKey: '2026-11',
      members: [gireesh, ratheesh],
      settings: settings,
      expenses: const [],
      extraBudgets: const [],
      overspendPaymentsByMonth: opMap,
      customPaymentsByMonth: const {},
      forwardedBalancesByMonth: const {},
      memberPaymentHistory: history,
      archivedSettlements: const [],
      openingClearedMemberIds: const {},
      now: DateTime(2026, 12, 10),
    );
    final gNov = nov.memberCalculations.firstWhere((c) => c.member.id == 'm_gireesh');
    final rNov = nov.memberCalculations.firstWhere((c) => c.member.id == 'm_ratheesh');
    expect(gNov.netAmountToPay, closeTo(0.0, 0.01));
    expect(gNov.isPaid, isTrue);
    expect(gNov.paymentHistory.length, 1);
    expect(gNov.paymentHistory.first['isCrossMonthClearing'], isTrue);
    expect(nov.cyclePaymentHistory.length, 1);
    expect(rNov.netAmountToPay, closeTo(306.46, 0.01));
    expect(rNov.isPaid, isFalse);

    // December ongoing statement ALSO shows Gireesh PAID
    final dec = SettlementService.calculate(
      targetMonthKey: '2026-12',
      members: [gireesh, ratheesh],
      settings: settings,
      expenses: const [],
      extraBudgets: const [],
      overspendPaymentsByMonth: opMap,
      customPaymentsByMonth: const {},
      forwardedBalancesByMonth: const {},
      memberPaymentHistory: history,
      archivedSettlements: const [],
      openingClearedMemberIds: const {},
      now: DateTime(2026, 12, 10),
    );
    final gDec = dec.memberCalculations.firstWhere((c) => c.member.id == 'm_gireesh');
    expect(gDec.netAmountToPay, closeTo(0.0, 0.01));
    expect(gDec.isPaid, isTrue);

    // January 2027 carries 0.00 for Gireesh (no double-counting!)
    final jan = SettlementService.calculate(
      targetMonthKey: '2027-01',
      members: [gireesh, ratheesh],
      settings: settings,
      expenses: const [],
      extraBudgets: const [],
      overspendPaymentsByMonth: opMap,
      customPaymentsByMonth: const {},
      forwardedBalancesByMonth: const {},
      memberPaymentHistory: history,
      archivedSettlements: const [],
      openingClearedMemberIds: const {},
      now: DateTime(2027, 1, 5),
    );
    final gJan = jan.memberCalculations.firstWhere((c) => c.member.id == 'm_gireesh');
    expect(gJan.forwardedBalance, closeTo(0.0, 0.01));
    expect(gJan.netAmountToPay, closeTo(0.0, 0.01));
    expect(gJan.isPaid, isTrue);
  });

  test('Live settlement sync: settles, revokes, payment edits/deletes & archived edits sync cleanly across devices', () async {
    SharedPreferences.setMockInitialValues({});
    final storageA = await StorageService.init();
    const m1 = Member(
      id: 'm1',
      name: 'GIREESH',
      colorValue: 0xFF06B6D4,
      offDay: 'Friday',
      bathroomGroup: 1,
      outstandingBalance: 88.06,
      lastUpdated: '2026-12-09T10:00:00.000Z',
    );
    await storageA.saveMembers([m1]);

    SharedPreferences.setMockInitialValues({});
    final storageB = await StorageService.init();
    await storageB.mergeAccommodationJson(storageA.exportAccommodationJson(), isAuthoritativeRestore: true);

    // 1. Device A settles m1 and archives 2026-11 -> Device B receives live
    await Future.delayed(const Duration(milliseconds: 5));
    await storageA.addMemberPaymentEntry(
      monthKey: '2026-12',
      memberId: 'm1',
      memberName: 'GIREESH',
      type: 'received_from_member',
      amount: 88.06,
      note: 'Full settlement',
    );
    await storageA.saveOverspendPayment('2026-12', 'm1', true);
    await storageA.saveForwardedBalances('2026-12', {'m1': 88.06});
    await storageA.archiveMonthSettlement({
      'monthKey': '2026-11',
      'date': '2026-11-30T23:59:00.000Z',
      'totalBudget': 3600.0,
      'totalSpent': 3000.0,
      'totalOverspend': 0.0,
      'sharePerMember': 0.0,
    });
    await storageA.addExtraBudget(monthKey: '2026-12', amount: 100.0, description: 'Extra');

    await storageB.mergeAccommodationJson(storageA.exportAccommodationJson());
    expect(storageB.getOverspendPayments('2026-12')['m1'], isTrue);
    expect(storageB.getMemberPaymentHistory('2026-12', 'm1').length, 1);
    expect(storageB.getForwardedBalances('2026-12')['m1'], closeTo(88.06, 0.01));
    expect(storageB.getArchivedSettlements().length, 1);
    expect(storageB.getTotalExtraBudget('2026-12'), closeTo(100.0, 0.01));

    // 2. Device A deletes the payment entry -> overspendPayments resets to false & syncs without resurrecting from B!
    await Future.delayed(const Duration(milliseconds: 10));
    final payId = storageA.getMemberPaymentHistory('2026-12', 'm1').first['id'] as String;
    await storageA.deleteMemberPaymentEntry(payId);
    await storageA.saveForwardedBalances('2026-12', {});
    final ebId = storageA.getExtraBudgets('2026-12').first['id'] as String;
    await storageA.deleteExtraBudget(ebId);
    await storageA.deleteArchivedSettlement('2026-11');

    // Stale Device B pushed into Device A must NOT resurrect any of those!
    await storageA.mergeAccommodationJson(storageB.exportAccommodationJson());
    expect(storageA.getOverspendPayments('2026-12')['m1'], isFalse);
    expect(storageA.getMemberPaymentHistory('2026-12', 'm1'), isEmpty);
    expect(storageA.getForwardedBalances('2026-12'), isEmpty);
    expect(storageA.getArchivedSettlements(), isEmpty);
    expect(storageA.getExtraBudgets('2026-12'), isEmpty);

    // Pushing Device A to Device B clears Device B cleanly!
    await storageB.mergeAccommodationJson(storageA.exportAccommodationJson());
    expect(storageB.getOverspendPayments('2026-12')['m1'], isFalse);
    expect(storageB.getMemberPaymentHistory('2026-12', 'm1'), isEmpty);
    expect(storageB.getForwardedBalances('2026-12'), isEmpty);
    expect(storageB.getArchivedSettlements(), isEmpty);
    expect(storageB.getExtraBudgets('2026-12'), isEmpty);
  });

  test('AppUpdateService parses GitHub Releases, compares versions & syncs githubReleaseRepo', () async {
    expect(AppReleaseConfig.normalizeRepoSlug('https://github.com/Sabith/maxwin-104.git/'), 'Sabith/maxwin-104');
    expect(AppReleaseConfig.normalizeRepoSlug('sabith/maxwin-104'), 'sabith/maxwin-104');
    expect(AppReleaseConfig.normalizeRepoSlug('invalid'), '');

    expect(ParsedReleaseVersion.parse('v1.0.6+4')!.isNewerThan('1.0.5', 3), isTrue);
    expect(ParsedReleaseVersion.parse('1.0.5+4')!.isNewerThan('1.0.5', 3), isTrue);
    expect(ParsedReleaseVersion.parse('v1.0.5+3')!.isNewerThan('1.0.5', 3), isFalse);
    expect(ParsedReleaseVersion.parse('v1.0.4+99')!.isNewerThan('1.0.5', 3), isFalse);

    final mockClient = MockClient((req) async {
      expect(req.url.toString(), 'https://api.github.com/repos/sabith/maxwin-104/releases/latest');
      return http.Response(
        jsonEncode({
          'tag_name': 'v9.9.9+99',
          'name': 'MAXWIN 104 v9.9.9',
          'body': 'Faster sync and settlement improvements',
          'html_url': 'https://github.com/sabith/maxwin-104/releases/tag/v9.9.9+99',
          'assets': [
            {
              'name': 'other-debug.apk',
              'size': 90000000,
              'browser_download_url': 'https://github.com/sabith/maxwin-104/releases/download/v9.9.9+99/other.apk',
            },
            {
              'name': 'MAXWIN_Accommodation-release.apk',
              'size': 52428800,
              'browser_download_url':
                  'https://github.com/sabith/maxwin-104/releases/download/v9.9.9+99/MAXWIN_Accommodation-release.apk',
            },
          ],
        }),
        200,
      );
    });

    final res = await AppUpdateService.checkForUpdate(
      repoSlug: 'https://github.com/sabith/maxwin-104',
      client: mockClient,
      updateCache: false,
    );
    expect(res.status, UpdateCheckStatus.updateAvailable);
    expect(res.release!.tagName, 'v9.9.9+99');
    expect(res.release!.apkName, 'MAXWIN_Accommodation-release.apk');
    expect(res.release!.formattedSize, '50.0 MB');

    // Verify githubReleaseRepo syncs across devices cleanly
    SharedPreferences.setMockInitialValues({});
    final storageA = await StorageService.init();
    await storageA.saveSettings(storageA.getSettings().copyWith(githubReleaseRepo: 'sabith/maxwin-104'));

    SharedPreferences.setMockInitialValues({});
    final storageB = await StorageService.init();
    await storageB.mergeAccommodationJson(storageA.exportAccommodationJson());
    expect(storageB.getSettings().githubReleaseRepo, 'sabith/maxwin-104');
  });

  testWidgets('SettingsScreen displays App Updates / APK section & manual check trigger cleanly', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    await storage.saveMembers([
      const Member(id: 'm1', name: 'SABITH (Admin)', role: 'Admin', colorValue: 0xFF10B981),
    ]);
    await storage.setLoggedInMemberId('m1');
    await storage.saveSettings(storage.getSettings().copyWith(githubReleaseRepo: 'sabith/maxwin-104'));

    await tester.pumpWidget(MaterialApp(home: SettingsScreen(storage: storage)));
    await tester.pump(const Duration(milliseconds: 500));

    final scrollable = find.byWidgetPredicate((w) => w is Scrollable && w.axisDirection == AxisDirection.down);
    await tester.scrollUntilVisible(
      find.text('Configure GitHub Repo'),
      200.0,
      scrollable: scrollable.first,
    ).catchError((_) async {
      await tester.scrollUntilVisible(
        find.text('GitHub Repo: sabith/maxwin-104 (Edit)'),
        200.0,
        scrollable: scrollable.first,
      );
    });

    expect(find.text('Check for Updates Now'), findsOneWidget);
    expect(find.text('GitHub Repo: sabith/maxwin-104 (Edit)'), findsOneWidget);
    expect(find.textContaining(AppReleaseConfig.displayVersion), findsWidgets);
  });

  test('Viewer member role is excluded from budget allowance, overspend splits, settlements & all chore rotations', () {
    final settings = CompanySettings(allowancePerMember: 250.0);
    const m1 = Member(
      id: 'm1',
      name: 'SABITH',
      role: 'Admin',
      colorValue: 0xFF10B981,
      offDay: 'Friday',
      bathroomGroup: 1,
      roomNumber: 1,
    );
    const m2 = Member(
      id: 'm2',
      name: 'ABEESH',
      role: 'Member',
      colorValue: 0xFF3B82F6,
      offDay: 'Sunday',
      bathroomGroup: 2,
      roomNumber: 2,
    );
    const viewer = Member(
      id: 'v1',
      name: 'MANAGER_VIEWER',
      role: 'Viewer',
      colorValue: 0xFF8B5CF6,
      offDay: 'Friday',
      bathroomGroup: 1,
      roomNumber: 1,
      outstandingBalance: 100.0,
    );
    expect(viewer.isViewer, isTrue);
    expect(viewer.participatesInDutiesAndFinances, isFalse);

    final members = [m1, m2, viewer];
    final expenses = [
      ExpenseItem(
        id: 'exp1',
        title: 'Monthly Purchase',
        amount: 600.0,
        category: 'Grocery',
        date: DateTime(2026, 12, 12),
        monthKey: '2026-12',
        paymentMethod: 'Company Credit Card',
        paidByMemberId: 'company',
        splitMemberIds: const ['m1', 'm2'],
      ),
    ];

    final summary = SettlementService.calculate(
      targetMonthKey: '2026-12',
      members: members,
      settings: settings,
      expenses: expenses,
      extraBudgets: const [],
      overspendPaymentsByMonth: const {},
      customPaymentsByMonth: const {},
      forwardedBalancesByMonth: const {},
      memberPaymentHistory: const [],
      archivedSettlements: const [],
      openingClearedMemberIds: const {},
      now: DateTime(2026, 12, 12),
    );
    // Budget must be 250 * 2 = 500 (NOT 750), overspend 100 split by 2 = 50/member, viewer omitted
    expect(summary.totalBudget, closeTo(500.0, 0.01));
    expect(summary.totalOverspend, closeTo(100.0, 0.01));
    expect(summary.overspendPerMember, closeTo(50.0, 0.01));
    expect(summary.memberCalculations.map((c) => c.member.id).toList(), ['m1', 'm2']);

    // Across 30 days, Viewer must NEVER be assigned kitchen, laundry, bathroom, or room chores
    for (int d = 1; d <= 30; d++) {
      final date = DateTime(2026, 12, d);
      final duties = RotationService.getDutiesForDate(date, members);
      expect(duties.kitchenMember?.id == 'v1', isFalse);
      expect(duties.laundryMembers.any((m) => m.id == 'v1'), isFalse);
      expect(duties.bathroom1Member?.id == 'v1', isFalse);
      expect(duties.bathroom2Member?.id == 'v1', isFalse);
      expect(duties.room1Member?.id == 'v1', isFalse);
      expect(RotationService.getWeeklyBathroomCleaner(1, date, members)?.id == 'v1', isFalse);
      expect(RotationService.getWeeklyRoomCleaner(1, date, members)?.id == 'v1', isFalse);
    }
  });

  testWidgets('WhatsApp Broadcast sheet lists registered numbers and Expense Description saves & displays in Transactions', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    const m1 = Member(
      id: 'm1',
      name: 'SABITH',
      role: 'Admin',
      colorValue: 0xFF10B981,
      phoneNumber: '+971 50 111 2222',
    );
    const m2 = Member(
      id: 'm2',
      name: 'GIREESH',
      role: 'Member',
      colorValue: 0xFF06B6D4,
      aaniMobile: '0551234567',
    );
    const noPhone = Member(
      id: 'm3',
      name: 'NO_PHONE',
      role: 'Viewer',
      colorValue: 0xFF8B5CF6,
    );
    await storage.saveMembers([m1, m2, noPhone]);
    await storage.setLoggedInMemberId('m1');

    // 1. WhatsAppHelper filters & formats broadcast messages properly
    final reg = WhatsAppHelper.registeredWhatsAppMembers([m1, m2, noPhone]);
    expect(reg.map((m) => m.id).toList(), ['m1', 'm2']);
    final msg = WhatsAppHelper.buildBroadcastMessage(
      rawMessage: 'Flat meeting at 9 PM',
      recipient: m2,
      senderName: 'SABITH',
    );
    expect(msg, contains('Hi GIREESH'));
    expect(msg, contains('Flat meeting at 9 PM'));

    // 2. Open WhatsApp Broadcast sheet cleanly
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ElevatedButton(
                    onPressed: () => WhatsAppHelper.showCustomBroadcastSheet(
                      context: ctx,
                      members: [m1, m2, noPhone],
                      senderName: 'SABITH',
                    ),
                    child: const Text('Open Broadcast'),
                  ),
                  ElevatedButton(
                    onPressed: () => showGlobalExpenseDialog(
                      context: ctx,
                      storage: storage,
                    ),
                    child: const Text('Open Add Expense'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Broadcast'));
    await tester.pumpAndSettle();
    expect(find.text('WhatsApp Broadcast (All Members)'), findsOneWidget);
    expect(find.textContaining('2 registered WhatsApp number(s)'), findsOneWidget);
    expect(find.text('Send to All at Once (WhatsApp Group / List)'), findsOneWidget);
    expect(find.text('Copy 2 Numbers'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(find.text('WhatsApp Broadcast (All Members)'), findsNothing);

    // 3. Open Add Expense dialog, enter Amount, Title, and Description, then save & verify in Transactions
    await tester.tap(find.text('Open Add Expense'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Description'));
    expect(find.text('Description'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, '0.00'), '45.00');
    await tester.enterText(
      find.widgetWithText(TextField, 'e.g. Nesto, Gas Refill, WiFi'),
      'Nesto',
    );
    await tester.enterText(
      find.widgetWithText(TextField, 'Add expense description, purpose, or remarks...'),
      'Monthly water bottles and detergent',
    );

    await tester.drag(find.byType(SingleChildScrollView).last, const Offset(0, -300));
    await tester.pumpAndSettle();
    final saveFinder = find.text('Save Expense');
    await tester.ensureVisible(saveFinder);
    await tester.pumpAndSettle();
    await tester.tap(saveFinder);
    await tester.pumpAndSettle();

    final savedExpenses = storage.getExpenses();
    expect(savedExpenses.length, 1);
    expect(savedExpenses.first.notes, 'Monthly water bottles and detergent');

    // Verify description displays in FinancesScreen Transactions tab
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: FinancesScreen(storage: storage)));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.text('Transactions'));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Monthly water bottles and detergent'), findsOneWidget);
  });

  testWidgets('Dashboard shows Pending App Update banner when newer release is ready without narrow-screen overflow', (WidgetTester tester) async {
    addTearDown(AppUpdateService.clearCachedUpdate);
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    await storage.saveMembers([
      const Member(id: 'm1', name: 'SABITH', role: 'Admin', colorValue: 0xFF10B981),
    ]);
    await storage.setLoggedInMemberId('m1');

    AppUpdateService.setPendingUpdateForTest(
      const GithubReleaseInfo(
        tagName: 'v1.0.8+6',
        releaseName: 'MAXWIN 104 v1.0.8',
        releaseNotes: 'Includes dashboard pending update banner.',
        apkUrl: 'https://github.com/PlayNationX/maxwin-104/releases/download/v1.0.8+6/MAXWIN_Accommodation.apk',
        apkName: 'MAXWIN_Accommodation.apk',
        apkSizeBytes: 50331648,
        htmlUrl: 'https://github.com/PlayNationX/maxwin-104/releases/tag/v1.0.8+6',
      ),
    );

    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final List<String> overflowErrors = [];
    final origOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      final msg = details.exceptionAsString();
      if (msg.contains('overflowed') || msg.contains('RenderFlex')) {
        overflowErrors.add(msg);
      } else {
        origOnError?.call(details);
      }
    };
    addTearDown(() => FlutterError.onError = origOnError);

    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(1.25)),
        child: MaterialApp(
          home: DashboardScreen(
            storage: storage,
            onNavigateToTab: (_, {int? subTabIndex}) {},
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    expect(overflowErrors, isEmpty);
    expect(find.text('App Update Available: v1.0.8+6'), findsOneWidget);
    expect(find.text('Update'), findsOneWidget);

    await tester.tap(find.text('Update'));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Update Available!'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('Topbar Accommodation Notices includes WhatsApp Broadcast All Members and per-notice broadcast', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    await storage.saveMembers([
      const Member(id: 'm1', name: 'SABITH', role: 'Admin', colorValue: 0xFF10B981, phoneNumber: '+971501112233'),
      const Member(id: 'm2', name: 'ASLAM', role: 'Member', colorValue: 0xFF3B82F6, phoneNumber: '+971504445566'),
    ]);
    await storage.setLoggedInMemberId('m1');
    await storage.saveStickyNotes([
      StickyNote(
        id: 'n1',
        text: 'Kitchen deep clean tonight at 9 PM',
        createdAt: DateTime(2026, 12, 12, 10, 0),
        isHighPriority: true,
        authorMemberId: 'm1',
      ),
    ]);

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          storage: storage,
          onNavigateToTab: (_, {int? subTabIndex}) {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));

    await tester.tap(find.byTooltip('Accommodation Notices'));
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('WhatsApp Broadcast All Members'), findsOneWidget);
    final broadcastNoteFinder = find.byTooltip('Broadcast via WhatsApp');
    expect(broadcastNoteFinder, findsOneWidget);
    await tester.ensureVisible(broadcastNoteFinder);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(broadcastNoteFinder);
    await tester.pump(const Duration(milliseconds: 500));

    expect(find.text('WhatsApp Broadcast (All Members)'), findsOneWidget);
    expect(find.text('Send to All at Once (WhatsApp Group / List)'), findsOneWidget);
    expect(find.text('Kitchen deep clean tonight at 9 PM'), findsWidgets);
  });

  testWidgets('Non-admin member can change own PIN and photo options, synced to Manage Accommodation Members', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    await storage.saveMembers([
      const Member(id: 'm1', name: 'SABITH', role: 'Admin', pin: '1111', colorValue: 0xFF10B981),
      const Member(id: 'm2', name: 'ASLAM', role: 'Member', pin: '2222', colorValue: 0xFF3B82F6),
    ]);
    await storage.setLoggedInMemberId('m2');

    await tester.binding.setSurfaceSize(const Size(320, 640));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final List<String> overflowErrors = [];
    final origOnError = FlutterError.onError;
    FlutterError.onError = (FlutterErrorDetails details) {
      final msg = details.exceptionAsString();
      if (msg.contains('overflowed') || msg.contains('RenderFlex')) {
        overflowErrors.add(msg);
      } else {
        origOnError?.call(details);
      }
    };

    // 1. SettingsScreen Profile Header shows Change Photo & Change PIN for non-admin
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(320, 640), textScaler: TextScaler.linear(1.25)),
        child: MaterialApp(home: SettingsScreen(storage: storage)),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    FlutterError.onError = origOnError;

    expect(overflowErrors, isEmpty);
    expect(find.text('Change Photo'), findsOneWidget);
    expect(find.text('Change PIN'), findsOneWidget);

    await tester.tap(find.text('Change PIN'));
    await tester.pump(const Duration(milliseconds: 400));

    expect(find.text('Change PIN (ASLAM)'), findsOneWidget);
    await tester.enterText(find.widgetWithText(TextField, 'Current 4-Digit PIN'), '2222');
    await tester.enterText(find.widgetWithText(TextField, 'New 4-Digit PIN'), '9876');
    await tester.enterText(find.widgetWithText(TextField, 'Confirm New 4-Digit PIN'), '9876');
    await tester.tap(find.text('Save PIN'));
    await tester.pump(const Duration(milliseconds: 500));

    final updatedAslam = storage.getMembers().firstWhere((m) => m.id == 'm2');
    expect(updatedAslam.pin, '9876');

    // 2. Non-admin MembersScreen shows Change PIN + Photo on own card & hides Admin PIN
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: MembersScreen(storage: storage)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('PIN: 9876'), findsOneWidget);
    expect(find.textContaining('PIN: 1111'), findsNothing);
    expect(find.textContaining('PIN: ••••'), findsOneWidget);

    // 3. Admin opening Manage Accommodation Members sees ASLAM's updated PIN 9876
    await storage.setLoggedInMemberId('m1');
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: MembersScreen(storage: storage)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('PIN: 9876'), findsOneWidget);
    expect(find.textContaining('PIN: 1111'), findsOneWidget);
  });

  testWidgets('Weekly bathroom & room cleaning DONE badge persists across Mon-Sun until Sunday 12:00 AM', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();

    // Unit verify: Ticked on Friday 2026-12-11 stays Done on Sat 12 & Sun 23:59, resets Mon 00:00 (Dec 14)
    final friday = DateTime(2026, 12, 11);
    final saturday = DateTime(2026, 12, 12);
    final sundayLate = DateTime(2026, 12, 13, 23, 59);
    final mondayMidnight = DateTime(2026, 12, 14, 0, 0);

    await storage.setWeeklyChoreDoneForWeek(friday, 'bath1', true);
    await storage.setWeeklyChoreDoneForWeek(friday, 'room2', true);

    expect(storage.isWeeklyChoreDoneForWeek(friday, 'bath1'), isTrue);
    expect(storage.isWeeklyChoreDoneForWeek(saturday, 'bath1'), isTrue);
    expect(storage.isWeeklyChoreDoneForWeek(sundayLate, 'bath1'), isTrue);
    expect(storage.isWeeklyChoreDoneForWeek(mondayMidnight, 'bath1'), isFalse);
    expect(storage.isWeeklyChoreDoneForWeek(saturday, 'room2'), isTrue);
    expect(storage.isWeeklyChoreDoneForWeek(mondayMidnight, 'room2'), isFalse);

    // Un-ticking on Saturday clears the Friday flag cleanly
    await storage.setWeeklyChoreDoneForWeek(saturday, 'bath1', false);
    expect(storage.isWeeklyChoreDoneForWeek(saturday, 'bath1'), isFalse);
    expect(storage.isWeeklyChoreDoneForWeek(friday, 'bath1'), isFalse);

    // Widget verify: Mark current Mon-Sun week bath1 & room1 Done on Monday -> Dashboard & Chores show DONE badge
    final now = DateTime.now();
    final weekMonday = DateTime(now.year, now.month, now.day).subtract(Duration(days: now.weekday - 1));
    await storage.saveMembers([
      const Member(id: 'm1', name: 'SABITH', role: 'Admin', colorValue: 0xFF10B981, bathroomGroup: 1, roomNumber: 1, offDay: 'Friday'),
      const Member(id: 'm2', name: 'ASLAM', role: 'Member', colorValue: 0xFF3B82F6, bathroomGroup: 2, roomNumber: 2, offDay: 'Sunday'),
    ]);
    await storage.setLoggedInMemberId('m1');
    await storage.setWeeklyChoreDoneForWeek(weekMonday, 'bath1', true);
    await storage.setWeeklyChoreDoneForWeek(weekMonday, 'room1', true);

    await tester.pumpWidget(
      MaterialApp(
        home: DashboardScreen(
          storage: storage,
          onNavigateToTab: (_, {int? subTabIndex}) {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('DONE'), findsWidgets);

    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: TasksScreen(storage: storage)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('DONE'), findsWidgets);

    await tester.tap(find.text('Bathrooms & Rooms'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('THIS WEEK'), findsWidgets);
    expect(find.text('DONE'), findsWidgets);
  });

  testWidgets('Gas cylinder lifespan settings range from 10 to 20 days without Day-0 false warning', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    await storage.saveMembers([
      const Member(id: 'm1', name: 'SABITH', role: 'Admin', colorValue: 0xFF10B981),
    ]);
    await storage.setLoggedInMemberId('m1');

    // Clamp & persist 10..20 range cleanly
    await storage.setGasLifespanDays(12);
    expect(storage.getGasLifespanDays(), 12);
    expect(storage.getSettings().gasAlertDaysThreshold, 12);

    await storage.setGasLifespanDays(8);
    expect(storage.getGasLifespanDays(), 10);
    await storage.setGasLifespanDays(30);
    expect(storage.getGasLifespanDays(), 20);

    // Verify SettingsScreen Gas Cylinder Lifespan slider uses 10..20 bounds
    await storage.setGasLifespanDays(15);
    await tester.pumpWidget(MaterialApp(home: SettingsScreen(storage: storage)));
    await tester.pump(const Duration(milliseconds: 400));

    final gasTile = find.text('Gas Cylinder Lifespan');
    await tester.scrollUntilVisible(
      gasTile,
      300.0,
      scrollable: find.byType(Scrollable).first,
    );
    expect(gasTile, findsOneWidget);
    await tester.tap(gasTile);
    await tester.pump(const Duration(milliseconds: 400));

    final sliderFinder = find.byWidgetPredicate((w) => w is Slider && w.min == 10.0 && w.max == 20.0);
    expect(sliderFinder, findsOneWidget);

    // Even with a 10-day cylinder bought today (10 days remaining), UrgentReminderService does NOT warn prematurely on Day 0
    await storage.setGasLifespanDays(10);
    final now = DateTime.now();
    await storage.saveExpenses([
      ExpenseItem(
        id: 'gas1',
        title: 'Gas Cylinder Refill',
        amount: 55.0,
        category: 'Cooking Gas',
        date: DateTime(now.year, now.month, now.day),
        monthKey: SettlementService.monthKeyForDate(now),
        paymentMethod: 'Company Credit Card',
        paidByMemberId: 'company',
        splitMemberIds: const ['m1'],
      ),
    ]);
    final alerts = UrgentReminderService.evaluateAlerts(storage, nowOverride: now);
    expect(alerts.where((a) => a.actionType == 'gas'), isEmpty);
  });

  testWidgets('Vacation past-date selection & day-based pro-rata mess extra payment calculation', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();

    // 1. Unit verify: Dec 2026 (31 days), ASLAM left on Dec 21 -> 20 active mess days!
    const sabith = Member(id: 'm1', name: 'SABITH', role: 'Admin', colorValue: 0xFF10B981);
    const aslam = Member(id: 'm2', name: 'ASLAM', role: 'Member', colorValue: 0xFF3B82F6);
    await storage.saveMembers([sabith, aslam]);
    await storage.setLoggedInMemberId('m1');

    // Mark ASLAM on vacation with past date 2026-12-21
    await storage.setMemberVacation('m2', true, vacationDate: DateTime(2026, 12, 21));
    final membersAfterVac = storage.getMembers();
    final updatedAslam = membersAfterVac.firstWhere((m) => m.id == 'm2');
    expect(updatedAslam.isOnVacation, isTrue);
    expect(updatedAslam.vacationStartDate, '2026-12-21');
    expect(SettlementService.activeMessDaysInMonth(updatedAslam, '2026-12'), 20);
    expect(SettlementService.activeMessDaysInMonth(sabith, '2026-12'), 31);

    // Budget = 250 * 2 = 500, Total Spent = 910 => Overspend = 410 across 31 + 20 = 51 member-days
    const settings = CompanySettings(allowancePerMember: 250.0);
    final expenses = [
      ExpenseItem(
        id: 'e1',
        title: 'Dec Groceries',
        amount: 910.0,
        category: 'Grocery',
        date: DateTime(2026, 12, 15),
        monthKey: '2026-12',
        paymentMethod: 'Company Credit Card',
        paidByMemberId: 'company',
        splitMemberIds: const ['m1', 'm2'],
      ),
    ];

    final decSummary = SettlementService.calculate(
      targetMonthKey: '2026-12',
      members: membersAfterVac,
      settings: settings,
      expenses: expenses,
      extraBudgets: const [],
      overspendPaymentsByMonth: const {},
      customPaymentsByMonth: const {},
      forwardedBalancesByMonth: const {},
      memberPaymentHistory: const [],
      archivedSettlements: const [],
      openingClearedMemberIds: const {},
      now: DateTime(2026, 12, 30),
    );

    final sabithCalc = decSummary.memberCalculations.firstWhere((c) => c.member.id == 'm1');
    final aslamCalc = decSummary.memberCalculations.firstWhere((c) => c.member.id == 'm2');
    expect(sabithCalc.activeDays, 31);
    expect(aslamCalc.activeDays, 20);
    expect(aslamCalc.overspendShare, closeTo(410.0 * 20 / 51, 0.02));
    expect(sabithCalc.overspendShare, closeTo(410.0 * 31 / 51, 0.02));
    expect(sabithCalc.overspendShare + aslamCalc.overspendShare, closeTo(410.0, 0.02));

    // When ASLAM returns on Jan 10, 2027, Dec 2026 STILL retains 20/31 days and Jan 2027 has 22/31 days!
    await storage.setMemberVacation('m2', false, vacationDate: DateTime(2027, 1, 10));
    final returnedAslam = storage.getMembers().firstWhere((m) => m.id == 'm2');
    expect(returnedAslam.isOnVacation, isFalse);
    expect(SettlementService.activeMessDaysInMonth(returnedAslam, '2026-12'), 20);
    expect(SettlementService.activeMessDaysInMonth(returnedAslam, '2027-01'), 22);

    // 2. Widget verify: MemberVacationDialog shows Yesterday/Pick Past Date and returns selected date
    DateTime? pickedVacDate;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (ctx) => Center(
              child: ElevatedButton(
                onPressed: () async {
                  pickedVacDate = await MemberVacationDialog.showStartDateDialog(
                    ctx,
                    member: sabith,
                    initialDate: DateTime(2026, 12, 21),
                  );
                },
                child: const Text('Open Vac Picker'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open Vac Picker'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Pick Past Date'), findsOneWidget);
    expect(find.textContaining('20 / 31 days'), findsOneWidget);
    await tester.tap(find.text('Set Vacation'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(pickedVacDate, DateTime(2026, 12, 21));

    // 3. Widget verify: FinancesScreen Settlement tab displays pro-rata badge for single ongoing-month vacation
    await storage.saveMembers([sabith, aslam]);
    final curNow = DateTime.now();
    final curMonthKey = SettlementService.monthKeyForDate(curNow);
    final curDaysInMonth = SettlementService.daysInMonthKey(curMonthKey);
    await storage.setMemberVacation('m2', true, vacationDate: DateTime(curNow.year, curNow.month, 21));
    await storage.saveSettings(settings);
    await storage.saveExpenses([
      ExpenseItem(
        id: 'e_cur',
        title: 'Current Month Groceries',
        amount: 910.0,
        category: 'Grocery',
        date: DateTime(curNow.year, curNow.month, 10),
        monthKey: curMonthKey,
        paymentMethod: 'Company Credit Card',
        paidByMemberId: 'company',
        splitMemberIds: const ['m1', 'm2'],
      ),
    ]);
    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: FinancesScreen(storage: storage)));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('Settlement'));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('🏖️ 20/${curDaysInMonth}d'), findsOneWidget);
    expect(find.textContaining('(20/$curDaysInMonth days)'), findsOneWidget);
  });

  testWidgets('Vacation keeps ongoing month budget same, reduces next month until rejoin, and logs rejoining date', (WidgetTester tester) async {
    SharedPreferences.setMockInitialValues({});
    final storage = await StorageService.init();
    const sabith = Member(id: 'm1', name: 'SABITH', role: 'Admin', colorValue: 0xFF10B981);
    const aslam = Member(id: 'm2', name: 'ASLAM', role: 'Member', colorValue: 0xFF3B82F6);
    await storage.saveMembers([sabith, aslam]);
    await storage.setLoggedInMemberId('m1');
    const settings = CompanySettings(allowancePerMember: 250.0);
    await storage.saveSettings(settings);

    // 1. ASLAM goes on vacation on Dec 21, 2026
    await storage.setMemberVacation('m2', true, vacationDate: DateTime(2026, 12, 21));
    final membersAway = storage.getMembers();

    // Ongoing month (Dec 2026): budget stays FULL (250 * 2 = 500)
    expect(SettlementService.budgetMemberCountForMonth(membersAway, '2026-12'), 2);
    final decSummary = SettlementService.calculate(
      targetMonthKey: '2026-12',
      members: membersAway,
      settings: settings,
      expenses: const [],
      extraBudgets: const [],
      overspendPaymentsByMonth: const {},
      customPaymentsByMonth: const {},
      forwardedBalancesByMonth: const {},
      memberPaymentHistory: const [],
      archivedSettlements: const [],
      openingClearedMemberIds: const {},
      now: DateTime(2026, 12, 28),
    );
    expect(decSummary.totalBudget, closeTo(500.0, 0.01));

    // Next month (Jan 2027) while still away: budget REDUCED by ASLAM's allowance (250 * 1 = 250)
    expect(SettlementService.budgetMemberCountForMonth(membersAway, '2027-01'), 1);
    final janSummaryAway = SettlementService.calculate(
      targetMonthKey: '2027-01',
      members: membersAway,
      settings: settings,
      expenses: const [],
      extraBudgets: const [],
      overspendPaymentsByMonth: const {},
      customPaymentsByMonth: const {},
      forwardedBalancesByMonth: const {},
      memberPaymentHistory: const [],
      archivedSettlements: const [],
      openingClearedMemberIds: const {},
      now: DateTime(2027, 1, 15),
    );
    expect(janSummaryAway.totalBudget, closeTo(250.0, 0.01));

    // Feb 2027 while STILL away: remains reduced (250 * 1 = 250)
    expect(SettlementService.budgetMemberCountForMonth(membersAway, '2027-02'), 1);

    // 2. ASLAM comes back on Feb 5, 2027 -> Rejoining Date logged & Feb budget restored
    await storage.setMemberVacation('m2', false, vacationDate: DateTime(2027, 2, 5));
    final membersReturned = storage.getMembers();
    final returnedAslam = membersReturned.firstWhere((m) => m.id == 'm2');
    expect(returnedAslam.isOnVacation, isFalse);
    expect(returnedAslam.vacationEndDate, '2027-02-05');
    expect(returnedAslam.vacationHistory.any((h) => h['start'] == '2026-12-21' && h['end'] == '2027-02-05'), isTrue);

    // Jan 2027 stays reduced (250), Feb 2027 restores to full (500)
    expect(SettlementService.budgetMemberCountForMonth(membersReturned, '2027-01'), 1);
    expect(SettlementService.budgetMemberCountForMonth(membersReturned, '2027-02'), 2);

    // 3. UI verify: MembersScreen shows Rejoined badge and SettingsScreen Vacation Manager logs the rejoining entry
    await tester.pumpWidget(MaterialApp(home: MembersScreen(storage: storage)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('✈️ Rejoined: 2027-02-05'), findsOneWidget);

    await tester.pumpWidget(MaterialApp(key: UniqueKey(), home: SettingsScreen(storage: storage)));
    await tester.pump(const Duration(milliseconds: 400));
    final vacHeader = find.text('Vacation Mode Manager');
    await tester.scrollUntilVisible(vacHeader, 300.0, scrollable: find.byType(Scrollable).first);
    await tester.tap(vacHeader);
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('Vacation & Rejoining Log'), findsOneWidget);
    expect(find.textContaining('ASLAM: Left 2026-12-21 → Rejoined 2027-02-05'), findsOneWidget);
  });
}
