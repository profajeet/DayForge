import 'dart:typed_data';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

// On non-web platforms, use the FFI factory (already set up in dart_bridge).
var webDatabaseFactory = databaseFactoryFfi;

Future<Uint8List> exportDatabaseBytes(String name) =>
    throw UnsupportedError('Binary DB export not supported on this platform');

Future<void> importDatabaseBytes(Uint8List bytes, String name) =>
    throw UnsupportedError('Binary DB import not supported on this platform');
