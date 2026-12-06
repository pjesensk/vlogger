/// Local database connection for Android and other native targets (SQLite through dart:ffi).
///
/// Implements: FR-402 (store data in structured format — SQLite)
library;

import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Opens `vlogger.sqlite` in the application documents directory.
QueryExecutor openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'vlogger.sqlite'));
    return NativeDatabase.createInBackground(file);
  });
}
