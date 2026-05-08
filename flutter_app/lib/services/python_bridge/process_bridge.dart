import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:uuid/uuid.dart';
import 'python_bridge.dart';

class ProcessBridge implements PythonBridge {
  final String pythonExecutable;
  final String scriptPath;
  final String dbPath;

  const ProcessBridge({
    required this.pythonExecutable,
    required this.scriptPath,
    required this.dbPath,
  });

  @override
  Future<Map<String, dynamic>> invoke({
    required String command,
    required Map<String, dynamic> data,
    Duration timeout = const Duration(seconds: 15),
  }) async {
    final requestId = const Uuid().v4();
    final payload = jsonEncode({
      'command': command,
      'request_id': requestId,
      'data': data,
    });

    final args = scriptPath.isNotEmpty
        ? ['-m', 'python_backend.main']
        : <String>[];

    // When using -m, we need the parent dir of python_backend in the path.
    final workingDir = scriptPath.isNotEmpty
        ? _parentOf(scriptPath, levels: 2)
        : null;

    final process = await Process.start(
      pythonExecutable,
      args,
      environment: {
        ...Platform.environment,
        'MYTRACKER_DB_PATH': dbPath,
      },
      workingDirectory: workingDir,
    );

    process.stdin.writeln(payload);
    await process.stdin.close();

    final stdoutFuture = process.stdout
        .transform(const Utf8Decoder())
        .transform(const LineSplitter())
        .firstWhere((line) => line.trim().isNotEmpty)
        .timeout(timeout);

    final stderrFuture = process.stderr
        .transform(const Utf8Decoder())
        .join();

    final String rawLine;
    try {
      rawLine = await stdoutFuture;
    } on TimeoutException {
      process.kill();
      throw TimeoutException('Python bridge timed out for command: $command');
    }

    final exitCode = await process.exitCode;
    final stderr = await stderrFuture;

    final response = jsonDecode(rawLine) as Map<String, dynamic>;
    if (response['status'] != 'ok') {
      final err = response['error'] as Map<String, dynamic>? ?? {};
      throw PythonBridgeException(
        command: command,
        code: err['code'] as String? ?? 'UNKNOWN',
        message: err['message'] as String? ?? 'Unknown error',
        trace: err['trace'] as String?,
        stderr: stderr,
        exitCode: exitCode,
      );
    }
    return response['data'] as Map<String, dynamic>? ?? {};
  }

  String _parentOf(String path, {int levels = 1}) {
    var dir = path;
    for (int i = 0; i < levels; i++) {
      dir = File(dir).parent.path;
    }
    return dir;
  }
}

class PythonBridgeException implements Exception {
  final String command;
  final String code;
  final String message;
  final String? trace;
  final String? stderr;
  final int exitCode;

  const PythonBridgeException({
    required this.command,
    required this.code,
    required this.message,
    this.trace,
    this.stderr,
    this.exitCode = -1,
  });

  @override
  String toString() => 'PythonBridgeException[$code] $command: $message';
}
