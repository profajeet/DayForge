import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'core/router/app_router.dart';
import 'core/theme/app_theme.dart';
import 'core/theme/theme_provider.dart';
import 'firebase_options.dart';
import 'services/notification/notification_service.dart';
import 'services/python_bridge/python_bridge.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);

  if (!kIsWeb) {
    String? timeZoneName;
    try {
      final tzInfo = await FlutterTimezone.getLocalTimezone();
      timeZoneName = tzInfo.identifier;
    } catch (_) {}
    await NotificationService.initialize(timeZoneName: timeZoneName);
  }

  runApp(const ProviderScope(child: MyTrackerApp()));

  if (!kIsWeb) {
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      await NotificationService.requestPermissions();
      await NotificationService.scheduleMorningJournalReminder();
      await NotificationService.scheduleEveningJournalReminder();
    });
  }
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
