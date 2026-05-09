import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'package:crypto/crypto.dart';
import 'package:encrypt/encrypt.dart' as enc;
import 'package:excel/excel.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:intl/intl.dart';
import '../../../core/router/route_names.dart';
import '../../../features/study/providers/study_provider.dart';
import '../../../services/python_bridge/python_bridge.dart';
import '../providers/journal_provider.dart';

// ── Encryption helpers ────────────────────────────────────────────────────────

const _encMagic = [0x44, 0x46, 0x45, 0x4E, 0x43, 0x31]; // "DFENC1"

Uint8List _encryptBytes(Uint8List data, String password) {
  final keyBytes = sha256
      .convert(utf8.encode('$password|DayForge_v1'))
      .bytes;
  final key = enc.Key(Uint8List.fromList(keyBytes));
  final iv = enc.IV.fromSecureRandom(16);
  final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
  final encrypted = encrypter.encryptBytes(data, iv: iv);
  return Uint8List.fromList([..._encMagic, ...iv.bytes, ...encrypted.bytes]);
}

bool _isEncrypted(Uint8List bytes) {
  if (bytes.length < 22) return false;
  for (int i = 0; i < _encMagic.length; i++) {
    if (bytes[i] != _encMagic[i]) return false;
  }
  return true;
}

Uint8List _decryptBytes(Uint8List data, String password) {
  if (!_isEncrypted(data)) throw Exception('Not a valid encrypted DayForge file');
  final keyBytes = sha256
      .convert(utf8.encode('$password|DayForge_v1'))
      .bytes;
  final key = enc.Key(Uint8List.fromList(keyBytes));
  final iv = enc.IV(data.sublist(6, 22));
  final encrypter = enc.Encrypter(enc.AES(key, mode: enc.AESMode.cbc));
  final decrypted =
      encrypter.decryptBytes(enc.Encrypted(data.sublist(22)), iv: iv);
  return Uint8List.fromList(decrypted);
}

// ── Import mode dialog ────────────────────────────────────────────────────────

enum _ImportMode { merge, replaceAll }

Future<_ImportMode?> _showImportModeDialog(BuildContext context) {
  return showDialog<_ImportMode>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Import Mode'),
      content: const Text(
        'How should the imported data be applied?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        OutlinedButton(
          onPressed: () => Navigator.pop(ctx, _ImportMode.merge),
          child: const Text('Merge / Append'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: Colors.red),
          onPressed: () => Navigator.pop(ctx, _ImportMode.replaceAll),
          child: const Text('Replace All ⚠️'),
        ),
      ],
    ),
  );
}

// ── Password dialog ───────────────────────────────────────────────────────────

Future<String?> _showPasswordDialog(
  BuildContext context, {
  required bool forImport,
}) async {
  final controller = TextEditingController();
  bool obscure = true;

  return showDialog<String?>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setDs) => AlertDialog(
        title: Text(forImport ? 'Enter File Password' : 'Export Options'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!forImport)
              Text(
                'Enter a password to encrypt the export file.\nLeave empty to export as plain Excel.',
                style: Theme.of(ctx).textTheme.bodySmall,
              ),
            const SizedBox(height: 12),
            TextField(
              controller: controller,
              obscureText: obscure,
              autofocus: true,
              decoration: InputDecoration(
                labelText: 'Password',
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  icon: Icon(obscure ? Icons.visibility : Icons.visibility_off),
                  onPressed: () => setDs(() => obscure = !obscure),
                ),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          if (!forImport)
            TextButton(
              onPressed: () => Navigator.pop(ctx, ''),
              child: const Text('No Encryption'),
            ),
          FilledButton(
            onPressed: () {
              final pw = controller.text.trim();
              if (forImport && pw.isEmpty) return;
              Navigator.pop(ctx, pw);
            },
            child: const Text('OK'),
          ),
        ],
      ),
    ),
  );
}

// ── Screen ────────────────────────────────────────────────────────────────────

class JournalHistoryScreen extends ConsumerWidget {
  const JournalHistoryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = DateTime.now();
    final listAsync = ref.watch(
      journalListProvider((year: now.year, month: now.month)),
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Journal History'),
        actions: [
          IconButton(
            icon: const Icon(Icons.upload_file_outlined),
            tooltip: 'Import from Excel',
            onPressed: () => _importFromExcel(context, ref),
          ),
          IconButton(
            icon: const Icon(Icons.download_outlined),
            tooltip: 'Export all data to Excel',
            onPressed: () => _exportToExcel(context, ref),
          ),
        ],
      ),
      body: _HistoryList(listAsync: listAsync, ref: ref),
    );
  }

  // ── Export ──────────────────────────────────────────────────────────────────

  Future<void> _exportToExcel(BuildContext context, WidgetRef ref) async {
    // Ask for optional password first
    final password = await _showPasswordDialog(context, forImport: false);
    if (password == null) return; // cancelled
    final encrypt = password.isNotEmpty;

    try {
      final bridge = await ref.read(pythonBridgeProvider.future);

      // Fetch all data sets
      final journalResult =
          await bridge.invoke(command: 'export_journals', data: {});
      final journalEntries = (journalResult['items'] as List? ?? [])
          .cast<Map<String, dynamic>>();

      final timeResult =
          await bridge.invoke(command: 'get_time_entries', data: {});
      final timeEntries = (timeResult['items'] as List? ?? [])
          .cast<Map<String, dynamic>>();

      final studyResult =
          await bridge.invoke(command: 'list_study_topics', data: {});
      final studyTopics = (studyResult['items'] as List? ?? [])
          .cast<Map<String, dynamic>>();

      final reflResult =
          await bridge.invoke(command: 'export_reflections', data: {});
      final reflections = (reflResult['items'] as List? ?? [])
          .cast<Map<String, dynamic>>();

      final excel = Excel.createExcel();

      // ── Sheet 1: Journals ─────────────────────────────────────────────────
      final journalSheet = excel['Journals'];
      final journalHeaders = [
        'Date', 'Day', 'Wake Time', 'Sleep Time', 'Energy Level',
        'Mental State', 'Wins', 'Improvement', 'Tomorrow Plan', 'Blockers',
        'Capture Notes', 'EOD PhD', 'EOD Startup', 'EOD Filled',
        'Habit: Exercise', 'Habit: Meditation', 'Habit: Reading',
        'Habit: Learning', 'Habit: IgniteRD', 'Habit: 8hr Sleep',
        'Habit: No Social Media',
        'Period: Morning', 'Period: Afternoon', 'Period: Evening',
      ];
      for (int i = 0; i < journalHeaders.length; i++) {
        journalSheet
            .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0))
          ..value = TextCellValue(journalHeaders[i])
          ..cellStyle = CellStyle(bold: true);
      }
      for (int rowIdx = 0; rowIdx < journalEntries.length; rowIdx++) {
        final e = journalEntries[rowIdx];
        final habits =
            (e['habit_completions'] as List? ?? []).cast<Map<String, dynamic>>();
        final checkins =
            (e['period_checkins'] as List? ?? []).cast<Map<String, dynamic>>();

        bool habitDone(String key) => habits
            .any((h) => h['habit_key'] == key && (h['is_done'] as int?) == 1);

        String checkinText(String name) => checkins
            .firstWhere((c) => c['period_name'] == name,
                orElse: () => {'what_done': ''})['what_done'] as String? ??
            '';

        final row = rowIdx + 1;
        void cell(int col, CellValue val) => journalSheet
            .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row))
            .value = val;

        cell(0, TextCellValue(e['entry_date'] as String? ?? ''));
        cell(1, TextCellValue(e['day_of_week'] as String? ?? ''));
        cell(2, TextCellValue(e['wake_time'] as String? ?? ''));
        cell(3, TextCellValue(e['sleep_time'] as String? ?? ''));
        cell(4, IntCellValue((e['energy_level'] as int?) ?? 0));
        cell(5, TextCellValue(e['mental_state'] as String? ?? ''));
        cell(6, TextCellValue(e['wins'] as String? ?? ''));
        cell(7, TextCellValue(e['improvement'] as String? ?? ''));
        cell(8, TextCellValue(e['tomorrow_plan'] as String? ?? ''));
        cell(9, TextCellValue(e['blockers'] as String? ?? ''));
        cell(10, TextCellValue(e['capture_notes'] as String? ?? ''));
        cell(11, TextCellValue(e['eod_phd_status'] as String? ?? ''));
        cell(12, TextCellValue(e['eod_startup_status'] as String? ?? ''));
        cell(13, TextCellValue((e['eod_filled'] as int?) == 1 ? 'Yes' : 'No'));
        cell(14, TextCellValue(habitDone('exercise') ? 'Yes' : 'No'));
        cell(15, TextCellValue(habitDone('meditation') ? 'Yes' : 'No'));
        cell(16, TextCellValue(habitDone('reading') ? 'Yes' : 'No'));
        cell(17, TextCellValue(habitDone('learning') ? 'Yes' : 'No'));
        cell(18, TextCellValue(habitDone('ignite_rd') ? 'Yes' : 'No'));
        cell(19, TextCellValue(habitDone('sleep_8hr') ? 'Yes' : 'No'));
        cell(20, TextCellValue(habitDone('no_social_media') ? 'Yes' : 'No'));
        cell(21, TextCellValue(checkinText('Morning')));
        cell(22, TextCellValue(checkinText('Afternoon')));
        cell(23, TextCellValue(checkinText('Evening')));
      }

      // ── Sheet 2: Time Entries ─────────────────────────────────────────────
      final timeSheet = excel['Time Entries'];
      final timeHeaders = [
        'Task Name', 'Category', 'Start Time', 'End Time',
        'Duration', 'Notes', 'Is Manual',
      ];
      for (int i = 0; i < timeHeaders.length; i++) {
        timeSheet
            .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0))
          ..value = TextCellValue(timeHeaders[i])
          ..cellStyle = CellStyle(bold: true);
      }
      String fmtMs(int? ms) {
        if (ms == null) return '';
        return DateFormat('yyyy-MM-dd HH:mm:ss')
            .format(DateTime.fromMillisecondsSinceEpoch(ms));
      }
      String fmtDur(int? ms) {
        if (ms == null || ms == 0) return '';
        final d = Duration(milliseconds: ms);
        final h = d.inHours.toString().padLeft(2, '0');
        final m = (d.inMinutes % 60).toString().padLeft(2, '0');
        final s = (d.inSeconds % 60).toString().padLeft(2, '0');
        return '$h:$m:$s';
      }
      for (int rowIdx = 0; rowIdx < timeEntries.length; rowIdx++) {
        final e = timeEntries[rowIdx];
        final row = rowIdx + 1;
        void tcell(int col, CellValue val) => timeSheet
            .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row))
            .value = val;
        tcell(0, TextCellValue(e['task_name'] as String? ?? ''));
        tcell(1, TextCellValue(e['category'] as String? ?? ''));
        tcell(2, TextCellValue(fmtMs(e['start_time'] as int?)));
        tcell(3, TextCellValue(fmtMs(e['end_time'] as int?)));
        tcell(4, TextCellValue(fmtDur(e['duration_ms'] as int?)));
        tcell(5, TextCellValue(e['notes'] as String? ?? ''));
        tcell(6, TextCellValue((e['is_manual'] as int?) == 1 ? 'Yes' : 'No'));
      }

      // ── Sheet 3: Study Topics ─────────────────────────────────────────────
      final studySheet = excel['Study Topics'];
      final studyHeaders = [
        'Name', 'Description', 'Started Date', 'Intervals', 'Pending Reviews',
      ];
      for (int i = 0; i < studyHeaders.length; i++) {
        studySheet
            .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0))
          ..value = TextCellValue(studyHeaders[i])
          ..cellStyle = CellStyle(bold: true);
      }
      for (int rowIdx = 0; rowIdx < studyTopics.length; rowIdx++) {
        final t = studyTopics[rowIdx];
        final row = rowIdx + 1;
        void scell(int col, CellValue val) => studySheet
            .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row))
            .value = val;
        scell(0, TextCellValue(t['name'] as String? ?? ''));
        scell(1, TextCellValue(t['description'] as String? ?? ''));
        scell(2, TextCellValue(t['started_date'] as String? ?? ''));
        scell(3, TextCellValue(t['intervals_display'] as String? ?? '3,7,15'));
        scell(4, IntCellValue((t['pending_reviews'] as int?) ?? 0));
      }

      // ── Sheet 4: Reflections ──────────────────────────────────────────────
      final reflSheet = excel['Reflections'];
      final reflHeaders = ['Date', 'Content', 'Created At'];
      for (int i = 0; i < reflHeaders.length; i++) {
        reflSheet
            .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0))
          ..value = TextCellValue(reflHeaders[i])
          ..cellStyle = CellStyle(bold: true);
      }
      for (int rowIdx = 0; rowIdx < reflections.length; rowIdx++) {
        final r = reflections[rowIdx];
        final row = rowIdx + 1;
        void refcell(int col, CellValue val) => reflSheet
            .cell(CellIndex.indexByColumnRow(columnIndex: col, rowIndex: row))
            .value = val;
        refcell(0, TextCellValue(r['journal_date'] as String? ?? ''));
        refcell(1, TextCellValue(r['content'] as String? ?? ''));
        refcell(2, TextCellValue(fmtMs(r['created_at'] as int?)));
      }

      // ── Sheet 5: Todos ────────────────────────────────────────────────────
      final todosXlSheet = excel['Todos'];
      final todosXlHeaders = ['Date', 'Task', 'Priority', 'Done'];
      for (int i = 0; i < todosXlHeaders.length; i++) {
        todosXlSheet
            .cell(CellIndex.indexByColumnRow(columnIndex: i, rowIndex: 0))
          ..value = TextCellValue(todosXlHeaders[i])
          ..cellStyle = CellStyle(bold: true);
      }
      int todosRow = 1;
      for (final e in journalEntries) {
        final date = e['entry_date'] as String? ?? '';
        final entryTodos =
            (e['todo_items'] as List? ?? []).cast<Map<String, dynamic>>();
        for (final t in entryTodos) {
          void tcl(int col, CellValue val) => todosXlSheet
              .cell(CellIndex.indexByColumnRow(
                  columnIndex: col, rowIndex: todosRow))
              .value = val;
          tcl(0, TextCellValue(date));
          tcl(1, TextCellValue(t['text'] as String? ?? ''));
          tcl(2, TextCellValue(t['priority'] as String? ?? 'none'));
          tcl(3, TextCellValue((t['is_done'] as int? ?? 0) == 1 ? 'Yes' : 'No'));
          todosRow++;
        }
      }

      excel.delete('Sheet1');

      final rawBytes = excel.save();
      if (rawBytes == null) throw Exception('Failed to generate Excel bytes');
      Uint8List fileBytes = Uint8List.fromList(rawBytes);

      final stamp = DateFormat('yyyyMMdd_HHmm').format(DateTime.now());

      String fileName;
      List<String>? extensions;
      if (encrypt) {
        fileBytes = _encryptBytes(fileBytes, password);
        fileName = 'dayforge_export_$stamp.dayforge';
        extensions = ['dayforge'];
      } else {
        fileName = 'dayforge_export_$stamp.xlsx';
        extensions = ['xlsx'];
      }

      final savedPath = await FilePicker.platform.saveFile(
        dialogTitle: encrypt
            ? 'Save Encrypted DayForge Export'
            : 'Save DayForge Export',
        fileName: fileName,
        type: encrypt ? FileType.any : FileType.custom,
        allowedExtensions: encrypt ? null : extensions,
        bytes: fileBytes,
      );

      if (savedPath != null) {
        if (!Platform.isAndroid && !Platform.isIOS) {
          await File(savedPath).writeAsBytes(fileBytes);
        }
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(encrypt
                  ? 'Encrypted export saved to $savedPath'
                  : 'Saved to $savedPath'),
              action: SnackBarAction(label: 'OK', onPressed: () {}),
            ),
          );
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Export failed: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }

  // ── Import ──────────────────────────────────────────────────────────────────

  Future<void> _importFromExcel(BuildContext context, WidgetRef ref) async {
    try {
      // FileType.any is required for .dayforge files: Android maps FileType.custom
      // to MIME types and has no registered type for custom extensions, so those
      // files would be invisible in the picker.
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
      );
      if (result == null || result.files.isEmpty) return;

      // On mobile, path may be null but bytes are available directly.
      final file = result.files.single;
      Uint8List bytes;
      if (file.path != null) {
        bytes = await File(file.path!).readAsBytes();
      } else if (file.bytes != null) {
        bytes = file.bytes!;
      } else {
        return;
      }

      // Decrypt if needed
      if (_isEncrypted(bytes)) {
        if (!context.mounted) return;
        final password =
            await _showPasswordDialog(context, forImport: true);
        if (password == null) return; // cancelled
        try {
          bytes = _decryptBytes(bytes, password);
        } catch (_) {
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                  content: Text('Wrong password or corrupted file.'),
                  backgroundColor: Colors.red),
            );
          }
          return;
        }
      }

      if (!context.mounted) return;
      final importMode = await _showImportModeDialog(context);
      if (importMode == null) return; // cancelled

      final excel = Excel.decodeBytes(bytes);
      final bridge = await ref.read(pythonBridgeProvider.future);

      if (importMode == _ImportMode.replaceAll) {
        await bridge.invoke(command: 'clear_all_data', data: {});
      }

      int journalsImported = 0;
      int timeImported = 0;
      int reflImported = 0;
      int studyImported = 0;

      int? parseEpoch(String s) {
        try {
          return DateFormat('yyyy-MM-dd HH:mm:ss')
              .parse(s)
              .millisecondsSinceEpoch;
        } catch (_) {
          return null;
        }
      }

      // ── Pre-process Todos sheet ───────────────────────────────────────────
      final Map<String, List<Map<String, dynamic>>> todosByDate = {};
      final todosImportSheet = excel.tables['Todos'];
      if (todosImportSheet != null) {
        for (int i = 1; i < todosImportSheet.rows.length; i++) {
          final row = todosImportSheet.rows[i];
          final date =
              row.isNotEmpty ? row[0]?.value?.toString().trim() ?? '' : '';
          if (date.isEmpty) continue;
          final text =
              row.length > 1 ? row[1]?.value?.toString().trim() ?? '' : '';
          if (text.isEmpty) continue;
          final priority = row.length > 2
              ? row[2]?.value?.toString().trim().toLowerCase() ?? 'none'
              : 'none';
          final doneStr =
              row.length > 3 ? row[3]?.value?.toString().trim() ?? '' : '';
          todosByDate.putIfAbsent(date, () => []).add({
            'priority': priority,
            'text': text,
            'is_done': doneStr.toLowerCase() == 'yes' ? 1 : 0,
          });
        }
      }

      // ── Import Journals ───────────────────────────────────────────────────
      final journalSheet = excel.tables['Journals'];
      if (journalSheet != null) {
        final rows = journalSheet.rows;
        for (int i = 1; i < rows.length; i++) {
          final row = rows[i];
          final dateVal = row[0]?.value?.toString().trim() ?? '';
          if (dateVal.isEmpty) continue;

          String? safeStr(int col) {
            final v = row.length > col
                ? row[col]?.value?.toString().trim()
                : null;
            return (v == null || v.isEmpty) ? null : v;
          }

          int? safeInt(int col) => int.tryParse(
              row.length > col ? row[col]?.value?.toString() ?? '' : '');

          // Columns 14-20 are habit completions (Yes/No).
          const habitKeys = [
            'exercise', 'meditation', 'reading', 'learning',
            'ignite_rd', 'sleep_8hr', 'no_social_media',
          ];
          final habitCompletions = <Map<String, dynamic>>[];
          for (int h = 0; h < habitKeys.length; h++) {
            final val = safeStr(14 + h);
            if (val != null) {
              habitCompletions.add({
                'habit_key': habitKeys[h],
                'is_done': val.toLowerCase() == 'yes' ? 1 : 0,
              });
            }
          }

          await bridge.invoke(command: 'save_journal', data: {
            'entry_date': dateVal,
            'day_of_week': safeStr(1),
            'wake_time': safeStr(2),
            'sleep_time': safeStr(3),
            'energy_level': safeInt(4),
            'mental_state': safeStr(5),
            'wins': safeStr(6),
            'improvement': safeStr(7),
            'tomorrow_plan': safeStr(8),
            'blockers': safeStr(9),
            'capture_notes': safeStr(10),
            'eod_phd_status': safeStr(11),
            'eod_startup_status': safeStr(12),
            'eod_filled': safeStr(13) == 'Yes' ? 1 : 0,
            'habit_completions': habitCompletions,
            'todo_items': todosByDate[dateVal] ?? [],
            'hourly_blocks': [],
          });
          journalsImported++;
        }
      }

      // ── Import Reflections ────────────────────────────────────────────────
      final reflSheet = excel.tables['Reflections'];
      if (reflSheet != null) {
        final byDate = <String, List<Map<String, dynamic>>>{};
        final rows = reflSheet.rows;
        for (int i = 1; i < rows.length; i++) {
          final row = rows[i];
          final date =
              row.isNotEmpty ? row[0]?.value?.toString().trim() ?? '' : '';
          if (date.isEmpty) continue;
          final content =
              row.length > 1 ? row[1]?.value?.toString().trim() ?? '' : '';
          if (content.isEmpty) continue;
          final timeStr =
              row.length > 2 ? row[2]?.value?.toString().trim() ?? '' : '';
          byDate.putIfAbsent(date, () => []).add({
            'content': content,
            'created_at': parseEpoch(timeStr),
          });
        }
        for (final entry in byDate.entries) {
          await bridge.invoke(command: 'replace_reflections_for_date', data: {
            'date': entry.key,
            'items': entry.value,
          });
          reflImported += entry.value.length;
        }
      }

      // ── Import Study Topics (upsert) ──────────────────────────────────────
      final studySheet = excel.tables['Study Topics'];
      if (studySheet != null) {
        final existingResult =
            await bridge.invoke(command: 'list_study_topics', data: {});
        final existingById = <String, int>{
          for (final t in (existingResult['items'] as List? ?? [])
              .cast<Map<String, dynamic>>())
            (t['name'] as String? ?? '').toLowerCase(): t['id'] as int? ?? 0
        };

        final rows = studySheet.rows;
        for (int i = 1; i < rows.length; i++) {
          final row = rows[i];
          final name =
              row.isNotEmpty ? row[0]?.value?.toString().trim() ?? '' : '';
          if (name.isEmpty) continue;
          final desc =
              row.length > 1 ? row[1]?.value?.toString().trim() ?? '' : '';
          final intervalsStr = row.length > 3
              ? row[3]?.value?.toString().trim() ?? '3,7,15'
              : '3,7,15';
          final intervals = intervalsStr
              .split(',')
              .map((s) => int.tryParse(s.trim()))
              .whereType<int>()
              .toList();
          final effectiveIntervals =
              intervals.isEmpty ? [3, 7, 15] : intervals;

          final existingId = existingById[name.toLowerCase()];
          if (existingId != null) {
            await bridge.invoke(command: 'update_study_topic', data: {
              'id': existingId,
              'name': name,
              'description': desc.isEmpty ? null : desc,
              'custom_intervals': effectiveIntervals,
            });
          } else {
            await bridge.invoke(command: 'add_study_topic', data: {
              'name': name,
              'description': desc.isEmpty ? null : desc,
              'custom_intervals': effectiveIntervals,
            });
            existingById[name.toLowerCase()] = 0;
          }
          studyImported++;
        }
      }

      // ── Import Time Entries ───────────────────────────────────────────────
      final timeSheet = excel.tables['Time Entries'];
      if (timeSheet != null) {
        final rows = timeSheet.rows;
        for (int i = 1; i < rows.length; i++) {
          final row = rows[i];
          final taskName =
              row.isNotEmpty ? row[0]?.value?.toString().trim() ?? '' : '';
          if (taskName.isEmpty) continue;
          final startStr =
              row.length > 2 ? row[2]?.value?.toString().trim() ?? '' : '';
          final endStr =
              row.length > 3 ? row[3]?.value?.toString().trim() ?? '' : '';
          if (startStr.isEmpty || endStr.isEmpty) continue;
          final startMs = parseEpoch(startStr);
          final endMs = parseEpoch(endStr);
          if (startMs == null || endMs == null) continue;
          await bridge.invoke(command: 'save_manual_entry', data: {
            'task_name': taskName,
            'category':
                row.length > 1 ? row[1]?.value?.toString().trim() : null,
            'start_time': startMs,
            'end_time': endMs,
            'notes':
                row.length > 5 ? row[5]?.value?.toString().trim() : null,
          });
          timeImported++;
        }
      }

      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Imported $journalsImported journals, '
                '$timeImported time entries, '
                '$reflImported reflections, '
                '$studyImported study topics'),
          ),
        );
        ref.invalidate(journalListProvider);
        ref.invalidate(journalEntryProvider);
        ref.invalidate(studyTopicsProvider);
        ref.invalidate(dueTopicsProvider);
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text('Import failed: $e'),
              backgroundColor: Colors.red),
        );
      }
    }
  }
}

// ── History list ──────────────────────────────────────────────────────────────

class _HistoryList extends ConsumerStatefulWidget {
  final AsyncValue<List<Map<String, dynamic>>> listAsync;
  final WidgetRef ref;
  const _HistoryList({required this.listAsync, required this.ref});

  @override
  ConsumerState<_HistoryList> createState() => _HistoryListState();
}

class _HistoryListState extends ConsumerState<_HistoryList> {
  int _selectedYear = DateTime.now().year;
  int _selectedMonth = DateTime.now().month;

  @override
  Widget build(BuildContext context) {
    final listAsync = ref.watch(
      journalListProvider((year: _selectedYear, month: _selectedMonth)),
    );

    return Column(
      children: [
        _MonthSelector(
          year: _selectedYear,
          month: _selectedMonth,
          onChanged: (y, m) => setState(() {
            _selectedYear = y;
            _selectedMonth = m;
          }),
        ),
        const Divider(height: 1),
        Expanded(
          child: listAsync.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('Error: $e')),
            data: (entries) {
              if (entries.isEmpty) {
                return const Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.book_outlined, size: 48),
                      SizedBox(height: 12),
                      Text('No journal entries for this month.'),
                    ],
                  ),
                );
              }
              return ListView.separated(
                itemCount: entries.length,
                separatorBuilder: (_, __) => const Divider(height: 1),
                itemBuilder: (context, i) {
                  final entry = entries[i];
                  final dateStr = entry['entry_date'] as String;
                  final hasEod = entry['has_eod'] == true;
                  final energy = entry['energy_level'] as int?;
                  final wins = entry['wins'] as String?;

                  DateTime date;
                  try {
                    date = DateTime.parse(dateStr);
                  } catch (_) {
                    date = DateTime.now();
                  }

                  return ListTile(
                    leading: CircleAvatar(
                      backgroundColor: hasEod
                          ? Theme.of(context).colorScheme.primary
                          : Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest,
                      foregroundColor: hasEod
                          ? Theme.of(context).colorScheme.onPrimary
                          : Theme.of(context)
                              .colorScheme
                              .onSurfaceVariant,
                      child: Text(DateFormat('d').format(date)),
                    ),
                    title: Text(DateFormat('EEEE, MMM d').format(date)),
                    subtitle: wins != null && wins.isNotEmpty
                        ? Text(
                            wins,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          )
                        : null,
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (energy != null) ...[
                          Icon(Icons.bolt,
                              size: 14,
                              color: Theme.of(context).colorScheme.primary),
                          Text('$energy',
                              style: Theme.of(context).textTheme.bodySmall),
                          const SizedBox(width: 8),
                        ],
                        if (hasEod)
                          const Icon(Icons.check_circle,
                              size: 16, color: Colors.green),
                        const Icon(Icons.chevron_right),
                      ],
                    ),
                    onTap: () => context.go('${Routes.journal}/$dateStr'),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }
}

class _MonthSelector extends StatelessWidget {
  final int year;
  final int month;
  final void Function(int year, int month) onChanged;

  const _MonthSelector({
    required this.year,
    required this.month,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final label = DateFormat('MMMM yyyy').format(DateTime(year, month));
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: const Icon(Icons.chevron_left),
            onPressed: () {
              final prev = DateTime(year, month - 1);
              onChanged(prev.year, prev.month);
            },
          ),
          Text(label, style: Theme.of(context).textTheme.titleMedium),
          IconButton(
            icon: const Icon(Icons.chevron_right),
            onPressed: () {
              final next = DateTime(year, month + 1);
              if (next.isBefore(
                  DateTime.now().add(const Duration(days: 1)))) {
                onChanged(next.year, next.month);
              }
            },
          ),
        ],
      ),
    );
  }
}
