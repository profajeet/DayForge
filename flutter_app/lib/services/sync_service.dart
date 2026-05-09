import 'dart:io' show File, Platform;
import 'dart:typed_data';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/foundation.dart' show kIsWeb, debugPrint;
import 'package:google_sign_in/google_sign_in.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart' as sqflite_native show getDatabasesPath;

import 'platform/platform_db.dart';

class SyncService {
  static const _dbFileName = 'mytracker.db';
  static const _lastSyncKey = 'last_sync_ms';

  final _auth = FirebaseAuth.instance;
  final _storage = FirebaseStorage.instance;

  User? get currentUser => _auth.currentUser;
  bool get isSignedIn => _auth.currentUser != null;

  /// Sign in with Google → Firebase credential. Returns true on success.
  Future<bool> signIn() async {
    try {
      final googleUser = await GoogleSignIn().signIn();
      if (googleUser == null) return false;
      final googleAuth = await googleUser.authentication;
      await _auth.signInWithCredential(
        GoogleAuthProvider.credential(
          accessToken: googleAuth.accessToken,
          idToken: googleAuth.idToken,
        ),
      );
      return true;
    } catch (e) {
      debugPrint('SyncService.signIn error: $e');
      return false;
    }
  }

  Future<void> signOut() async {
    await GoogleSignIn().signOut();
    await _auth.signOut();
  }

  /// Firebase persists the session — just check the current user.
  bool tryRestoreSession() => _auth.currentUser != null;

  Reference get _ref {
    final uid = _auth.currentUser?.uid;
    if (uid == null) throw StateError('Not signed in');
    return _storage.ref('users/$uid/$_dbFileName');
  }

  /// Local DB path — only called on non-web platforms.
  Future<String> _localDbPath() async {
    if (Platform.isAndroid) {
      return p.join(await sqflite_native.getDatabasesPath(), _dbFileName);
    }
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, _dbFileName);
  }

  /// Upload the current database to Firebase Storage.
  Future<DateTime> pushToCloud() async {
    final Uint8List bytes;
    if (kIsWeb) {
      bytes = await exportDatabaseBytes(_dbFileName);
    } else {
      bytes = await File(await _localDbPath()).readAsBytes();
    }
    await _ref.putData(
      bytes,
      SettableMetadata(contentType: 'application/octet-stream'),
    );
    return _recordSyncTime();
  }

  /// Download the database from Firebase Storage and replace the local copy.
  /// On non-web: the local file is backed up to .bak before replacement.
  /// Caller must invalidate pythonBridgeProvider so the bridge reopens the DB.
  Future<DateTime> pullFromCloud() async {
    final bytes = await _ref.getData(50 * 1024 * 1024); // 50 MB max
    if (bytes == null) throw StateError('No backup found in cloud');

    if (kIsWeb) {
      await importDatabaseBytes(bytes, _dbFileName);
    } else {
      final path = await _localDbPath();
      final local = File(path);
      if (local.existsSync()) await local.copy('$path.bak');
      await File(path).writeAsBytes(bytes);
    }
    return _recordSyncTime();
  }

  Future<DateTime> _recordSyncTime() async {
    final now = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastSyncKey, now.millisecondsSinceEpoch);
    return now;
  }

  Future<DateTime?> lastSyncTime() async {
    final prefs = await SharedPreferences.getInstance();
    final ms = prefs.getInt(_lastSyncKey);
    return ms != null ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
  }
}

final syncServiceProvider = Provider<SyncService>((ref) => SyncService());

final lastSyncTimeProvider = FutureProvider<DateTime?>(
  (ref) => ref.watch(syncServiceProvider).lastSyncTime(),
);
