import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import '../../features/dashboard/screens/dashboard_screen.dart';
import '../../features/journal/screens/journal_screen.dart';
import '../../features/journal/screens/journal_history_screen.dart';
import '../../features/time_tracker/screens/time_tracker_screen.dart';
import '../../features/study/screens/study_screen.dart';
import '../../features/statistics/screens/statistics_screen.dart';
import '../../features/reminders/screens/reminders_screen.dart';
import '../../shared/widgets/adaptive_scaffold.dart';
import 'route_names.dart';

final appRouterProvider = Provider<GoRouter>((ref) {
  return GoRouter(
    initialLocation: Routes.dashboard,
    routes: [
      ShellRoute(
        builder: (context, state, child) => AdaptiveScaffold(child: child),
        routes: [
          GoRoute(
            path: Routes.dashboard,
            pageBuilder: (c, s) =>
                const NoTransitionPage(child: DashboardScreen()),
          ),
          GoRoute(
            path: Routes.journal,
            pageBuilder: (c, s) =>
                const NoTransitionPage(child: JournalScreen()),
            routes: [
              GoRoute(
                path: 'history',
                builder: (c, s) => const JournalHistoryScreen(),
              ),
              GoRoute(
                path: ':date',
                builder: (c, s) =>
                    JournalScreen(date: s.pathParameters['date']),
              ),
            ],
          ),
          GoRoute(
            path: Routes.timeTracker,
            pageBuilder: (c, s) =>
                const NoTransitionPage(child: TimeTrackerScreen()),
          ),
          GoRoute(
            path: Routes.study,
            pageBuilder: (c, s) =>
                const NoTransitionPage(child: StudyScreen()),
          ),
          GoRoute(
            path: Routes.statistics,
            pageBuilder: (c, s) =>
                const NoTransitionPage(child: StatisticsScreen()),
          ),
          GoRoute(
            path: Routes.reminders,
            builder: (c, s) => const RemindersScreen(),
          ),
        ],
      ),
    ],
  );
});
