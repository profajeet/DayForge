import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/router/app_router.dart';
import 'services/notification/notification_service.dart';
import 'services/python_bridge/python_bridge.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Only initialize the plugin synchronously; permissions + scheduling
  // happen after the first frame so the splash clears immediately.
  await NotificationService.initialize();
  runApp(const ProviderScope(child: MyTrackerApp()));
  // Defer permission request and alarm scheduling to avoid blocking startup
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await NotificationService.requestPermissions();
    await NotificationService.scheduleMorningJournalReminder();
    await NotificationService.scheduleEveningJournalReminder();
  });
}

class MyTrackerApp extends ConsumerWidget {
  const MyTrackerApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(appThemeModeProvider);

    // Eagerly initialize the Python bridge and DB
    ref.watch(pythonBridgeProvider);

    return MaterialApp.router(
      title: 'DayForge',
      theme: AppTheme.light(),
      darkTheme: AppTheme.dark(),
      themeMode: themeMode,
      routerConfig: router,
      debugShowCheckedModeBanner: false,
    );
  }
}
