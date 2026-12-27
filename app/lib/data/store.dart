import 'store_memory.dart'
    if (dart.library.io) 'store_sqlite.dart'
    if (dart.library.js_interop) 'store_web.dart'
    as platform;

typedef Doc = Map<String, Object?>;

/// Where everything is kept: documents by collection and id. What is in a document can grow with the app
/// without changing the database, and another place to keep them only has to do these few things.
abstract class Store {
  Future<Map<String, Doc>> all(String collection);
  Future<void> put(String collection, Map<String, Doc> docs);
  Future<void> delete(String collection, Iterable<String> ids);
  Future<void> clear(String collection);
  Future<void> close() async {}

  static Future<Store> open() => platform.openStore();
}

abstract final class C {
  static const messages = 'messages',
      extractors = 'extractors',
      banks = 'banks',
      categories = 'categories',
      rules = 'rules',
      accounts = 'accounts',
      meta = 'meta',
      events = 'events';
  static const every = [messages, extractors, banks, categories, rules, accounts, meta, events];
}
