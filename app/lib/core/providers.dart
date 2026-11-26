import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'game.dart';
import 'sounds.dart';
import 'store.dart';
import 'voice.dart';

/// What time it is (tests and screenshots set it): the play-time limit uses it.
final clockProvider = Provider<DateTime Function()>((ref) => DateTime.now);

final storeProvider = Provider<GameStore>((ref) => MemoryStore());
final savedGameProvider = Provider<Game>((ref) => const Game());
final soundsProvider = Provider<Sounds>((ref) => const SilentSounds());
final voiceProvider = Provider<Voice>((ref) => const SilentVoice());

/// The game; every change is saved straight away.
final gameProvider = NotifierProvider<GameNotifier, Game>(GameNotifier.new);

class GameNotifier extends Notifier<Game> {
  @override
  Game build() => ref.read(savedGameProvider);

  void change(Game Function(Game g) f) {
    final next = f(state);
    if (identical(next, state)) return;
    state = next;
    ref.read(storeProvider).write(next.toJson());
  }

  void settings(Settings Function(Settings s) f) => change((g) => g.copyWith(settings: f(g.settings)));
}

/// When this sitting started: when the app was opened, or (opened again
/// within ten minutes of being closed) as much earlier as the sitting
/// already used ([Sitting]). Restarted when a parent lets play go on, or
/// after ten minutes away from the app; moved on by the time that was not
/// the child's (the parent gate, parent mode, the app in the background).
final sessionStartProvider = NotifierProvider<SessionStart, DateTime>(SessionStart.new);

class SessionStart extends Notifier<DateTime> {
  @override
  DateTime build() {
    final now = ref.read(clockProvider)();
    return ref.read(gameProvider).sitting?.resume(now) ?? now;
  }

  void restart() => state = ref.read(clockProvider)();

  /// Leaves [d] out of the sitting: it starts that much later (never later
  /// than now).
  void pause(Duration d) {
    if (d <= Duration.zero) return;
    final now = ref.read(clockProvider)(), later = state.add(d);
    state = later.isAfter(now) ? now : later;
  }

  /// The phone's clock moved by [d]: the sitting's start moves with it, so
  /// the minutes already played stay as they were.
  void shift(Duration d) => state = state.add(d);
}
