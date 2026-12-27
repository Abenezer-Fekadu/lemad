import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import 'store.dart';

Future<Store> openStore() async => _SqliteStore(
  await openDatabase(
    'lemad.db',
    version: 1,
    onCreate: (db, _) => db.execute(
      'CREATE TABLE docs (c TEXT NOT NULL, id TEXT NOT NULL, j TEXT NOT NULL, PRIMARY KEY (c, id)) WITHOUT ROWID',
    ),
  ),
);

class _SqliteStore extends Store {
  _SqliteStore(this.db);
  final Database db;

  @override
  Future<Map<String, Doc>> all(String collection) async {
    final out = <String, Doc>{};
    // In pages, as Android passes a query's rows through a window of limited size.
    for (var after = ''; ;) {
      final rows = await db.query(
        'docs',
        columns: ['id', 'j'],
        where: 'c = ? AND id > ?',
        whereArgs: [collection, after],
        orderBy: 'id',
        limit: 1000,
      );
      for (final r in rows) {
        out[r['id'] as String] = (jsonDecode(r['j'] as String) as Map).cast();
      }
      if (rows.length < 1000) return out;
      after = rows.last['id'] as String;
    }
  }

  @override
  Future<void> put(String collection, Map<String, Doc> docs) async {
    if (docs.isEmpty) return;
    final b = db.batch();
    docs.forEach(
      (id, d) => b.insert('docs', {
        'c': collection,
        'id': id,
        'j': jsonEncode(d),
      }, conflictAlgorithm: ConflictAlgorithm.replace),
    );
    await b.commit(noResult: true);
  }

  @override
  Future<void> delete(String collection, Iterable<String> ids) async {
    final b = db.batch();
    for (final id in ids) {
      b.delete('docs', where: 'c = ? AND id = ?', whereArgs: [collection, id]);
    }
    await b.commit(noResult: true);
  }

  @override
  Future<void> clear(String collection) => db.delete('docs', where: 'c = ?', whereArgs: [collection]);
  @override
  Future<void> close() => db.close();
}
