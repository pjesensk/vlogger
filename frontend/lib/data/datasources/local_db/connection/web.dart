/// Local database connection for the web build (SQLite compiled to WebAssembly).
///
/// The browser stores the database in OPFS or IndexedDB, whichever it supports. The two files it loads,
/// `sqlite3.wasm` and `drift_worker.js`, are not committed; `tool/fetch_web_assets.sh` downloads the versions that
/// match `pubspec.lock` into `web/` (the web Containerfile runs it).
///
/// Implements: FR-402 (store data in structured format — SQLite)
/// Implements: FR-403 (support offline operation)
library;

import 'package:drift/drift.dart';
import 'package:drift/wasm.dart';

/// Opens the `vlogger` database in the browser.
QueryExecutor openConnection() {
  return DatabaseConnection.delayed(
    Future(() async {
      final result = await WasmDatabase.open(
        databaseName: 'vlogger',
        sqlite3Uri: Uri.parse('sqlite3.wasm'),
        driftWorkerUri: Uri.parse('drift_worker.js'),
      );
      return result.resolvedExecutor;
    }),
  );
}
