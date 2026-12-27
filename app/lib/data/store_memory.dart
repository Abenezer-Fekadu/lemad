import 'dart:convert';

import 'store.dart';

Future<Store> openStore() async => MemoryStore();

/// For tests, and for a look around that leaves nothing behind.
class MemoryStore extends Store {
  final _data = <String, Map<String, String>>{};

  @override
  Future<Map<String, Doc>> all(String collection) async => {
    for (final e in (_data[collection] ?? const {}).entries) e.key: (jsonDecode(e.value) as Map).cast(),
  };
  @override
  Future<void> put(String collection, Map<String, Doc> docs) async =>
      (_data[collection] ??= {}).addAll({for (final e in docs.entries) e.key: jsonEncode(e.value)});
  @override
  Future<void> delete(String collection, Iterable<String> ids) async =>
      ids.toList().forEach((_data[collection] ??= {}).remove);
  @override
  Future<void> clear(String collection) async => _data.remove(collection);
}
