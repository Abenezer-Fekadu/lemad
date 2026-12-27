import 'dart:async';

import 'package:lemad_engine/lemad_engine.dart' show tr;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:local_auth/local_auth.dart';
import 'package:material_ui/material_ui.dart';

import '../data/pin.dart';
import '../platform/native.dart';
import 'charts.dart';
import 'parts.dart';

Future<bool> hasBiometrics() async {
  if (kIsWeb) return false;
  try {
    return (await LocalAuthentication().getAvailableBiometrics()).isNotEmpty;
  } on Object {
    return false;
  }
}

Future<bool> askBiometrics(String reason) async {
  try {
    return await LocalAuthentication().authenticate(localizedReason: reason, biometricOnly: true);
  } on Object {
    return false;
  }
}

/// Covers everything until the PIN or the finger is right.
class Gate extends StatefulWidget {
  const Gate({super.key, required this.child});
  final Widget child;
  @override
  State<Gate> createState() => _GateState();
}

class _GateState extends State<Gate> with WidgetsBindingObserver {
  late bool _locked = context.still.settings.locked;
  bool _covered = false;
  DateTime? _left;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Native.instance.secure(context.still.settings.locked && context.still.settings.secure);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final s = context.still.settings;
    if (state == AppLifecycleState.resumed) {
      final left = _left;
      _left = null;
      if (!s.locked) return _covered ? setState(() => _covered = false) : null;
      setState(() {
        _covered = false;
        if (left != null && DateTime.now().difference(left).inSeconds >= s.lockAfter) _locked = true;
      });
    } else if (s.locked) {
      if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) _left ??= DateTime.now();
      // iOS keeps a picture of the app for its overview.
      if (Native.ios && !_covered) setState(() => _covered = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final locked = _locked && context.model.settings.locked;
    return Stack(
      children: [
        // What is behind must not be reached by a screen reader or a keyboard either.
        ExcludeSemantics(
          excluding: locked,
          child: ExcludeFocus(
            excluding: locked,
            child: TickerMode(enabled: !locked, child: widget.child),
          ),
        ),
        AnimatedSwitcher(
          duration: context.ms(260),
          child: locked
              ? LockScreen(key: const ValueKey('lock'), onOpen: () => setState(() => _locked = false))
              : (_covered
                    ? ColoredBox(
                        key: const ValueKey('cover'),
                        color: context.hues.ground,
                        child: const SizedBox.expand(),
                      )
                    : const SizedBox.shrink()),
        ),
      ],
    );
  }
}

class LockScreen extends StatefulWidget {
  const LockScreen({super.key, required this.onOpen});
  final VoidCallback onOpen;
  @override
  State<LockScreen> createState() => _LockScreenState();
}

class _LockScreenState extends State<LockScreen> {
  String _say = tr('Enter your PIN');
  Timer? _timer;
  Duration _wait = Duration.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _count();
      if (context.still.settings.biometric) _finger();
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _count() {
    if (!mounted) return;
    final until = context.still.lockedUntil;
    final left = until.difference(context.still.now);
    setState(() => _wait = left.isNegative ? Duration.zero : left);
    _timer?.cancel();
    if (!left.isNegative) _timer = Timer(const Duration(milliseconds: 500), _count);
  }

  Future<void> _finger() async {
    if (await askBiometrics(tr('Open Lemad')) && mounted) widget.onOpen();
  }

  Future<bool> _try(String pin) async {
    final m = context.still;
    if (_wait > Duration.zero) return false;
    final ok = hashPin(pin, m.settings.salt!) == m.settings.pin;
    await m.tried(ok);
    if (!mounted) return ok;
    if (ok) {
      widget.onOpen();
    } else {
      setState(() => _say = tr('That is not it'));
      _count();
    }
    return ok;
  }

  @override
  Widget build(BuildContext context) {
    final s = _wait.inSeconds + 1;
    return Material(
      color: context.hues.ground,
      child: SafeArea(
        child: PinPad(
          title: _wait > Duration.zero
              ? tr('Try again in {0}', [
                  s > 90 ? tr('{0} minutes', [(s / 60).ceil()]) : tr('{0} seconds', [s]),
                ])
              : _say,
          enabled: _wait == Duration.zero,
          onPin: _try,
          onBiometric: context.model.settings.biometric ? _finger : null,
        ),
      ),
    );
  }
}

/// Four dots and the digits.
class PinPad extends StatefulWidget {
  const PinPad({super.key, required this.title, required this.onPin, this.onBiometric, this.enabled = true});
  final String title;

  /// False shakes the dots.
  final Future<bool> Function(String pin) onPin;
  final VoidCallback? onBiometric;
  final bool enabled;
  static const length = 4;
  @override
  State<PinPad> createState() => _PinPadState();
}

class _PinPadState extends State<PinPad> with SingleTickerProviderStateMixin {
  String _pin = '';
  bool _busy = false;
  late final _shake = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));

  /// The pad on top gets the keys. They are not left to the focus: a page in a browser has none before it is clicked.
  static final _pads = <_PinPadState>[];

  @override
  void initState() {
    super.initState();
    _pads.add(this);
    HardwareKeyboard.instance.addHandler(_key);
  }

  bool _key(KeyEvent e) {
    if (e is! KeyDownEvent || _pads.last != this) return false;
    final c = e.character;
    if (c != null && RegExp(r'^\d$').hasMatch(c)) {
      _press(c);
      return true;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace) {
      _back();
      return true;
    }
    return false;
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    _pads.remove(this);
    _shake.dispose();
    super.dispose();
  }

  Future<void> _press(String d) async {
    if (_busy || !widget.enabled || _pin.length >= PinPad.length) return;
    HapticFeedback.selectionClick();
    setState(() => _pin += d);
    if (_pin.length < PinPad.length) return;
    _busy = true;
    // Lets the last dot fill first.
    await Future<void>.delayed(const Duration(milliseconds: 90));
    final ok = await widget.onPin(_pin);
    _busy = false;
    if (!mounted) return;
    setState(() => _pin = '');
    if (!ok) {
      HapticFeedback.heavyImpact();
      if (context.moves) _shake.forward(from: 0);
    }
  }

  void _back() {
    if (_pin.isNotEmpty && !_busy) setState(() => _pin = _pin.substring(0, _pin.length - 1));
  }

  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    Widget key(Widget child, VoidCallback? onTap, String label) => Expanded(
      child: Center(
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Material(
            color: onTap == null ? Colors.transparent : h.surface,
            shape: const CircleBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox.square(dimension: 74, child: Center(child: child)),
            ),
          ),
        ),
      ),
    );
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LemadMark(size: 58),
              const SizedBox(height: 20),
              Semantics(
                liveRegion: true,
                child: Text(widget.title, textAlign: TextAlign.center, style: context.text.titleLarge),
              ),
              const SizedBox(height: 22),
              AnimatedBuilder(
                animation: _shake,
                builder: (_, child) => Transform.translate(
                  offset: Offset(
                    (1 - _shake.value) * 11 * (_shake.value == 0 ? 0 : ((_shake.value * 6).floor().isEven ? 1 : -1)),
                    0,
                  ),
                  child: child,
                ),
                child: Semantics(
                  label: tr('{0} of {1} digits', [_pin.length, PinPad.length]),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      for (var i = 0; i < PinPad.length; i++)
                        AnimatedContainer(
                          duration: context.ms(130),
                          width: 15,
                          height: 15,
                          margin: const EdgeInsets.symmetric(horizontal: 9),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: i < _pin.length ? h.accent : Colors.transparent,
                            border: Border.all(color: i < _pin.length ? h.accent : h.soft, width: 1.6),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 30),
              for (final row in const ['123', '456', '789'])
                Padding(
                  padding: const EdgeInsets.only(bottom: 14),
                  child: Row(
                    children: [
                      for (final d in row.split(''))
                        key(
                          Text(
                            d,
                            style: context.text.headlineSmall!.copyWith(fontFamily: context.text.bodyLarge!.fontFamily),
                          ),
                          () => _press(d),
                          d,
                        ),
                    ],
                  ),
                ),
              Row(
                children: [
                  key(
                    widget.onBiometric == null ? const SizedBox() : const Icon(Icons.fingerprint_rounded, size: 30),
                    widget.onBiometric,
                    tr('Use fingerprint or face'),
                  ),
                  key(
                    Text(
                      '0',
                      style: context.text.headlineSmall!.copyWith(fontFamily: context.text.bodyLarge!.fontFamily),
                    ),
                    () => _press('0'),
                    '0',
                  ),
                  key(const Icon(Icons.backspace_rounded, size: 22), _back, tr('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// The turning lines of the card, as a mark.
class LemadMark extends StatelessWidget {
  const LemadMark({super.key, this.size = 64});
  final double size;
  @override
  Widget build(BuildContext context) {
    final h = context.hues;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [h.hero.$1, h.hero.$2]),
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: CustomPaint(painter: Rosette(const Color(0xfff4f8f5))),
    );
  }
}

/// Asks for a new PIN, twice.
class NewPinPage extends StatefulWidget {
  const NewPinPage({super.key});
  @override
  State<NewPinPage> createState() => _NewPinPageState();
}

class _NewPinPageState extends State<NewPinPage> {
  String? _first;
  String _title = tr('Choose a PIN');
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(),
    body: PinPad(
      title: _title,
      onPin: (p) async {
        if (_first == null) {
          setState(() {
            _first = p;
            _title = tr('Enter it again');
          });
          return true;
        }
        if (p != _first) {
          setState(() {
            _first = null;
            _title = tr('They were not the same. Choose a PIN');
          });
          return false;
        }
        Navigator.pop(context, p);
        return true;
      },
    ),
  );
}
