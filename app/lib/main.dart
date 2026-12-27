import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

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

/// Runs without a screen, for messages that arrive while the app is closed, for the buttons of notifications, and once a
/// day. Android says what there is to do, and stops it when that is done.
@pragma('vm:entry-point')
Future<void> background() async {
  WidgetsFlutterBinding.ensureInitialized();
  DartPluginRegistrant.ensureInitialized();
  // Also if this fails, as Android would wait otherwise.
  final model = AppModel.open().then<AppModel?>((m) async {
    await useLanguage(m.settings.language);
    return m;
  });
  Native.instance.onWork = (task) async {
    try {
      final m = await model;
      if (m == null) return;
      await (task == 'upkeep' ? Updates().upkeep(m) : m.work(task));
    } on Object catch (e, s) {
      debugPrint('$e\n$s');
    }
  };
  await Native.instance.start();
}
