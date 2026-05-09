import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

// Loaded synchronously at app start via main() override.
// Tells the lock providers whether to start in locked state.
final startupLockEnabledProvider = Provider<bool>((ref) => false);

// Persisted preference — whether app lock is enabled.
final appLockEnabledProvider =
    StateNotifierProvider<AppLockNotifier, bool>((ref) {
  final initial = ref.read(startupLockEnabledProvider);
  return AppLockNotifier(initial);
});

class AppLockNotifier extends StateNotifier<bool> {
  AppLockNotifier(super.initial);

  Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    state = value;
    await prefs.setBool('app_lock_enabled', value);
  }
}

// Session state — true when the lock screen should be shown.
// Starts locked if lock was enabled when the app launched.
final appLockedProvider = StateProvider<bool>((ref) {
  return ref.read(startupLockEnabledProvider);
});
