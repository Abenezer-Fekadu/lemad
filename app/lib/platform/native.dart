import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:lemad_engine/lemad_engine.dart';

import 'web_none.dart' if (dart.library.js_interop) 'web_open.dart' as web;

/// What the app needs of the device. On the web there is none of it, and each question is answered with no.
class Native {
  Native._();
  static final instance = Native._();
  static const _channel = MethodChannel('lemad/native');

  static bool get android => !kIsWeb && defaultTargetPlatform == TargetPlatform.android;
  static bool get ios => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;
  static bool get _there => android || ios;

  /// Only Android lets an app read messages.
  static bool get hasInbox => android;
  static bool get hasNotifications => _there;

  void Function(String payload)? onOpened;
  void Function()? onArrived;

  /// A new version was not installed: called off if there is no reason.
  void Function(String? problem)? onInstalled;

  /// Android asks for something to be done, with a screen or without: see [AppModel.work].
  Future<void> Function(String task)? onWork;

  Future<T?> _ask<T>(String method, [Object? arguments]) async {
    if (!_there) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> start() async {
    if (kIsWeb) {
      final link = web.takeLink();
      if (link != null) onOpened?.call('link:$link');
    }
    if (!_there) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'opened':
          onOpened?.call(call.arguments as String);
        case 'arrived':
          onArrived?.call();
        case 'installed':
          onInstalled?.call(call.arguments as String?);
        case 'work':
          await onWork?.call(call.arguments as String);
      }
    });
    final p = await _ask<String>('ready');
    if (p != null) onOpened?.call(p);
  }

  Future<bool> canReadSms() async => await _ask<bool>('canReadSms') ?? false;
  Future<bool> askSms() async => await _ask<bool>('askSms') ?? false;
  Future<bool> smsBlocked() async => await _ask<bool>('smsBlocked') ?? false;
  Future<bool> canNotify() async => await _ask<bool>('canNotify') ?? false;
  Future<bool> askNotify() async => await _ask<bool>('askNotify') ?? false;

  Future<List<RawMessage>> readInbox(DateTime since) async =>
      _messages(await _ask<List<Object?>>('readInbox', since.millisecondsSinceEpoch));

  /// Messages that arrived and that the app has not taken yet.
  Future<List<RawMessage>> drain() async => _messages(await _ask<List<Object?>>('drain'));

  /// What was pressed in notifications while no one was there, and what was written in them.
  Future<List<(String, String)>> drainActs() async => [
    if (android)
      for (final m in (await _ask<List<Object?>>('drainActs') ?? const []).cast<Map<Object?, Object?>>())
        (m['act'] as String, m['text'] as String),
  ];

  List<RawMessage> _messages(List<Object?>? l) => [
    for (final m in (l ?? const []).cast<Map<Object?, Object?>>())
      RawMessage(
        sender: m['sender'] as String,
        body: m['body'] as String,
        date: DateTime.fromMillisecondsSinceEpoch(m['date'] as int),
      ),
  ];

  Future<void> notify({
    required int id,
    required String channel,
    required String title,
    required String body,
    String? payload,
    String? bank,

    /// What it says when it is opened up.
    String? more,
    DateTime? when,
    List<NoteAction> actions = const [],
    bool quiet = false,
  }) => _ask<void>('notify', {
    'id': id,
    'channel': channel,
    'title': title,
    'body': body,
    'payload': payload,
    'bank': bank,
    'more': more,
    'when': when?.millisecondsSinceEpoch,
    'actions': [for (final a in actions) a.toMap()],
    'quiet': quiet,
  });
  Future<void> cancel(int id) async => android ? _ask<void>('cancel', id) : null;

  /// Whether the time for the summary has come, and it was not shown today.
  Future<bool> dayDue() async => android && (await _ask<bool>('dayDue') ?? false);
  Future<void> dayTold() async => android ? _ask<void>('dayTold') : null;
  Future<Health?> health() async {
    if (!android) return null;
    final m = await _ask<Map<Object?, Object?>>('health');
    if (m == null) return null;
    final caught = m['caught'] as int? ?? 0;
    return Health(
      free: m['free'] == true,
      starts: m['starts'] == true,
      caught: caught == 0 ? null : DateTime.fromMillisecondsSinceEpoch(caught),
    );
  }

  Future<bool> batterySettings() async => await _ask<bool>('batterySettings') ?? false;
  Future<bool> startSettings() async => await _ask<bool>('startSettings') ?? false;
  Future<bool> notifySettings() async => android && (await _ask<bool>('notifySettings') ?? false);
  Future<void> schedule({required bool on, required int minute}) => _ask<void>('schedule', {
    'on': on,
    'minute': minute,
    'title': tr('Your day in money'),
    'body': tr('See what came in and what went out today.'),
  });
  Future<void> secure(bool on) async => android ? _ask<void>('secure', on) : null;
  Future<void> appSettings() => _ask<bool>('appSettings');
  Future<bool> open(String url) async => kIsWeb ? web.open(url) : await _ask<bool>('open', url) ?? false;

  /// False where there is nothing to share with.
  Future<bool> share(String text) async => android ? await _ask<bool>('share', text) ?? false : false;
  Future<bool> canInstall() async => await _ask<bool>('canInstall') ?? false;
  Future<void> askInstall() => _ask<bool>('askInstall');

  /// Has Android itself get a new version, so that it goes on without the app. [about] comes back with [fetched].
  Future<void> fetch({required String url, required String name, required String title, required String about}) =>
      _ask<bool>('fetch', {'url': url, 'name': name, 'title': title, 'about': about});
  Future<Fetched?> fetched() async {
    final m = android ? await _ask<Map<Object?, Object?>>('fetched') : null;
    return m == null
        ? null
        : Fetched(
            m['state'] as String,
            about: m['about'] as String? ?? '',
            path: m['path'] as String? ?? '',
            got: (m['got'] as num? ?? 0).round(),
            total: (m['total'] as num? ?? 0).round(),
          );
  }

  /// What the widget says, whether the phone can put one on its home screen when asked, and asking it.
  Future<void> widget(Map<String, Object?> says) async => android ? _ask<void>('widget', says) : null;
  Future<bool> canPin() async => android && (await _ask<bool>('canPin') ?? false);
  Future<void> pin() => _ask<bool>('pin');

  /// Whether text can be read from pictures.
  static bool get hasPictures => _there || kIsWeb;

  /// Reads a picture on the device: from the "camera", the "gallery", or the one that was "shared" by another app.
  /// Null if none was chosen.
  Future<PictureText?> readPicture(String from) async {
    if (kIsWeb) return web.readPicture(from == 'camera');
    final m = await _ask<Map<Object?, Object?>>('readPicture', from);
    return m == null
        ? null
        : (text: m['text'] as String? ?? '', codes: (m['codes'] as List? ?? const []).cast<String>());
  }

  /// Asks for a folder that Lemad may write to from then on. Null if none was chosen.
  Future<({String folder, String name})?> pickFolder() async {
    final m = android ? await _ask<Map<Object?, Object?>>('pickFolder') : null;
    return m == null ? null : (folder: m['folder'] as String, name: m['name'] as String);
  }

  /// Writes a file into that folder. Of those that begin and end like it, the last few are kept.
  Future<bool> keep(String folder, String name, Uint8List bytes) async =>
      android && (await _ask<bool>('keep', {'folder': folder, 'name': name, 'bytes': bytes}) ?? false);

  /// Hands a file to another app. False where that cannot be done.
  Future<bool> shareFile(String name, String mime, Uint8List bytes) async =>
      android && (await _ask<bool>('shareFile', {'name': name, 'mime': mime, 'bytes': bytes}) ?? false);

  Future<void> unfetch() => _ask<void>('unfetch');
  Future<void> install(String path) => _ask<bool>('install', path);
  Future<int> sdk() async => android ? await _ask<int>('sdk') ?? 0 : 0;
}

/// The text of a picture, and what its QR codes say.
typedef PictureText = ({String text, List<String> codes});

/// How far a new version is: "asked" for, "running", "waiting" for a connection, "done" or "failed".
class Fetched {
  const Fetched(this.state, {required this.about, required this.path, this.got = 0, this.total = 0});
  final String state, about, path;
  final int got, total;
}

/// A button of a notification.
class NoteAction {
  /// Does [act] without opening the app. With a [hint], something can be written first.
  const NoteAction(this.title, {required String this.act, this.hint}) : open = null;

  /// Opens the app at a payload.
  const NoteAction.open(this.title, String this.open) : act = null, hint = null;
  final String title;
  final String? act, open, hint;
  Map<String, String?> toMap() => {'title': title, 'act': act, 'open': open, 'hint': hint};
}

/// What may keep Lemad from hearing of messages while it is closed.
class Health {
  const Health({required this.free, required this.starts, this.caught});

  /// Android does not save battery on it.
  final bool free;

  /// The maker of the phone has a list of apps that may start by themselves, and it can be opened.
  final bool starts;

  /// When Android last handed over a message.
  final DateTime? caught;
}
