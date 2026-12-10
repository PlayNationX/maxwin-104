import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'services/storage_service.dart';
import 'services/cloud_sync_service.dart';
import 'theme/app_theme.dart';
import 'screens/app_opening_screen.dart';

final ValueNotifier<ThemeMode> themeNotifier = ValueNotifier<ThemeMode>(ThemeMode.light);

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(
    const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.dark,
      systemNavigationBarColor: Colors.white,
      systemNavigationBarIconBrightness: Brightness.dark,
    ),
  );

  final storage = await StorageService.init();

  // Initialize live real-time cloud sync immediately at startup across all devices
  CloudSyncService().init(storage);

  final savedTheme = storage.getThemeModeString();
  themeNotifier.value = savedTheme == 'dark' ? ThemeMode.dark : ThemeMode.light;
  AppTheme.setAccentPalette(storage.getSettings().accentPalette);

  runApp(HomsyApp(storage: storage));
}

class HomsyApp extends StatelessWidget {
  final StorageService storage;

  const HomsyApp({super.key, required this.storage});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeNotifier,
      builder: (context, currentThemeMode, _) {
        return MaterialApp(
          title: 'MAXWIN 104',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: currentThemeMode,
          home: AppOpeningScreen(storage: storage),
        );
      },
    );
  }
}
