import 'dart:convert';

import 'package:lemad_engine/lemad_engine.dart' show tr;
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;

import '../data/model.dart';
import 'files_none.dart' if (dart.library.io) 'files_io.dart' as files;
import 'native.dart';

const repo = String.fromEnvironment('LEMAD_REPO', defaultValue: 'Abenezer-Fekadu/lemad');
const version = String.fromEnvironment('LEMAD_VERSION', defaultValue: '1.0.0');

/// The build for Google Play, which brings new versions itself and lets no app do that. It also shows no logos of banks.
const play = String.fromEnvironment('LEMAD_STORE') == 'play';

/// Google Play wants it in the app and on a page.
const privacyPage = 'https://lemad.vercel.app/privacy.html';

enum UpdateState { idle, checking, none, available, downloading, ready, failed }

class Release {
  const Release(this.version, this.notes, this.apk, this.size, this.sha256, this.page);
  final String version, notes, page;
  final Uri? apk;
  final int size;
  final String? sha256;
}

/// Compares versions like 1.10.0 and 1.9.2.
int compareVersions(String a, String b) {
  List<int> n(String v) =>
      v.replaceFirst(RegExp('^v'), '').split(RegExp('[.+-]')).map((x) => int.tryParse(x) ?? 0).toList();
  final x = n(a), y = n(b);
  for (var i = 0; i < 3; i++) {
    final d = (i < x.length ? x[i] : 0) - (i < y.length ? y[i] : 0);
    if (d != 0) return d;
  }
  return 0;
}

/// New versions and new extractors, from GitHub. Nothing is sent there but the question.
class Updates extends ChangeNotifier {
  Updates({http.Client? client}) : _http = client ?? http.Client();
  final http.Client _http;

  UpdateState state = UpdateState.idle;
  Release? release;
  double progress = 0;
  String? error;
  String? _file;

  void _set(UpdateState s, [String? e]) {
    state = s;
    error = e;
    notifyListeners();
  }

  Future<void> check({bool quiet = false}) async {
    if (kIsWeb || play || state == UpdateState.downloading) return;
    if (!quiet) _set(UpdateState.checking);
    try {
      final r = await _http
          .get(
            Uri.https('api.github.com', '/repos/$repo/releases/latest'),
            headers: {'Accept': 'application/vnd.github+json'},
          )
          .timeout(const Duration(seconds: 20));
      if (r.statusCode == 404) return _set(UpdateState.none);
      if (r.statusCode != 200) throw http.ClientException('GitHub answered ${r.statusCode}');
      final j = jsonDecode(utf8.decode(r.bodyBytes)) as Map<String, Object?>;
      final found = readRelease(j);
      if (compareVersions(found.version, version) <= 0) return _set(UpdateState.none);
      release = found;
      _set(_file != null && _file!.contains(found.version) ? UpdateState.ready : UpdateState.available);
    } on Object catch (e) {
      debugPrint('$e');
      quiet
          ? _set(UpdateState.idle)
          : _set(UpdateState.failed, tr('GitHub could not be reached. Try again when you are online.'));
    }
  }

  @visibleForTesting
  static Release readRelease(Map<String, Object?> j) {
    final tag = (j['tag_name'] as String).replaceFirst(RegExp('^v'), '');
    final apk = (j['assets'] as List? ?? const [])
        .cast<Map<String, Object?>>()
        .where((a) => (a['name'] as String).endsWith('.apk'))
        .firstOrNull;
    final digest = apk?['digest'] as String?;
    return Release(
      tag,
      (j['body'] as String? ?? '').trim(),
      apk == null ? null : Uri.parse(apk['browser_download_url'] as String),
      (apk?['size'] as num? ?? 0).round(),
      digest != null && digest.startsWith('sha256:') ? digest.substring(7) : null,
      j['html_url'] as String? ?? 'https://github.com/$repo/releases/latest',
    );
  }

  /// Downloads the new version, checks that it arrived whole, and hands it to Android.
  Future<void> install() async {
    final r = release;
    if (play || r == null || state == UpdateState.downloading) return;
    if (!Native.android || r.apk == null) {
      await Native.instance.open(r.page);
      return;
    }
    try {
      if (_file == null || !_file!.contains(r.version)) {
        progress = 0;
        _set(UpdateState.downloading);
        final answer = await _http.send(http.Request('GET', r.apk!)).timeout(const Duration(seconds: 30));
        if (answer.statusCode != 200) throw http.ClientException('GitHub answered ${answer.statusCode}');
        final out = await files.create('lemad-${r.version}.apk');
        final sum = _Sum();
        final hash = sha256.startChunkedConversion(sum);
        var got = 0;
        await for (final part in answer.stream.timeout(const Duration(seconds: 60))) {
          await out.add(part);
          hash.add(part);
          got += part.length;
          final p = r.size == 0 ? 0.0 : got / r.size;
          if (p - progress > .01) {
            progress = p;
            notifyListeners();
          }
        }
        hash.close();
        await out.close();
        if ((r.size > 0 && got != r.size) || (r.sha256 != null && '${sum.value}' != r.sha256)) {
          await out.delete();
          throw FormatException(tr('The download is damaged.'));
        }
        _file = out.path;
      }
      _set(UpdateState.ready);
      if (!await Native.instance.canInstall()) {
        await Native.instance.askInstall();
        return;
      }
      await Native.instance.install(_file!);
    } on PlatformException catch (e) {
      _set(UpdateState.failed, tr('Android did not take the update: {0}', [e.message]));
    } on Object catch (e) {
      debugPrint('$e');
      _set(
        UpdateState.failed,
        e is FormatException
            ? tr('The download arrived damaged. Try again.')
            : tr('The download stopped. Try again when you are online.'),
      );
    }
  }

  /// What is done once a day when there is a connection. Nothing waits for it.
  Future<void> upkeep(AppModel model) async {
    final s = model.settings;
    if (!s.onboarded || s.demo) return;
    if (s.autoExtractors) await updatePack(model);
    if (!s.autoUpdate) return;
    await check(quiet: true);
    if (state != UpdateState.available) return;
    await Native.instance.notify(
      id: 4,
      channel: 'updates',
      title: tr('Lemad {0} is here', [release!.version]),
      body: tr('Tap to install it.'),
      payload: 'update',
    );
  }

  /// Extractors are only text, so they are updated without a new version of the app.
  Future<bool?> updatePack(AppModel model) async {
    try {
      final r = await _http
          .get(Uri.https('raw.githubusercontent.com', '/$repo/main/app/assets/pack.json'))
          .timeout(const Duration(seconds: 20));
      if (r.statusCode != 200 || r.bodyBytes.length > 2000000) return null;
      final used = await model.usePack((jsonDecode(utf8.decode(r.bodyBytes)) as Map).cast());
      // Messages of a bank that was unknown until now were passed over. Now they are not.
      if (used) await model.catchUp(everything: true);
      return used;
    } on Object catch (e) {
      debugPrint('$e');
      return null;
    }
  }
}

class _Sum implements Sink<Digest> {
  Digest? value;
  @override
  void add(Digest d) => value = d;
  @override
  void close() {}
}
