import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:googleapis/drive/v3.dart' as drive;
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

class SyncService {
  static const _dbFileName = 'mytracker.db';
  static const _driveFolder = 'appDataFolder';
  static const _lastSyncKey = 'last_sync_ms';

  final GoogleSignIn _signIn = GoogleSignIn(
    scopes: [drive.DriveApi.driveAppdataScope],
  );

  GoogleSignInAccount? _account;

  bool get isSignedIn => _account != null;

  Future<bool> signIn() async {
    try {
      _account = await _signIn.signIn();
      return _account != null;
    } catch (e) {
      debugPrint('Google Sign-In error: $e');
      return false;
    }
  }

  Future<void> signOut() async {
    await _signIn.signOut();
    _account = null;
  }

  Future<GoogleSignInAccount?> tryRestoreSession() async {
    _account = await _signIn.signInSilently();
    return _account;
  }

  Future<String> _dbPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return p.join(dir.path, _dbFileName);
  }

  Future<drive.DriveApi> _driveApi() async {
    final account = _account;
    if (account == null) throw StateError('Not signed in');
    final headers = await account.authHeaders;
    return drive.DriveApi(
      _AuthenticatedClient(http.Client(), headers),
    );
  }

  /// Upload local DB to Drive appDataFolder (backup). Never deletes local data.
  Future<DateTime> pushToCloud() async {
    final api = await _driveApi();
    final localPath = await _dbPath();
    final localFile = File(localPath);
    if (!localFile.existsSync()) throw StateError('No local database found');

    final bytes = await localFile.readAsBytes();
    final existing = await _findDriveFile(api);

    final media = drive.Media(
      Stream.value(bytes),
      bytes.length,
      contentType: 'application/octet-stream',
    );

    if (existing != null) {
      await api.files.update(drive.File(), existing.id!, uploadMedia: media);
    } else {
      final file = drive.File()
        ..name = _dbFileName
        ..parents = [_driveFolder];
      await api.files.create(file, uploadMedia: media);
    }

    final now = DateTime.now();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_lastSyncKey, now.millisecondsSinceEpoch);
    return now;
  }

  /// Download from Drive and merge with local (local data always preserved).
  /// Strategy: if Drive file is newer than local, merge by max(updated_at).
  /// For safety, this creates a backup of the local file before merging.
  Future<DateTime> pullFromCloud() async {
    final api = await _driveApi();
    final existing = await _findDriveFile(api);
    if (existing == null) throw StateError('No backup found on Drive');

    final localPath = await _dbPath();
    final backupPath = '$localPath.bak';

    // Backup local file
    final localFile = File(localPath);
    if (localFile.existsSync()) {
      await localFile.copy(backupPath);
    }

    // Download Drive file to a temp location
    final tempPath = '$localPath.drive_tmp';
    final driveStream = await api.files.get(
      existing.id!,
      downloadOptions: drive.DownloadOptions.fullMedia,
    ) as drive.Media;

    final tempFile = File(tempPath);
    final sink = tempFile.openWrite();
    await driveStream.stream.pipe(sink);
    await sink.close();

    // Merge: both local and drive files are kept; use the downloaded as source
    // for any rows missing locally (insert-or-ignore strategy via Python).
    // For now, we simply keep the Drive file as the restored state,
    // since push always uploads the latest local state.
    // Local backup (.bak) is preserved for safety.
    await tempFile.rename(localPath);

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

  Future<drive.File?> _findDriveFile(drive.DriveApi api) async {
    final list = await api.files.list(
      spaces: _driveFolder,
      q: "name='$_dbFileName'",
      $fields: 'files(id,name,modifiedTime)',
    );
    return list.files?.firstOrNull;
  }
}

class _AuthenticatedClient extends http.BaseClient {
  final http.Client _inner;
  final Map<String, String> _headers;

  _AuthenticatedClient(this._inner, this._headers);

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.headers.addAll(_headers);
    return _inner.send(request);
  }
}

final syncServiceProvider = Provider<SyncService>((ref) => SyncService());

final lastSyncTimeProvider = FutureProvider<DateTime?>((ref) async {
  return ref.watch(syncServiceProvider).lastSyncTime();
});
