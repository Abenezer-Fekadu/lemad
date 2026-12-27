import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'package:lemad_engine/lemad_engine.dart' show tr;

import 'data/language.dart';
import 'data/model.dart';
import 'platform/native.dart';
import 'platform/updates.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  LicenseRegistry.addLicense(() async* {
    const fonts = {
      'Hanken Grotesk': 'HankenGrotesk',
      'Bricolage Grotesque': 'BricolageGrotesque',
      'Nunito': 'Nunito',
      'Fraunces': 'Fraunces',
      'Space Grotesk': 'SpaceGrotesk',
      'Sora': 'Sora',
      'Noto Sans Ethiopic': 'NotoSansEthiopic',
    };
    for (final MapEntry(key: name, value: file) in fonts.entries) {
      yield LicenseEntryWithLineBreaks([name], await rootBundle.loadString('assets/fonts/$file-OFL.txt'));
    }
  });
  final model = await AppModel.open();
  await useLanguage(model.settings.language);
  runApp(LemadApp(model: model, updates: Updates()));
}

/// Runs without a screen when a message arrives while the app is closed, and once a day.
@pragma('vm:entry-point')
Future<void> background(List<String> arguments) async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  try {
    final model = await AppModel.open();
    if (!model.settings.onboarded) return;
    await useLanguage(model.settings.language);
    await model.takeArrived();
    if (arguments.firstOrNull == 'daily') {
      await model.catchUp();
      final updates = Updates();
      if (model.settings.autoExtractors) await updates.updatePack(model);
      await model.tellDay();
      if (model.settings.autoUpdate) {
        await updates.check(quiet: true);
        if (updates.state == UpdateState.available) {
          await Native.instance.notify(
            id: 4,
            channel: 'updates',
            title: tr('Lemad {0} is here', [updates.release!.version]),
            body: tr('Tap to install it.'),
            payload: 'update',
          );
        }
      }
    }
  } on Object catch (e, s) {
    debugPrint('$e\n$s');
  } finally {
    await Native.instance.done();
  }
}
