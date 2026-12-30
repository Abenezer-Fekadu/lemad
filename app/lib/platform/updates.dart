import 'dart:async';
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

/// The build for Google Play, which brings new versions itself and lets no app do that.
const play = String.fromEnvironment('LEMAD_STORE') == 'play';

/// Google Play wants no logos of others without their permission, so its build shows letters, unless it is told otherwise.
const withLogos = !play || bool.fromEnvironment('LEMAD_LOGOS');

/// Google Play wants it in the app and on a page.
const privacyPage = 'https://lemad.vercel.app/privacy.html';

enum UpdateState { idle, checking, none, available, downloading, ready, failed }

class Release {
  const Release(this.version, this.notes, this.apk, this.size, this.sha256, this.page);
  final String version, notes, page;
  final Uri? apk;
  final int size;
  final String? sha256;

  String toJson() => jsonEncode({
    'version': version,
    'notes': notes,
    'apk': apk?.toString(),
    'size': size,
    'sha256': sha256,
    'page': page,
  });
  factory Release.fromJson(String s) {
    final j = jsonDecode(s) as Map<String, Object?>;
    return Release(
      j['version'] as String,
      j['notes'] as String? ?? '',
      j['apk'] == null ? null : Uri.parse(j['apk'] as String),
      (j['size'] as num? ?? 0).round(),
      j['sha256'] as String?,
      j['page'] as String? ?? '',
    );
  }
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

  /// It has no connection. Android goes on by itself when there is one.
  bool waiting = false;
  String? error;
  String? _file;

  /// The user asked for it, so it is installed as soon as it can be.
  bool _wanted = false;
  bool _looking = false;
  Timer? _timer;
  int _asks = 0;

  bool get under => state == UpdateState.downloading || state == UpdateState.ready;

  void _set(UpdateState s, [String? e]) {
    state = s;
    error = e;
    notifyListeners();
  }

  Future<void> check({bool quiet = false}) async {
    if (kIsWeb || play) return;
    await look();
    if (state == UpdateState.downloading) return;
    final before = state;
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
      final found = readRelease(j, processor: files.processor);
      if (compareVersions(found.version, version) <= 0) return _set(UpdateState.none);
      final same = release?.version == found.version;
      release = found;
      if (!same) _file = null;
      _set(before == UpdateState.ready && same ? UpdateState.ready : UpdateState.available);
    } on Object catch (e) {
      debugPrint('$e');
      quiet
          ? _set(before)
          : _set(UpdateState.failed, tr('GitHub could not be reached. Try again when you are online.'));
    }
  }

  @visibleForTesting
  static Release readRelease(Map<String, Object?> j, {String? processor}) {
    final tag = (j['tag_name'] as String).replaceFirst(RegExp('^v'), '');
    // One for every phone, and small ones that say in their name for which processor they are.
    const processors = ['arm64-v8a', 'armeabi-v7a', 'x86_64'];
    Map<String, Object?>? small, whole;
    for (final a in (j['assets'] as List? ?? const []).cast<Map<String, Object?>>()) {
      final name = a['name'] as String;
      if (!name.endsWith('.apk')) continue;
      final its = processors.where(name.contains).firstOrNull;
      if (its == null) whole ??= a;
      if (its != null && its == processor) small ??= a;
    }
    final apk = small ?? whole;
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

  /// Sees how far Android is with the new version. It may have gone on, or been done, while Lemad was closed.
  Future<void> look() async {
    if (!Native.android || play || _looking) return;
    _looking = true;
    try {
      final f = await Native.instance.fetched();
      if (f == null) {
        _file = null;
        if (under) _set(release == null ? UpdateState.idle : UpdateState.available);
        return;
      }
      final r = Release.fromJson(f.about);
      // It was installed, or something newer is known by now.
      if (compareVersions(r.version, version) <= 0 ||
          (release != null &&
              const {'done', 'failed'}.contains(f.state) &&
              compareVersions(r.version, release!.version) < 0)) {
        _file = null;
        await Native.instance.unfetch();
        if (under) _set(UpdateState.idle);
        return;
      }
      release = r;
      switch (f.state) {
        case 'asked' || 'running' || 'waiting':
          final all = f.total > 0 ? f.total : r.size;
          progress = all == 0 ? 0 : (f.got / all).clamp(0, 1);
          // Android begins within a moment, unless there is no connection.
          _asks = f.state == 'asked' ? _asks + 1 : 0;
          waiting = f.state == 'waiting' || _asks > 8;
          _set(UpdateState.downloading);
          _follow();
          return;
        case 'done':
          if (_file != f.path) {
            if (!await _whole(f.path, r)) {
              _file = null;
              await Native.instance.unfetch();
              _set(UpdateState.failed, tr('The download arrived damaged. Try again.'));
              break;
            }
            _file = f.path;
          }
          if (state != UpdateState.ready) _set(UpdateState.ready);
          if (_wanted) unawaited(_hand());
        default:
          await Native.instance.unfetch();
          _set(UpdateState.failed, tr('The download stopped. Try again when you are online.'));
      }
      _timer?.cancel();
      _timer = null;
    } on Object catch (e) {
      debugPrint('$e');
    } finally {
      _looking = false;
    }
  }

  void _follow() => _timer ??= Timer.periodic(const Duration(milliseconds: 700), (_) => unawaited(look()));

  static Future<bool> _whole(String path, Release r) async {
    final sum = _Sum();
    final hash = sha256.startChunkedConversion(sum);
    var got = 0;
    await for (final part in files.read(path)) {
      hash.add(part);
      got += part.length;
    }
    hash.close();
    return (r.size == 0 || got == r.size) && (r.sha256 == null || '${sum.value}' == r.sha256);
  }

  /// Gets the new version, and hands it to Android once it is there.
  Future<void> install() async {
    final r = release;
    if (play || r == null || state == UpdateState.downloading) return;
    if (!Native.android || r.apk == null) {
      await Native.instance.open(r.page);
      return;
    }
    _wanted = true;
    if (_file != null) return _hand();
    try {
      progress = 0;
      waiting = false;
      _set(UpdateState.downloading);
      await Native.instance.fetch(
        url: '${r.apk}',
        name: 'lemad-${r.version}.apk',
        title: tr('Lemad {0}', [r.version]),
        about: r.toJson(),
      );
      _follow();
      await look();
    } on Object catch (e) {
      debugPrint('$e');
      _set(UpdateState.failed, tr('The download stopped. Try again when you are online.'));
    }
  }

  /// Stops the download and forgets what is there of it.
  Future<void> cancel() async {
    _wanted = false;
    _timer?.cancel();
    _timer = null;
    _file = null;
    await Native.instance.unfetch();
    _set(release == null ? UpdateState.idle : UpdateState.available);
  }

  bool _asked = false;
  Future<void> _hand() async {
    try {
      if (!await Native.instance.canInstall()) {
        // Once. When the user is back from there, it goes on, or waits to be asked again.
        _wanted = !_asked;
        if (!_asked) {
          _asked = true;
          await Native.instance.askInstall();
        } else {
          _asked = false;
        }
        return;
      }
      _wanted = _asked = false;
      handing = true;
      notifyListeners();
      await Native.instance.install(_file!);
    } on PlatformException catch (e) {
      _wanted = _asked = false;
      installed(e.message);
    }
  }

  /// Android has the file, and may ask the user.
  bool handing = false;

  /// It is still the old version: why, or null if the user called it off.
  void installed(String? problem) {
    handing = false;
    problem == null
        ? notifyListeners()
        : _set(UpdateState.failed, tr('Android did not take the update: {0}', [problem]));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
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
