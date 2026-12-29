import 'dart:js_interop';

import 'package:web/web.dart';

bool open(String url) => window.open(url, '_blank', 'noopener') != null || true;

/// The link of a group that was opened, if any: g.html leaves it here.
String? takeLink() {
  final s = window.sessionStorage, link = s.getItem('lemad-link');
  s.removeItem('lemad-link');
  return link;
}

@JS('lemadRead')
external JSPromise<_Reading?> _read(bool camera);

extension type _Reading(JSObject _) implements JSObject {
  external String get text;
  external JSArray<JSString> get codes;
}

/// By picture.js, which gets what it needs the first time.
Future<({String text, List<String> codes})?> readPicture(bool camera) async {
  final r = await _read(camera).toDart;
  return r == null ? null : (text: r.text, codes: [for (final c in r.codes.toDart) c.toDart]);
}
