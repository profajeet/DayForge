import 'dart:io';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import 'process_bridge.dart';
import 'dart_bridge.dart';

/// Abstract interface for all Python bridge calls.
abstract class PythonBridge {
  Future<Map<String, dynamic>> invoke({
    required String command,
    required Map<String, dynamic> data,
    Duration timeout = const Duration(seconds: 15),
  });

  /// Factory: returns ProcessBridge on desktop, DartBridge on mobile.
  static Future<PythonBridge> create() async {
    if (Platform.isAndroid || Platform.isIOS) {
      return DartBridge();
    }
    final pythonExe = await _findPython();
    final scriptPath = await _findScript();
    final dbPath = await _dbPath();
    return ProcessBridge(
      pythonExecutable: pythonExe,
      scriptPath: scriptPath,
      dbPath: dbPath,
    );
  }

  static Future<String> _findPython() async {
    // 1. Explicit override via env var (development)
    final override = Platform.environment['MYTRACKER_PYTHON_PATH'];
    if (override != null && override.isNotEmpty) return override;

    // 2. Bundled binary alongside executable (production)
    final exeDir = p.dirname(Platform.resolvedExecutable);
    final bundled = p.join(exeDir, 'mytracker_backend');
    if (File(bundled).existsSync()) return bundled;

    // 3. System python3
    for (final candidate in ['python3', 'python']) {
      try {
        final result = await Process.run('which', [candidate]);
        if (result.exitCode == 0) return (result.stdout as String).trim();
      } catch (_) {}
    }
    throw StateError(
        'Python not found. Set MYTRACKER_PYTHON_PATH or install python3.');
  }

  static Future<String> _findScript() async {
    // When using a compiled bundled binary, script path is empty.
    final override = Platform.environment['MYTRACKER_PYTHON_PATH'];
    if (override == null || override.isEmpty) {
      // Check for compiled binary — if found, no script needed
      final exeDir = p.dirname(Platform.resolvedExecutable);
      if (File(p.join(exeDir, 'mytracker_backend')).existsSync()) return '';
    }
    // Development: find main.py relative to working dir or via env
    final scriptOverride = Platform.environment['MYTRACKER_SCRIPT_PATH'];
    if (scriptOverride != null && scriptOverride.isNotEmpty) {
      return scriptOverride;
    }
    // Default: assume running from flutter_app/, so ../python_backend/
    return p.join(Directory.current.path, '..', 'python_backend', 'main.py');
  }

  static Future<String> _dbPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, 'mytracker.db');
  }
}

/// Global provider for the bridge (lazy-initialized).
final pythonBridgeProvider = FutureProvider<PythonBridge>((ref) async {
  return PythonBridge.create();
});
