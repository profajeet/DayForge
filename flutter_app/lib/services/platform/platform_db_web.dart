import 'dart:typed_data';
import 'package:sqflite_common_ffi_web/sqflite_ffi_web.dart';

// No-web-worker variant: runs in the main UI thread, no SharedWorker setup needed.
var webDatabaseFactory = databaseFactoryFfiWebNoWebWorker;

Future<Uint8List> exportDatabaseBytes(String name) =>
    databaseFactoryFfiWebNoWebWorker.readDatabaseBytes(name);

Future<void> importDatabaseBytes(Uint8List bytes, String name) =>
    databaseFactoryFfiWebNoWebWorker.writeDatabaseBytes(name, bytes);
