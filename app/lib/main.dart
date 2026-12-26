import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import 'data/model.dart';
import 'platform/native.dart';
import 'platform/updates.dart';
import 'ui/app.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (!kIsWeb) SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks(['Hanken Grotesk'], await rootBundle.loadString('assets/fonts/HankenGrotesk-OFL.txt'));
    yield LicenseEntryWithLineBreaks(['Bricolage Grotesque'], await rootBundle.loadString('assets/fonts/BricolageGrotesque-OFL.txt'));
  });
  final model = await AppModel.open();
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
    await model.takeArrived();
    if (arguments.firstOrNull == 'daily') {
      await model.catchUp();
      final updates = Updates();
      if (model.settings.autoExtractors) await updates.updatePack(model);
      await model.tellDay();
      if (model.settings.autoUpdate) {
        await updates.check(quiet: true);
        if (updates.state == UpdateState.available) {
          await Native.instance.notify(id: 4, channel: 'updates', title: 'Lemad ${updates.release!.version} is here', body: 'Tap to install it.', payload: 'update');
        }
      }
    }
  } on Object catch (e, s) {
    debugPrint('$e\n$s');
  } finally {
    await Native.instance.done();
  }
}
