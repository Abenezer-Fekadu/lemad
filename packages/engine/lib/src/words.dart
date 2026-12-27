/// The words of the language that is in use, by the English ones. Empty for English.
Map<String, String> words = const {};

/// The code of that language.
String language = 'en';

/// What was asked for and is in no dictionary. Only kept while developing, for the tests.
final untranslated = <String>{};

/// [text] in the language in use, or as it is where there is no translation. {0}, {1} and so on stand for [parts].
/// A translation may put them in another order, or leave out one that only makes an English plural.
String tr(String text, [List<Object?> parts = const []]) {
  assert(language == 'en' || words.containsKey(text) || untranslated.add(text) || true);
  final t = words[text] ?? text;
  return parts.isEmpty ? t : t.replaceAllMapped(_part, (m) => '${parts[int.parse(m[1]!)] ?? ''}');
}

final _part = RegExp(r'\{(\d)\}');
