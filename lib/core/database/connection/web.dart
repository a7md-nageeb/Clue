import 'package:drift/drift.dart';
// Wasm support needs a bundled sqlite3.wasm. This legacy opener stays until then.
// ignore: deprecated_member_use
import 'package:drift/web.dart';

QueryExecutor connect() {
  return LazyDatabase(() async {
    return WebDatabase('forgotten_things_db', logStatements: true);
  });
}
