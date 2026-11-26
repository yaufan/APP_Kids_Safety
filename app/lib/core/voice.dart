import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Reads out what the helpers say, the questions and the answers, for
/// children who cannot read yet: the phone's own speech in Taiwanese
/// Mandarin, calm and not fast. Parents can turn it off; every line is also
/// on screen.
abstract interface class Voice {
  /// Says [text] (stopping whatever was being said); completes when it has
  /// been said, or was stopped. Only the newest line is said, never after
  /// [stop], and never while the app is in the background.
  Future<void> say(String text);
  Future<void> stop();
}

class SystemVoice implements Voice {
  SystemVoice() {
    _life = AppLifecycleListener(onHide: _hide, onShow: _show);
  }

  late final AppLifecycleListener _life;
  FlutterTts? _tts;
  Future<FlutterTts>? _setUp;
  var _said = 0;

  /// Not null while the app is in the background: lines wait for it, and a
  /// line cut off by the app going away is said again when it is back.
  Completer<void>? _back;

  /// The engine, set up once. Every line waits for the whole set-up, so a
  /// second line asked for while the first is still setting up is neither
  /// said too fast nor stopped by the first one's late stop().
  Future<FlutterTts> _engine() => _setUp ??= () async {
        final tts = _tts = FlutterTts();
        await tts.awaitSpeakCompletion(true);
        await tts.setLanguage('zh-TW');
        await tts.setSpeechRate(0.45);
        await tts.setPitch(1.1);
        return tts;
      }();

  void _hide() {
    _back ??= Completer<void>();
    unawaited(_quiet());
  }

  /// Stops the engine's line (not the turns: the line is said again later).
  Future<void> _quiet() async {
    try {
      await _tts?.stop();
    } catch (_) {}
  }

  void _show() {
    final back = _back;
    _back = null;
    back?.complete();
  }

  /// A newer line (or a stop) while in the background: the lines waiting
  /// wake up and give way to it.
  void _wake() {
    final back = _back;
    if (back == null) return;
    _back = Completer<void>();
    back.complete();
  }

  @override
  Future<void> say(String text) async {
    final turn = ++_said;
    _wake();
    try {
      final tts = await _engine();
      while (true) {
        if (turn != _said || text.trim().isEmpty) return;
        // Nothing is said in the background: the newest line waits.
        final back = _back;
        if (back != null) {
          await back.future;
          continue;
        }
        await tts.stop();
        if (turn != _said) return;
        if (_back != null) continue;
        await tts.speak(text);
        // Cut off by the app going to the background: again when it is back.
        if (_back == null || turn != _said) return;
      }
    } catch (_) {
      // No speech engine (tests, or a phone without one): the words on
      // screen and the pictures are enough.
    }
  }

  @override
  Future<void> stop() async {
    _said++;
    _wake();
    try {
      await _tts?.stop();
    } catch (_) {}
  }

  void dispose() => _life.dispose();
}

class SilentVoice implements Voice {
  const SilentVoice();

  @override
  Future<void> say(String text) async {}

  @override
  Future<void> stop() async {}
}

/// Remembers what was said, and the stops in between (tests).
class RecordingVoice implements Voice {
  final said = <String>[];

  /// The lines and the stops (「⏹」), in order.
  final log = <String>[];

  @override
  Future<void> say(String text) async {
    said.add(text);
    log.add(text);
  }

  @override
  Future<void> stop() async => log.add('⏹');
}
