import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../core/router/route_names.dart';

class AdaptiveScaffold extends StatelessWidget {
  final Widget child;
  const AdaptiveScaffold({super.key, required this.child});

  static const _destinations = [
    _Destination(Routes.dashboard, Icons.home_outlined, Icons.home, 'Home'),
    _Destination(Routes.journal, Icons.book_outlined, Icons.book, 'Journal'),
    _Destination(Routes.timeTracker, Icons.timer_outlined, Icons.timer, 'Timer'),
    _Destination(Routes.study, Icons.school_outlined, Icons.school, 'Study'),
    _Destination(Routes.statistics, Icons.bar_chart_outlined, Icons.bar_chart, 'Stats'),
  ];

  int _selectedIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    for (int i = 0; i < _destinations.length; i++) {
      final path = _destinations[i].path;
      if (path == '/' ? location == '/' : location.startsWith(path)) return i;
    }
    return 0;
  }

  void _navigate(BuildContext context, int i) {
    // Modals are opened with useRootNavigator: true, so pop from root navigator.
    final rootNav = Navigator.of(context, rootNavigator: true);
    if (rootNav.canPop()) rootNav.pop();
    context.go(_destinations[i].path);
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.sizeOf(context).width;
    final index = _selectedIndex(context);

    if (width >= 1200) {
      return Scaffold(
        body: Row(
          children: [
            NavigationDrawer(
              selectedIndex: index,
              onDestinationSelected: (i) => _navigate(context, i),
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(28, 16, 16, 10),
                  child: Text('MyTracker',
                      style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                ),
                ..._destinations.map((d) => NavigationDrawerDestination(
                      icon: Icon(d.icon),
                      selectedIcon: Icon(d.selectedIcon),
                      label: Text(d.label),
                    )),
              ],
            ),
            const VerticalDivider(width: 1),
            Expanded(child: child),
          ],
        ),
      );
    } else if (width >= 600) {
      return Scaffold(
        body: Row(
          children: [
            NavigationRail(
              selectedIndex: index,
              onDestinationSelected: (i) => _navigate(context, i),
              labelType: NavigationRailLabelType.selected,
              destinations: _destinations
                  .map((d) => NavigationRailDestination(
                        icon: Icon(d.icon),
                        selectedIcon: Icon(d.selectedIcon),
                        label: Text(d.label),
                      ))
                  .toList(),
            ),
            const VerticalDivider(width: 1),
            Expanded(child: child),
          ],
        ),
      );
    } else {
      return Scaffold(
        body: child,
        bottomNavigationBar: NavigationBar(
          selectedIndex: index,
          onDestinationSelected: (i) => _navigate(context, i),
          destinations: _destinations
              .map((d) => NavigationDestination(
                    icon: Icon(d.icon),
                    selectedIcon: Icon(d.selectedIcon),
                    label: d.label,
                  ))
              .toList(),
        ),
      );
    }
  }
}

class _Destination {
  final String path;
  final IconData icon;
  final IconData selectedIcon;
  final String label;
  const _Destination(this.path, this.icon, this.selectedIcon, this.label);
}
