import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/content.dart';
import '../core/game.dart';
import '../core/providers.dart';
import '../features/base/base_screen.dart';
import '../features/helmet/helmet_screen.dart';
import '../features/intro/body_intro_screen.dart';
import '../features/level/level_screen.dart';
import '../features/parent/parent_gate.dart';
import '../features/parent/parent_screen.dart';
import '../features/rest/rest_screen.dart';
import '../features/setup/setup_screen.dart';
import '../features/world/world_screen.dart';
import 'strings.dart';
import 'theme.dart';

/// The pages: the base (`/`), the first start (`/setup`), a world
/// (`/world?w=road`), a level (`/level?lv=light`), the parent's note before
/// 身體世界 (`/intro?lv=…`), the helmet (`/helmet`), the rest and parent mode.
final routerProvider = Provider<GoRouter>((ref) {
  final resting = ref.read(gameProvider).resting(ref.read(clockProvider)());
  final router = GoRouter(
    initialLocation: resting ? '/rest' : '/',
    // Always start here, whatever page another app asks the phone to open.
    overridePlatformDefaultLocation: true,
    redirect: (_, state) {
      final at = state.matchedLocation;
      final q = state.uri.queryParameters;
      final g = ref.read(gameProvider);
      if (at == '/parent') return ParentPass.take() ? null : '/';
      if (!g.hero.made && at != '/setup' && at != '/rest') return '/setup';
      if (at == '/world') {
        final w = World.values.asNameMap()[q['w']];
        if (w == null || !g.settings.shows(w)) return '/';
      }
      if (at == '/level' || at == '/intro') {
        final lv = Lv.values.asNameMap()[q['lv']];
        if (lv == null || !g.settings.open(lv)) return '/';
        if (at == '/level' && lv.world == World.body && !g.settings.bodyIntroSeen) return '/intro?lv=${lv.name}';
      }
      return null;
    },
    onException: (_, _, router) => router.go('/'),
    routes: [
      GoRoute(path: '/', builder: (_, _) => const BaseScreen()),
      GoRoute(path: '/setup', builder: (_, _) => const SetupScreen()),
      GoRoute(path: '/world', builder: (_, s) => WorldScreen(key: ValueKey(s.uri.toString()), world: World.values.byName(s.uri.queryParameters['w']!))),
      GoRoute(path: '/level', builder: (_, s) => LevelScreen(key: ValueKey('${s.uri}#${s.pageKey.value}'), lv: Lv.values.byName(s.uri.queryParameters['lv']!))),
      GoRoute(path: '/intro', builder: (_, s) => BodyIntroScreen(lv: Lv.values.asNameMap()[s.uri.queryParameters['lv']])),
      GoRoute(path: '/helmet', builder: (_, _) => const HelmetScreen()),
      GoRoute(path: '/rest', builder: (_, _) => const RestScreen()),
      GoRoute(path: '/parent', builder: (_, _) => const ParentScreen()),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class SafetyApp extends ConsumerWidget {
  const SafetyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(gameProvider.select((g) => g.settings));
    ref.read(soundsProvider)
      ..music = settings.music
      ..effects = settings.sounds;
    return MaterialApp.router(
      title: Strings.appName,
      debugShowCheckedModeBanner: false,
      theme: ComicTheme.light(),
      locale: const Locale('zh', 'TW'),
      supportedLocales: const [Locale('zh', 'TW')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
      builder: (_, child) => RestGuard(child: child ?? const SizedBox()),
    );
  }
}

/// Pages that are a grown-up's, not the child's: parent mode and the note
/// before 身體世界. Their time is not play time; they close when the app
/// goes to the background.
bool grownUpPath(String path) => path.startsWith('/parent') || path.startsWith('/intro');

/// Keeps the parent's play time (docs/design.md 「每次玩多久」): when the
/// sitting has gone on for the minutes they set, the helpers go back to the
/// base to rest, the helmet is hung up and the child is sent to try it for
/// real; an hour later (or when a parent says so) play can go on.
/// - The parent gate, parent mode and the parent's note are never stopped,
///   and their time is not play time.
/// - The app in the background is not play time either, and nothing is
///   checked then (a rest never starts out of sight). Away for ten minutes
///   or more counts as a rest: a new sitting.
/// - The sitting is saved ([Sitting]): closed and opened again within ten
///   minutes, it goes on where it was.
/// - A phone clock moved back gives no extra time and does not end a rest.
/// - Going to the background on a grown-up's page goes back to the base, so
///   a child opening the app again meets the parent gate.
class RestGuard extends ConsumerStatefulWidget {
  const RestGuard({super.key, required this.child});

  final Widget child;

  static const check = Duration(seconds: 2);
  static const awayIsRest = Sitting.awayIsRest;

  /// The sitting is saved this often while playing (and when the app goes
  /// to the background).
  static const saveEvery = Duration(seconds: 30);

  @override
  ConsumerState<RestGuard> createState() => _RestGuardState();
}

class _RestGuardState extends ConsumerState<RestGuard> {
  Timer? _timer;
  AppLifecycleListener? _life;

  /// When the app went out of sight (null: in sight).
  DateTime? _away;

  /// When a grown-up's time began (given back to the sitting when it ends).
  DateTime? _parentSince;

  /// The phone's clock when last looked at (to see it moved back), and when
  /// the sitting was last saved.
  DateTime? _lastNow, _savedAt;

  SessionStart get _session => ref.read(sessionStartProvider.notifier);

  GoRouter get _router => ref.read(routerProvider);

  String get _path => _router.state.matchedLocation;

  /// A grown-up is on: the gate, parent mode, the parent's note.
  bool get _grownUp => ParentGatePage.showing || grownUpPath(_path);

  @override
  void initState() {
    super.initState();
    ref.read(sessionStartProvider);
    _lastNow = ref.read(clockProvider)();
    _timer = Timer.periodic(RestGuard.check, (_) => _check());
    _life = AppLifecycleListener(onHide: _hide, onShow: _show);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _life?.dispose();
    super.dispose();
  }

  /// Now. If the phone's clock was moved back since the last look (by hand,
  /// or set by the network), every time kept here moves back with it: the
  /// child's minutes stay as they were and a rest still lasts its hour.
  DateTime _now() {
    final now = ref.read(clockProvider)();
    final last = _lastNow;
    _lastNow = now;
    if (last != null && now.isBefore(last)) {
      final back = now.difference(last);
      _session.shift(back);
      _away = _away?.add(back);
      _parentSince = _parentSince?.add(back);
      _savedAt = _savedAt?.add(back);
      final rest = ref.read(gameProvider).restSince;
      if (rest != null) ref.read(gameProvider.notifier).change((g) => g.copyWith(restSince: rest.add(back)));
    }
    return now;
  }

  void _hide() {
    if (!mounted) return;
    final now = _now();
    _giveBack(now);
    _away = now;
    // A grown-up's page closes (the gate closes itself): a child opening the
    // app again meets the gate.
    ParentPass.take();
    if (grownUpPath(_path)) _router.go('/');
    if (ref.read(gameProvider).restSince == null) _saveSitting(now);
  }

  void _show() {
    if (!mounted) return;
    final now = _now();
    final away = _away;
    _away = null;
    if (away != null) {
      final d = now.difference(away);
      if (d >= RestGuard.awayIsRest) {
        _session.restart();
      } else {
        // A few minutes in the background are not play time.
        _session.pause(d);
      }
    }
    _check();
  }

  /// A grown-up's time is over: the sitting starts that much later.
  void _giveBack(DateTime now) {
    final since = _parentSince;
    if (since == null) return;
    _parentSince = null;
    _session.pause(now.difference(since));
  }

  void _saveSitting(DateTime now) {
    _savedAt = now;
    final used = now.difference(ref.read(sessionStartProvider));
    ref.read(gameProvider.notifier).change((g) => g.copyWith(sitting: Sitting(used.isNegative ? Duration.zero : used, now)));
  }

  void _check() {
    if (!mounted) return;
    final now = _now();
    // Nothing while the app is out of sight (its timer can go on in the
    // background): that time is given back when it comes back.
    if (_away != null) return;
    if (_grownUp) {
      _parentSince ??= now;
      return;
    }
    _giveBack(now);
    final g = ref.read(gameProvider);
    final path = _path;
    final rest = g.restSince;
    if (rest != null) {
      // Saved before a clock was moved back (the app closed meanwhile): the
      // hour starts again from now.
      if (now.isBefore(rest)) ref.read(gameProvider.notifier).change((g) => g.copyWith(restSince: now));
      if (ref.read(gameProvider).resting(now)) {
        if (path != '/rest') _router.go('/rest');
        return;
      }
      ref.read(gameProvider.notifier).change((g) => g.playOn());
      _session.restart();
      if (path == '/rest') _router.go('/');
      return;
    }
    if (path == '/rest') {
      _router.go('/');
      return;
    }
    if (now.difference(ref.read(sessionStartProvider)) >= Duration(minutes: g.settings.minutes)) {
      ref.read(gameProvider.notifier).change((g) => g.rest(now));
      _router.go('/rest');
      return;
    }
    final saved = _savedAt;
    if (saved == null || now.difference(saved) >= RestGuard.saveEvery) _saveSitting(now);
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
