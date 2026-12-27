import 'package:cupertino_ui/cupertino_ui.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../data/settings.dart';

class Accent {
  const Accent(this.name, this.light, this.dark, this.hero);
  final String name;
  final Color light, dark;

  /// The two ends of the big card.
  final (Color, Color) hero;
}

const accents = <String, Accent>{
  'highland': Accent('Highland', Color(0xff0e5a43), Color(0xff5fcaa1), (Color(0xff093b2d), Color(0xff10694e))),
  'nile': Accent('Nile', Color(0xff175a94), Color(0xff82baf0), (Color(0xff0c3357), Color(0xff1b629c))),
  'berbere': Accent('Berbere', Color(0xffa2341f), Color(0xfff39a85), (Color(0xff661c10), Color(0xffa83c26))),
  'teff': Accent('Teff', Color(0xff7b5a1e), Color(0xffdfb970), (Color(0xff48330f), Color(0xff826126))),
  'plum': Accent('Plum', Color(0xff6b3a78), Color(0xffd2a6de), (Color(0xff41204b), Color(0xff75428a))),
  'dahlak': Accent('Dahlak', Color(0xff0b6470), Color(0xff6fcbd6), (Color(0xff063c44), Color(0xff107886))),
  'jacaranda': Accent('Jacaranda', Color(0xff5146a8), Color(0xffb7b0f7), (Color(0xff2b2468), Color(0xff6257c4))),
  'rose': Accent('Rose', Color(0xffa02c5d), Color(0xfff59bbd), (Color(0xff5f1535), Color(0xffae3a6b))),
  'slate': Accent('Slate', Color(0xff2b3833), Color(0xffcbd6d0), (Color(0xff17201d), Color(0xff3b4b45))),
};

/// Two typefaces that go together: for titles, and for everything else. Null is the one of the device.
class Typeface {
  const Typeface(this.name, this.title, this.body);
  final String name;
  final String? title, body;
}

const typefaces = <String, Typeface>{
  'lemad': Typeface('Lemad', 'Bricolage', 'Hanken'),
  'soft': Typeface('Soft', 'Nunito', 'Nunito'),
  'classic': Typeface('Classic', 'Fraunces', 'Hanken'),
  'sharp': Typeface('Sharp', 'SpaceGrotesk', 'SpaceGrotesk'),
  'wide': Typeface('Wide', 'Sora', 'Sora'),
  'device': Typeface('Device', null, null),
};

/// The colours of everything that is not a stock widget.
class Hues extends ThemeExtension<Hues> {
  const Hues({
    required this.dark,
    required this.ground,
    required this.surface,
    required this.raised,
    required this.ink,
    required this.soft,
    required this.line,
    required this.accent,
    required this.onAccent,
    required this.hero,
    required this.palette,
    required this.good,
    required this.bad,
  });

  final bool dark;
  final Color ground, surface, raised, ink, soft, line, accent, onAccent, good, bad;
  final (Color, Color) hero;

  /// For categories, in a fixed order that people with colour blindness can tell apart.
  final List<Color> palette;

  Color get inflow => palette[2];
  Color get outflow => palette[1];
  Color get fees => palette[0];
  Color tint(Color c, [double a = .14]) => Color.alphaBlend(c.withValues(alpha: dark ? a * 1.4 : a), surface);

  static const _light = [
    Color(0xff257de0),
    Color(0xfff47230),
    Color(0xff00b894),
    Color(0xfff2a600),
    Color(0xffee7fac),
    Color(0xff008a17),
    Color(0xff6a4ce2),
    Color(0xffec4647),
  ];
  static const _dark = [
    Color(0xff338ced),
    Color(0xffe76624),
    Color(0xff00a888),
    Color(0xffd28e05),
    Color(0xffe24d8b),
    Color(0xff0aac23),
    Color(0xff9887ef),
    Color(0xffeb6263),
  ];

  factory Hues.of(String accent, {required bool dark, bool black = false}) {
    final a = accents[accent] ?? accents.values.first;
    // Everything takes a little of the colour, so that a theme is more than its buttons.
    Color mix(int base, double much) => Color.lerp(Color(base), dark ? a.hero.$2 : a.light, much)!;
    return dark
        ? Hues(
            dark: true,
            ground: black ? Colors.black : mix(0xff0d1010, .07),
            surface: black ? mix(0xff0e1111, .06) : mix(0xff151a1a, .1),
            raised: black ? mix(0xff181d1c, .08) : mix(0xff1f2525, .13),
            ink: const Color(0xffe9efeb),
            soft: const Color(0xff9daaa3),
            line: mix(0xff272d2d, .16),
            accent: a.dark,
            onAccent: const Color(0xff0b1512),
            hero: a.hero,
            palette: _dark,
            good: const Color(0xff4fcf8b),
            bad: const Color(0xffff8f7d),
          )
        : Hues(
            dark: false,
            ground: mix(0xfff6f7f5, .035),
            surface: const Color(0xffffffff),
            raised: mix(0xffeef0ed, .055),
            ink: const Color(0xff13201b),
            soft: const Color(0xff586660),
            line: mix(0xffe5e8e4, .07),
            accent: a.light,
            onAccent: Colors.white,
            hero: a.hero,
            palette: _light,
            good: const Color(0xff0a7a4b),
            bad: const Color(0xffb3321c),
          );
  }

  @override
  Hues copyWith() => this;
  @override
  Hues lerp(Hues? o, double t) {
    if (o == null) return this;
    Color c(Color a, Color b) => Color.lerp(a, b, t)!;
    return Hues(
      dark: t < .5 ? dark : o.dark,
      ground: c(ground, o.ground),
      surface: c(surface, o.surface),
      raised: c(raised, o.raised),
      ink: c(ink, o.ink),
      soft: c(soft, o.soft),
      line: c(line, o.line),
      accent: c(accent, o.accent),
      onAccent: c(onAccent, o.onAccent),
      hero: (c(hero.$1, o.hero.$1), c(hero.$2, o.hero.$2)),
      palette: [for (final (i, p) in palette.indexed) c(p, o.palette[i])],
      good: c(good, o.good),
      bad: c(bad, o.bad),
    );
  }
}

/// For the letters of Amharic and Tigrinya, which none of the typefaces has.
const fallback = ['Ethiopic'];

TextStyle _font(String? family, double size, double weight, Color c, {double height = 1.35, double spacing = 0}) =>
    TextStyle(
      fontFamily: family,
      fontFamilyFallback: fallback,
      fontSize: size,
      fontWeight: FontWeight.values[(weight / 100).round() - 1],
      fontVariations: [FontVariation.weight(weight)],
      color: c,
      height: height,
      letterSpacing: spacing,
    );

extension Styles on TextStyle {
  /// The weight of a variable font.
  TextStyle w(double weight) => copyWith(
    fontWeight: FontWeight.values[(weight / 100).round() - 1],
    fontVariations: [FontVariation.weight(weight)],
  );

  /// Digits of one width, for columns and numbers that change.
  TextStyle get tabular => copyWith(fontFeatures: const [FontFeature.tabularFigures()]);
}

ThemeData themeOf(Settings s, {required bool dark}) {
  final h = Hues.of(s.accent, dark: dark, black: s.look == Look.black);
  final Typeface(:title, :body) = typefaces[s.font] ?? typefaces.values.first;
  final scheme = ColorScheme.fromSeed(seedColor: h.accent, brightness: dark ? Brightness.dark : Brightness.light)
      .copyWith(
        primary: h.accent,
        onPrimary: h.onAccent,
        surface: h.ground,
        onSurface: h.ink,
        onSurfaceVariant: h.soft,
        outline: h.soft,
        outlineVariant: h.line,
        error: h.bad,
        surfaceTint: Colors.transparent,
        primaryContainer: h.tint(h.accent, .16),
        onPrimaryContainer: h.ink,
        secondaryContainer: h.tint(h.accent, .16),
        onSecondaryContainer: h.ink,
        surfaceContainerLowest: h.surface,
        surfaceContainerLow: h.surface,
        surfaceContainer: h.surface,
        surfaceContainerHigh: h.surface,
        surfaceContainerHighest: h.raised,
      );
  final text = TextTheme(
    displayMedium: _font(body, 40, 640, h.ink, height: 1.1, spacing: -1),
    displaySmall: _font(body, 30, 640, h.ink, height: 1.15, spacing: -.6),
    headlineMedium: _font(title, 28, 640, h.ink, height: 1.15, spacing: -.4),
    headlineSmall: _font(title, 22, 640, h.ink, height: 1.2, spacing: -.2),
    titleLarge: _font(title, 18, 620, h.ink, height: 1.25),
    titleMedium: _font(body, 16, 600, h.ink),
    titleSmall: _font(body, 14, 600, h.ink),
    bodyLarge: _font(body, 16, 420, h.ink, height: 1.45),
    bodyMedium: _font(body, 15, 420, h.ink, height: 1.45),
    bodySmall: _font(body, 13, 430, h.soft, height: 1.4),
    labelLarge: _font(body, 15, 600, h.ink),
    labelMedium: _font(body, 13, 560, h.ink),
    labelSmall: _font(body, 12, 500, h.soft),
  );
  final round = RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
  return ThemeData(
    colorScheme: scheme,
    fontFamily: body,
    fontFamilyFallback: fallback,
    textTheme: text,
    scaffoldBackgroundColor: h.ground,
    extensions: [h],
    floatingActionButtonTheme: FloatingActionButtonThemeData(
      backgroundColor: h.accent,
      foregroundColor: h.onAccent,
      elevation: 0,
      highlightElevation: 0,
      shape: round,
      extendedTextStyle: text.labelLarge,
    ),
    dividerTheme: DividerThemeData(color: h.line, thickness: 1, space: 1),
    appBarTheme: AppBarTheme(
      backgroundColor: h.ground,
      foregroundColor: h.ink,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 4,
      titleTextStyle: text.titleLarge,
      systemOverlayStyle: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: round,
        textStyle: text.labelLarge,
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(64, 50),
        shape: round,
        side: BorderSide(color: h.line, width: 1.5),
        foregroundColor: h.ink,
        textStyle: text.labelLarge,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(minimumSize: const Size(48, 48), shape: round, textStyle: text.labelLarge),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: h.raised,
      hintStyle: text.bodyMedium!.copyWith(color: h.soft),
      labelStyle: text.bodyMedium!.copyWith(color: h.soft),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(14), borderSide: BorderSide.none),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(color: h.accent, width: 2),
      ),
    ),
    switchTheme: SwitchThemeData(
      trackOutlineColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.transparent : h.soft,
      ),
      thumbColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? h.onAccent : h.soft),
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: h.surface,
      modalBackgroundColor: h.surface,
      showDragHandle: true,
      dragHandleColor: h.line,
      elevation: 0,
      constraints: const BoxConstraints(maxWidth: 640),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(26))),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: h.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      titleTextStyle: text.headlineSmall,
      contentTextStyle: text.bodyMedium,
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: h.ink,
      contentTextStyle: text.bodyMedium!.copyWith(color: h.ground),
      actionTextColor: h.ground,
      elevation: 0,
      shape: round,
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(color: h.ink, borderRadius: BorderRadius.circular(8)),
      textStyle: text.labelSmall!.copyWith(color: h.ground),
    ),
    splashFactory: InkSparkle.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
        TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}
