import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../services/storage_service.dart';
import '../services/cloud_sync_service.dart';
import '../services/app_update_service.dart';
import '../widgets/app_update_dialog.dart';
import '../theme/app_theme.dart';
import 'dashboard_screen.dart';
import 'shopping_screen.dart';
import 'tasks_screen.dart';
import 'finances_screen.dart';
import 'settings_screen.dart';
import 'whiteboard_screen.dart';

class MainNavigationScreen extends StatefulWidget {
  final StorageService storage;
  final int initialIndex;

  const MainNavigationScreen({
    super.key,
    required this.storage,
    this.initialIndex = 0,
  });

  @override
  State<MainNavigationScreen> createState() => _MainNavigationScreenState();
}

class _MainNavigationScreenState extends State<MainNavigationScreen> with WidgetsBindingObserver {
  late int _currentIndex;
  DateTime? _lastBackPressTime;
  Timer? _startupUpdateTimer;
  bool _isUpdateDialogOpen = false;
  final GlobalKey<ShoppingScreenState> _shoppingKey = GlobalKey<ShoppingScreenState>();
  final GlobalKey<TasksScreenState> _tasksKey = GlobalKey<TasksScreenState>();
  final GlobalKey<FinancesScreenState> _financesKey = GlobalKey<FinancesScreenState>();

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    WidgetsBinding.instance.addObserver(this);
    // Initialize live multi-device background cloud sync
    WidgetsBinding.instance.addPostFrameCallback((_) {
      CloudSyncService().init(widget.storage);
      _scheduleStartupUpdateCheck();
    });
  }

  Future<void> _maybePromptUpdate(UpdateCheckResult? res, String repo) async {
    if (!mounted || _isUpdateDialogOpen) return;
    if (res != null &&
        res.status == UpdateCheckStatus.updateAvailable &&
        res.release != null &&
        AppUpdateService.shouldAutoPromptRelease(res.release!)) {
      _isUpdateDialogOpen = true;
      try {
        await showAppUpdateDialog(
          context,
          release: res.release!,
          updateAvailable: true,
          repoSlug: repo,
        );
      } finally {
        _isUpdateDialogOpen = false;
      }
    }
  }

  void _scheduleStartupUpdateCheck() {
    if (!AppUpdateService.isAndroidPlatform) return;
    _startupUpdateTimer?.cancel();
    _startupUpdateTimer = Timer(const Duration(seconds: 3), () async {
      if (!mounted) return;
      final repo = widget.storage.getSettings().githubReleaseRepo;
      final res = await AppUpdateService.checkForUpdate(repoSlug: repo);
      await _maybePromptUpdate(res, repo);
    });
  }

  @override
  void dispose() {
    _startupUpdateTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      // Sync immediately when returning to the app
      CloudSyncService().syncNow(widget.storage);
      final repo = widget.storage.getSettings().githubReleaseRepo;
      AppUpdateService.checkQuietlyIfStale(repo).then((_) {
        _maybePromptUpdate(AppUpdateService.latestUpdateNotifier.value, repo);
      });
    }
  }

  void _navigateToTab(int index, {int? subTabIndex}) {
    // Sync live when navigating between screens so latest updates from flatmates appear
    CloudSyncService().syncNow(widget.storage);

    if (index == 4) {
      // Bulletin Board / Noticeboard
      Navigator.push(
        context,
        MaterialPageRoute(builder: (context) => WhiteboardScreen(storage: widget.storage)),
      );
    } else {
      if (index == 1 || _currentIndex != index) {
        _shoppingKey.currentState?.resetToToBuy();
      }
      if (index == 2 || _currentIndex != index) {
        _tasksKey.currentState?.resetToFirstTab();
      }
      if (index == 3) {
        if (subTabIndex != null) {
          _financesKey.currentState?.switchToTab(subTabIndex);
        } else if (_currentIndex != index) {
          _financesKey.currentState?.resetToFirstTab();
        }
      }
      setState(() => _currentIndex = index);
    }
  }

  Future<void> _handleBackPress() async {
    // If not on Dashboard, navigate back to Dashboard first
    if (_currentIndex != 0) {
      setState(() => _currentIndex = 0);
      return;
    }

    // Double press back within 2 seconds to exit immediately
    final now = DateTime.now();
    if (_lastBackPressTime != null && now.difference(_lastBackPressTime!) <= const Duration(seconds: 2)) {
      SystemNavigator.pop();
      return;
    }
    _lastBackPressTime = now;

    // Show a high-visibility, centered Exit Confirmation Dialogue Box
    final shouldExit = await showDialog<bool>(
      context: context,
      barrierDismissible: true,
      builder: (dCtx) {
        final isDark = AppTheme.isDark(dCtx);
        return AlertDialog(
          backgroundColor: isDark ? const Color(0xFF1B1A22) : Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder),
          ),
          title: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: AppTheme.brightRed.withOpacity(0.15),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.exit_to_app_rounded, color: AppTheme.brightRed, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Exit MAXWIN 104?',
                  style: TextStyle(
                    fontFamily: 'Poppins',
                    fontWeight: FontWeight.bold,
                    fontSize: 17,
                    color: isDark ? AppTheme.crispWhite : AppTheme.lightTextDark,
                  ),
                ),
              ),
            ],
          ),
          content: Text(
            'Are you sure you want to close the accommodation app? Press back again or tap Exit.',
            style: TextStyle(
              fontFamily: 'Inter',
              fontSize: 13,
              color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dCtx, false),
              child: Text(
                'Cancel',
                style: TextStyle(
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w600,
                  color: isDark ? AppTheme.mutedSlate : AppTheme.lightTextMuted,
                ),
              ),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AppTheme.brightRed,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              ),
              onPressed: () => Navigator.pop(dCtx, true),
              child: const Text(
                'Exit App',
                style: TextStyle(fontFamily: 'Inter', fontWeight: FontWeight.bold),
              ),
            ),
          ],
        );
      },
    );

    if (shouldExit == true) {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = AppTheme.isDark(context);

    final List<Widget> pages = [
      DashboardScreen(
        storage: widget.storage,
        onNavigateToTab: _navigateToTab,
      ),
      ShoppingScreen(key: _shoppingKey, storage: widget.storage),
      TasksScreen(key: _tasksKey, storage: widget.storage),
      FinancesScreen(key: _financesKey, storage: widget.storage),
      SettingsScreen(storage: widget.storage),
    ];

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackPress();
      },
      child: Scaffold(
        backgroundColor: AppTheme.bg(context),
        body: IndexedStack(
          index: _currentIndex,
          children: pages,
        ),
        bottomNavigationBar: SafeArea(
          top: false,
          child: Container(
            decoration: BoxDecoration(
              color: isDark ? AppTheme.charcoalSurface : Colors.white,
              border: Border(
                top: BorderSide(
                  color: isDark ? AppTheme.faintBorder : AppTheme.lightBorder,
                  width: 1,
                ),
              ),
            ),
            child: NavigationBarTheme(
              data: NavigationBarThemeData(
                indicatorColor: _currentIndex == 1
                    ? AppTheme.brightGreen.withOpacity(0.22)
                    : (_currentIndex == 2
                        ? AppTheme.brightOrange.withOpacity(0.22)
                        : (_currentIndex == 3
                            ? AppTheme.brightRed.withOpacity(0.22)
                            : (_currentIndex == 4
                                ? AppTheme.brightCyan.withOpacity(0.25)
                                : AppTheme.electricPurple.withOpacity(0.20)))),
                labelTextStyle: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    Color activeColor = AppTheme.electricPurple;
                    if (_currentIndex == 1) activeColor = AppTheme.brightGreen;
                    if (_currentIndex == 2) activeColor = AppTheme.brightOrange;
                    if (_currentIndex == 3) activeColor = AppTheme.brightRed;
                    if (_currentIndex == 4) activeColor = AppTheme.brightCyan;
                    return TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: activeColor,
                    );
                  }
                  return TextStyle(
                    fontFamily: 'Inter',
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: isDark ? AppTheme.mutedSlate : const Color(0xFF64748B),
                  );
                }),
                iconTheme: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.selected)) {
                    Color activeColor = AppTheme.electricPurple;
                    if (_currentIndex == 1) activeColor = AppTheme.brightGreen;
                    if (_currentIndex == 2) activeColor = AppTheme.brightOrange;
                    if (_currentIndex == 3) activeColor = AppTheme.brightRed;
                    if (_currentIndex == 4) activeColor = AppTheme.brightCyan;
                    return IconThemeData(
                      color: activeColor,
                      size: 23,
                    );
                  }
                  return IconThemeData(
                    color: isDark ? AppTheme.mutedSlate : const Color(0xFF64748B),
                    size: 22,
                  );
                }),
              ),
              child: NavigationBar(
                selectedIndex: _currentIndex,
                onDestinationSelected: (index) {
                  if (index == 1 || _currentIndex != index) {
                    _shoppingKey.currentState?.resetToToBuy();
                  }
                  if (index == 2 || _currentIndex != index) {
                    _tasksKey.currentState?.resetToFirstTab();
                  }
                  if (index == 3 || _currentIndex != index) {
                    _financesKey.currentState?.resetToFirstTab();
                  }
                  setState(() => _currentIndex = index);
                },
                backgroundColor: isDark ? AppTheme.charcoalSurface : Colors.white,
                elevation: 0,
                height: 64,
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.dashboard_outlined),
                    selectedIcon: Icon(Icons.dashboard_rounded),
                    label: 'Dashboard',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.shopping_bag_outlined),
                    selectedIcon: Icon(Icons.shopping_bag_rounded, color: AppTheme.brightGreen),
                    label: 'Shopping',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.cleaning_services_outlined),
                    selectedIcon: Icon(Icons.cleaning_services_rounded, color: AppTheme.brightOrange),
                    label: 'Chores',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.account_balance_wallet_outlined),
                    selectedIcon: Icon(Icons.account_balance_wallet_rounded, color: AppTheme.brightRed),
                    label: 'Finances',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings_rounded, color: AppTheme.brightCyan),
                    label: 'Settings',
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
