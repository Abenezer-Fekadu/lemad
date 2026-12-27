import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';

/// Each by its own name. The words are in assets/lang, by the English ones.
const languages = {'en': 'English', 'am': 'አማርኛ', 'om': 'Afaan Oromoo', 'ti': 'ትግርኛ'};

/// The language for a [setting]: itself, or that of the device if Lemad has it, or English.
String languageFor(String setting) {
  if (languages.containsKey(setting)) return setting;
  for (final l in PlatformDispatcher.instance.locales) {
    if (languages.containsKey(l.languageCode)) return l.languageCode;
  }
  return 'en';
}

/// True if it is another one than before.
Future<bool> useLanguage(String setting) async {
  final code = languageFor(setting);
  if (code == language) return false;
  words = code == 'en'
      ? const {}
      : (jsonDecode(utf8.decode(Uint8List.sublistView(await rootBundle.load('assets/lang/$code.json')))) as Map).cast();
  language = code;
  return true;
}
