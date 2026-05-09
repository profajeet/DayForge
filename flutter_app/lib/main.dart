import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'core/router/app_router.dart';
import 'features/lock/app_lock_screen.dart';
import 'services/app_lock/app_lock_provider.dart';
import 'services/notification/notification_boot_provider.dart';
import 'services/notification/notification_service.dart';
import 'services/python_bridge/python_bridge.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  String? timeZoneName;
  try {
    final tzInfo = await FlutterTimezone.getLocalTimezone();
    timeZoneName = tzInfo.identifier;
  } catch (_) {}

  await NotificationService.initialize(timeZoneName: timeZoneName);

  // Load lock preference synchronously so the app starts locked if needed.
  final prefs = await SharedPreferences.getInstance();
  final lockOnStart = prefs.getBool('app_lock_enabled') ?? false;

  runApp(ProviderScope(
    overrides: [
      startupLockEnabledProvider.overrideWithValue(lockOnStart),
    ],
    child: const MyTrackerApp(),
  ));

  WidgetsBinding.instance.addPostFrameCallback((_) async {
    await NotificationService.requestPermissions();
    await NotificationService.scheduleMorningJournalReminder();
    await NotificationService.scheduleEveningJournalReminder();
  });
}

class MyTrackerApp extends ConsumerStatefulWidget {
  const MyTrackerApp({super.key});

  @override
  ConsumerState<MyTrackerApp> createState() => _MyTrackerAppState();
}

class _MyTrackerAppState extends ConsumerState<MyTrackerApp>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Re-lock the app whenever it goes to the background.
    if (state == AppLifecycleState.paused) {
      if (ref.read(appLockEnabledProvider)) {
        ref.read(appLockedProvider.notifier).state = true;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final router = ref.watch(appRouterProvider);
    final themeMode = ref.watch(appThemeModeProvider);
    final lockEnabled = ref.watch(appLockEnabledProvider);
    final isLocked = ref.watch(appLockedProvider);

    // Eagerly initialize the Python bridge and DB.
    ref.watch(pythonBridgeProvider);
    // Re-schedule all reminders and study review notifications on every start.
    ref.watch(notificationBootProvider);

    if (lockEnabled && isLocked) {
      return MaterialApp(
        title: 'DayForge',
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: themeMode,
        debugShowCheckedModeBanner: false,
        home: const AppLockScreen(),
      );
    }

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
