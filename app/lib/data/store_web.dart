import 'dart:convert';

import 'package:idb_shim/idb_browser.dart';
import 'package:web/web.dart' as web;
import 'dart:js_interop';

import 'store.dart';

Future<Store> openStore() async {
  // Without this the browser may throw the data away when it is short of space.
  try {
    await web.window.navigator.storage.persist().toDart;
  } catch (_) {}
  final db = await idbFactoryNative.open(
    'lemad',
    version: 1,
    onUpgradeNeeded: (e) {
      for (final c in C.every) {
        e.database.createObjectStore(c);
      }
    },
  );
  return _WebStore(db);
}

class _WebStore extends Store {
  _WebStore(this.db);
  final Database db;

  @override
  Future<Map<String, Doc>> all(String collection) async {
    final t = db.transaction(collection, idbModeReadOnly).objectStore(collection);
    final keys = await t.getAllKeys(), values = await t.getAll();
    return {for (final (i, k) in keys.indexed) k as String: (jsonDecode(values[i] as String) as Map).cast()};
  }

  @override
  Future<void> put(String collection, Map<String, Doc> docs) async {
    final t = db.transaction(collection, idbModeReadWrite);
    final s = t.objectStore(collection);
    docs.forEach((id, d) => s.put(jsonEncode(d), id));
    await t.completed;
  }

  @override
  Future<void> delete(String collection, Iterable<String> ids) async {
    final t = db.transaction(collection, idbModeReadWrite);
    final s = t.objectStore(collection);
    ids.toList().forEach(s.delete);
    await t.completed;
  }

  @override
  Future<void> clear(String collection) async {
    final t = db.transaction(collection, idbModeReadWrite);
    await t.objectStore(collection).clear();
    await t.completed;
  }

  @override
  Future<void> close() async => db.close();
}
