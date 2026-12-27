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

  Future<T?> _ask<T>(String method, [Object? arguments]) async {
    if (!_there) return null;
    try {
      return await _channel.invokeMethod<T>(method, arguments);
    } on MissingPluginException {
      return null;
    }
  }

  Future<void> start() async {
    if (!_there) return;
    _channel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'opened':
          onOpened?.call(call.arguments as String);
        case 'arrived':
          onArrived?.call();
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
  }) => _ask<void>('notify', {
    'id': id,
    'channel': channel,
    'title': title,
    'body': body,
    'payload': payload,
    'bank': bank,
  });
  Future<void> schedule({required bool on, required int minute}) =>
      _ask<void>('schedule', {'on': on, 'minute': minute});
  Future<void> secure(bool on) async => android ? _ask<void>('secure', on) : null;
  Future<void> appSettings() => _ask<bool>('appSettings');
  Future<bool> open(String url) async => kIsWeb ? web.open(url) : await _ask<bool>('open', url) ?? false;

  /// False where there is nothing to share with.
  Future<bool> share(String text) async => android ? await _ask<bool>('share', text) ?? false : false;
  Future<bool> canInstall() async => await _ask<bool>('canInstall') ?? false;
  Future<void> askInstall() => _ask<bool>('askInstall');
  Future<void> install(String path) => _ask<bool>('install', path);
  Future<int> sdk() async => android ? await _ask<int>('sdk') ?? 0 : 0;
  Future<void> done() => _ask<void>('done');
}
