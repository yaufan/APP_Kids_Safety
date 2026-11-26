import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safety_team/core/content.dart';
import 'package:safety_team/core/game.dart';
import 'package:safety_team/core/scene.dart';
import 'package:safety_team/core/voice.dart';
import 'package:safety_team/features/level/scene_view.dart';
import 'package:safety_team/features/level/step_panel.dart';
import 'package:safety_team/features/parent/parent_gate.dart';

import 'helpers.dart';

/// A voice that is still talking until the test says it is done.
class SlowVoice extends RecordingVoice {
  Completer<void>? talking;

  @override
  Future<void> say(String text) {
    said.add(text);
    log.add(text);
    final c = talking = Completer<void>();
    return c.future;
  }
}

/// The screens' rules that the 0.1.1 review fixed: play time, the helper's
/// lines, fingers, and parent mode.
void main() {
  testWidgets('time in parent mode is not the child\'s play time', (tester) async {
    final app = await TestApp.start(tester);
    ParentPass.grant();
    app.go('/parent');
    await app.settle(2600);
    expect(app.location, '/parent');
    app.now = app.now.add(const Duration(minutes: 20));
    await app.settle(2600);
    app.go('/');
    await app.settle(2600);
    expect(app.location, '/', reason: '20 minutes setting things up are the parent\'s, not 15 minutes of play');
    app.now = app.now.add(const Duration(minutes: 13));
    await app.settle(2600);
    expect(app.location, '/');
    app.now = app.now.add(const Duration(minutes: 3));
    await app.settle(2600);
    expect(app.location, '/rest', reason: 'the child\'s own 15 minutes are up');
    await app.end();
  });

  testWidgets('a clock moved back does not stretch the play time', (tester) async {
    final app = await TestApp.start(tester);
    app.now = app.now.subtract(const Duration(hours: 2));
    await app.settle(2600);
    app.now = app.now.add(const Duration(minutes: 16));
    await app.settle(2600);
    expect(app.location, '/rest');
    await app.end();
  });

  testWidgets('the next step waits until the helper has said why', (tester) async {
    final voice = SlowVoice();
    final app = await TestApp.start(tester, voice: voice);
    app.go('/level?lv=light');
    await app.settle(900);
    expect(voice.said.last, startsWith('看！對面的小紅人站著'));
    await tapSprite(app, 'light', ms: 300);
    const why = '紅燈的時候車子在走，我們站在路邊等一下。';
    expect(voice.said.last, why);
    await app.settle(2600);
    expect(voice.said.last, why, reason: 'still saying it: not cut off by the next line');
    voice.talking!.complete();
    await app.settle(300);
    expect(voice.said.last, startsWith('布穀布穀！'));

    // A speech engine that never says it is done does not stop the level.
    await tapSprite(app, 'hero', ms: 300);
    expect(voice.said.last, '綠燈亮了，車子停好，我們慢慢走過去。');
    await app.settle(5200);
    expect(voice.said.last, startsWith('小綠人跑得好快'));
    await app.end();
  });

  group('one finger at a time in the picture', () {
    const scene = Scene('road/street', [
      Sprite('leg', '桌腳', Look(null, .3, .8, .1, .2)),
      Sprite('item', '毛巾', Look(null, .2, .3, .1, .1), drag: true),
      Sprite('zone', '水龍頭', Look(null, .8, .3, .15, .15)),
      Sprite('other', '書櫃', Look(null, .8, .8, .1, .1)),
    ]);

    Future<Map<String, List<Object>>> pump(WidgetTester tester, {String? holdTarget}) async {
      final got = <String, List<Object>>{'tap': [], 'drop': [], 'hold': []};
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 400,
              child: SceneView(
                scene: scene,
                states: const {},
                canDrag: (id) => id == 'item',
                allowed: (_, _) => true,
                onTap: (ids) => got['tap']!.add(ids),
                onDrop: (item, zones) => got['drop']!.add('$item→${zones.join(',')}'),
                holdTarget: holdTarget,
                holdSeconds: 1,
                onHold: (s) => got['hold']!.add(s),
              ),
            ),
          ),
        ),
      ));
      return got;
    }

    Offset at(WidgetTester tester, String id) => tester.getCenter(find.byKey(ValueKey('sprite-$id')));

    testWidgets('another finger does not let go of the table leg', (tester) async {
      final got = await pump(tester, holdTarget: 'leg');
      final a = await tester.startGesture(at(tester, 'leg'), pointer: 1);
      await tester.pump(const Duration(milliseconds: 300));
      final b = await tester.startGesture(at(tester, 'other'), pointer: 2);
      await tester.pump(const Duration(milliseconds: 50));
      await b.up();
      await tester.pump(const Duration(milliseconds: 50));
      expect(got['hold'], isEmpty, reason: 'the first finger is still holding');
      await tester.pump(const Duration(milliseconds: 800));
      await tester.pump(const Duration(milliseconds: 300));
      expect(got['hold'], [1.0]);
      await a.up();
      await tester.pump();
      expect(got['hold'], [1.0]);
      expect(got['tap'], isEmpty);
    });

    testWidgets('another finger does not drop or move what is held', (tester) async {
      final got = await pump(tester);
      final a = await tester.startGesture(at(tester, 'item'), pointer: 1);
      await tester.pump();
      final b = await tester.startGesture(at(tester, 'other'), pointer: 2);
      await b.moveBy(const Offset(-30, -10));
      await b.up();
      await tester.pump();
      expect(got['drop'], isEmpty, reason: 'still in the first finger');
      final to = at(tester, 'zone');
      await a.moveTo(to);
      await tester.pump();
      await a.up();
      await tester.pump();
      expect(got['drop'], ['item→zone']);
    });

    testWidgets('a touch the phone takes away is not a tap or a drop', (tester) async {
      final got = await pump(tester);
      final a = await tester.startGesture(at(tester, 'other'), pointer: 1);
      await a.cancel();
      final b = await tester.startGesture(at(tester, 'item'), pointer: 2);
      await b.moveTo(at(tester, 'zone'));
      await b.cancel();
      await tester.pump();
      expect(got['tap'], isEmpty);
      expect(got['drop'], isEmpty);
      final c = await tester.startGesture(at(tester, 'other'), pointer: 3);
      await c.up();
      await tester.pump();
      expect(got['tap'], [
        ['other'],
      ], reason: 'the next touch works');
    });
  });

  testWidgets('a second finger on 「不要！」 does not end the hold', (tester) async {
    final held = <double>[];
    await tester.pumpWidget(ProviderScope(
      child: MaterialApp(home: Scaffold(body: Center(child: HoldButton(label: '不要！', seconds: 1, onHold: held.add)))),
    ));
    final c = tester.getCenter(find.byType(HoldButton));
    final a = await tester.startGesture(c, pointer: 1);
    await tester.pump(const Duration(milliseconds: 400));
    final b = await tester.startGesture(c + const Offset(30, 20), pointer: 2);
    await tester.pump(const Duration(milliseconds: 50));
    await b.up();
    await tester.pump(const Duration(milliseconds: 50));
    expect(held, isEmpty);
    await tester.pump(const Duration(milliseconds: 800));
    await tester.pump(const Duration(milliseconds: 300));
    expect(held, [1.0]);
    await a.up();
    await tester.pump();
    expect(held, [1.0]);
  });

  testWidgets('the last world on cannot be turned off (else a world the parent turned off comes back)', (tester) async {
    final app = await TestApp.start(tester, game: ready.copyWith(settings: const Settings(off: {World.road, World.rescue, World.body})));
    ParentPass.grant();
    app.go('/parent');
    await app.settle(600);
    await tester.scrollUntilVisible(find.byKey(const ValueKey('world-home')), 200, scrollable: find.byType(Scrollable).first);
    await app.settle();
    SwitchListTile tile(World w) => tester.widget<SwitchListTile>(find.byKey(ValueKey('world-${w.name}')));
    expect(tile(World.home).value, isTrue);
    expect(tile(World.home).onChanged, isNull);
    expect(tile(World.road).onChanged, isNotNull);
    await app.end();
  });

  test('the speech engine is set up once, and a line asked for during the set-up is said', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('flutter_tts');
    final calls = <String>[];
    final messenger = TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'awaitSpeakCompletion') await Future<void>.delayed(const Duration(milliseconds: 30));
      final arg = call.arguments;
      calls.add(call.method == 'speak' ? 'speak ${arg is Map ? arg['text'] : arg}' : call.method);
      return 1;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final voice = SystemVoice();
    addTearDown(voice.dispose);
    await Future.wait([voice.say('歡迎'), voice.say('你好')]);
    expect(calls.where((c) => c == 'awaitSpeakCompletion'), hasLength(1), reason: 'set up once');
    expect(calls.last, 'speak 你好', reason: 'the newest line is said and nothing stops it: $calls');
    expect(calls.indexOf('setSpeechRate'), lessThan(calls.indexOf('speak 你好')), reason: 'said at the calm speed');
  });

  group('play time (0.1.2)', () {
    testWidgets('time in the background is not play time', (tester) async {
      final app = await TestApp.start(tester);
      app.now = app.now.add(const Duration(minutes: 10));
      await app.settle(2600);
      await app.background(const Duration(minutes: 6));
      expect(app.location, '/', reason: 'six minutes away are not play: 10 of 15 minutes played');
      app.now = app.now.add(const Duration(minutes: 4));
      await app.settle(2600);
      expect(app.location, '/');
      app.now = app.now.add(const Duration(minutes: 2));
      await app.settle(2600);
      expect(app.location, '/rest');
      await app.end();
    });

    testWidgets('the rest never starts while the app is in the background', (tester) async {
      final app = await TestApp.start(tester);
      app.now = app.now.add(const Duration(minutes: 14));
      await app.settle(2600);
      for (final s in [AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      for (var i = 0; i < 6; i++) {
        app.now = app.now.add(const Duration(minutes: 1));
        await app.settle(2600);
      }
      expect(app.game.restSince, isNull, reason: 'nothing is checked out of sight');
      for (final s in [AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]) {
        tester.binding.handleAppLifecycleStateChanged(s);
      }
      await app.settle(2600);
      expect(app.location, '/', reason: 'still one minute to play');
      await app.background(const Duration(minutes: 10));
      app.now = app.now.add(const Duration(minutes: 14));
      await app.settle(2600);
      expect(app.location, '/', reason: 'ten minutes away was a rest: a new sitting');
      await app.end();
    });

    testWidgets('closed and opened again within ten minutes, the sitting goes on', (tester) async {
      var app = await TestApp.start(tester);
      app.now = app.now.add(const Duration(minutes: 9));
      await app.settle(2600);
      await app.background(Duration.zero);
      final saved = Game.fromJson(app.store.saved);
      final closed = app.now;
      await app.end();
      expect(saved.sitting, isNotNull);

      // Opened again five minutes later: 9 of 15 minutes are used.
      app = await TestApp.start(tester, game: saved, now: closed.add(const Duration(minutes: 5)));
      app.now = app.now.add(const Duration(minutes: 5));
      await app.settle(2600);
      expect(app.location, '/');
      app.now = app.now.add(const Duration(minutes: 1, seconds: 10));
      await app.settle(2600);
      expect(app.location, '/rest');
      await app.end();

      // Opened again ten minutes later: a new sitting.
      app = await TestApp.start(tester, game: saved, now: closed.add(const Duration(minutes: 10)));
      app.now = app.now.add(const Duration(minutes: 14));
      await app.settle(2600);
      expect(app.location, '/');
      await app.end();

      // The clock moved back while it was closed: no extra time.
      app = await TestApp.start(tester, game: saved, now: closed.subtract(const Duration(hours: 2)));
      app.now = app.now.add(const Duration(minutes: 6, seconds: 10));
      await app.settle(2600);
      expect(app.location, '/rest');
      await app.end();
    });

    testWidgets('the time on the parent gate is not play time', (tester) async {
      final app = await TestApp.start(tester);
      app.now = app.now.add(const Duration(minutes: 10));
      await app.settle(2600);
      await app.tapLabel('家長', ms: 2600);
      expect(find.byType(ParentGatePage), findsOneWidget);
      app.now = app.now.add(const Duration(minutes: 4));
      await app.settle(2600);
      await app.tapLabel('取消', ms: 2600);
      app.now = app.now.add(const Duration(minutes: 4));
      await app.settle(2600);
      expect(app.location, '/', reason: '4 minutes at the gate were a grown-up\'s');
      app.now = app.now.add(const Duration(minutes: 2));
      await app.settle(2600);
      expect(app.location, '/rest');
      await app.end();
    });

    testWidgets('the rest survives closing the app, and a clock moved back does not end it', (tester) async {
      var app = await TestApp.start(tester);
      app.now = app.now.add(const Duration(minutes: 16));
      await app.settle(2600);
      expect(app.location, '/rest');
      final saved = Game.fromJson(app.store.saved);
      final rested = app.now;
      await app.end();
      app = await TestApp.start(tester, game: saved, now: rested.add(const Duration(minutes: 30)));
      expect(app.location, '/rest', reason: 'still resting after a restart');
      await app.end();
      app = await TestApp.start(tester, game: saved, now: rested.subtract(const Duration(days: 1)));
      await app.settle(2600);
      expect(app.location, '/rest', reason: 'a clock moved back does not end the rest');
      app.now = app.now.add(const Duration(minutes: 59));
      await app.settle(2600);
      expect(app.location, '/rest');
      app.now = app.now.add(const Duration(minutes: 2));
      await app.settle(2600);
      expect(app.location, '/', reason: 'but it never lasts much more than its hour');
      await app.end();
    });
  });

  group('the back key (0.1.2)', () {
    testWidgets('goes where the screen\'s own back button goes, and never closes the app', (tester) async {
      final app = await TestApp.start(tester);
      Future<void> back(String from, String to) async {
        app.go(from);
        await app.settle(700);
        expect(await tester.binding.handlePopRoute(), isTrue, reason: 'the app stays open on $from');
        await app.settle(700);
        expect(app.location, to, reason: from);
      }

      await back('/', '/');
      await back('/world?w=road', '/');
      await back('/level?lv=light', '/world');
      expect(find.text('馬路世界'), findsWidgets);
      await back('/helmet', '/');
      await back('/intro?lv=bodyLights', '/');
      await back('/setup', '/');
      ParentPass.grant();
      await back('/parent', '/');
      app.change((g) => g.rest(app.now));
      await app.settle(2600);
      expect(app.location, '/rest');
      expect(await tester.binding.handlePopRoute(), isTrue);
      await app.settle(700);
      expect(app.location, '/rest');
      await app.end();
    });

    testWidgets('on the parent gate it only closes the gate', (tester) async {
      final app = await TestApp.start(tester);
      await app.tapLabel('家長', ms: 600);
      expect(find.byType(ParentGatePage), findsOneWidget);
      expect(await tester.binding.handlePopRoute(), isTrue);
      await app.settle(1200);
      expect(find.byType(ParentGatePage), findsNothing);
      expect(app.location, '/');
      await app.end();
    });

    testWidgets('the first start has nowhere to go back to', (tester) async {
      final app = await TestApp.start(tester, game: const Game());
      expect(app.location, '/setup');
      expect(await tester.binding.handlePopRoute(), isTrue);
      await app.settle(700);
      expect(app.location, '/setup');
      await app.end();
    });
  });

  group('the parent\'s pages close by themselves (0.1.2)', () {
    testWidgets('going to the background closes parent mode and the note before 身體世界', (tester) async {
      final app = await TestApp.start(tester);
      ParentPass.grant();
      app.go('/parent');
      await app.settle(700);
      expect(app.location, '/parent');
      await app.background(const Duration(minutes: 1));
      expect(app.location, '/', reason: 'a child opening the app again meets the gate');
      app.go('/parent');
      await app.settle();
      expect(app.location, '/', reason: 'the pass is used up');
      app.go('/intro?lv=bodyLights');
      await app.settle(700);
      expect(app.location, '/intro');
      await app.background(const Duration(minutes: 1));
      expect(app.location, '/');
      await app.end();
    });

    testWidgets('going to the background closes the gate, and an answered gate gives no pass', (tester) async {
      final app = await TestApp.start(tester);
      await app.tapLabel('家長', ms: 600);
      expect(find.byType(ParentGatePage), findsOneWidget);
      await app.background(const Duration(seconds: 30));
      expect(find.byType(ParentGatePage), findsNothing);
      expect(app.location, '/');
      await app.end();
    });

    testWidgets('five minutes without a touch close the gate, parent mode and the note', (tester) async {
      final app = await TestApp.start(tester);
      await app.tapLabel('家長', ms: 600);
      await tester.pump(const Duration(minutes: 4));
      await tester.tap(find.byKey(const ValueKey('gate-key-1')));
      await tester.pump(const Duration(minutes: 4));
      expect(find.byType(ParentGatePage), findsOneWidget, reason: 'a touch starts the five minutes again');
      await tester.pump(const Duration(minutes: 1, seconds: 5));
      await app.settle(1200);
      expect(find.byType(ParentGatePage), findsNothing);

      ParentPass.grant();
      app.go('/parent');
      await app.settle(700);
      await tester.pump(const Duration(minutes: 4));
      await tester.drag(find.byType(Scrollable).first, const Offset(0, -200));
      await tester.pump(const Duration(minutes: 4));
      expect(app.location, '/parent');
      await tester.pump(const Duration(minutes: 1, seconds: 5));
      await app.settle();
      expect(app.location, '/');

      app.go('/intro?lv=bodyLights');
      await app.settle(700);
      await tester.pump(const Duration(minutes: 5, seconds: 5));
      await app.settle();
      expect(app.location, '/');
      await app.end();
    });
  });

  group('the parent gate\'s lock (0.1.2)', () {
    testWidgets('grows from one minute to five, and is still there after the app is closed', (tester) async {
      var app = await TestApp.start(tester);
      await app.tapLabel('家長', ms: 600);
      for (var i = 0; i < 3; i++) {
        await app.answerGate(right: false);
      }
      expect(find.text('請等 60 秒再試'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('gate-key-5')));
      await app.settle();
      expect(find.text('請等 60 秒再試'), findsOneWidget, reason: 'the keys do nothing while it is locked');
      app.now = app.now.add(const Duration(minutes: 1));
      await app.settle(1200);
      expect(find.textContaining('加'), findsOneWidget, reason: 'open again after a minute');
      for (var i = 0; i < 3; i++) {
        await app.answerGate(right: false);
      }
      expect(find.text('請等 5 分鐘再試'), findsOneWidget);
      final saved = Game.fromJson(app.store.saved);
      final at = app.now;
      await app.end();

      app = await TestApp.start(tester, game: saved, now: at.add(const Duration(minutes: 2)));
      await app.tapLabel('家長', ms: 600);
      expect(find.text('請等 3 分鐘再試'), findsOneWidget, reason: 'closing the app does not open the lock');
      app.now = app.now.add(const Duration(minutes: 3));
      await app.settle(1200);
      await app.answerGate();
      expect(app.location, '/parent');
      expect(app.game.gate.locks, 0, reason: 'a right answer starts over');
      await app.end();
    });

    testWidgets('a clock moved back does not make the lock last for ever', (tester) async {
      final app = await TestApp.start(tester);
      await app.tapLabel('家長', ms: 600);
      for (var i = 0; i < 3; i++) {
        await app.answerGate(right: false);
      }
      app.now = app.now.subtract(const Duration(days: 3));
      await app.settle(1200);
      expect(find.textContaining('請等'), findsOneWidget);
      app.now = app.now.add(const Duration(minutes: 1, seconds: 1));
      await app.settle(1200);
      expect(find.textContaining('請等'), findsNothing);
      await app.end();
    });
  });

  testWidgets('a screen left stops its own line, but never the next screen\'s first line', (tester) async {
    final app = await TestApp.start(tester);
    app.go('/world?w=road');
    await app.settle(900);
    final world = app.voice.said.last;
    expect(world, contains('汪汪警察'));
    app.go('/level?lv=light');
    await app.settle(1500);
    final level = app.voice.said.last;
    expect(level, startsWith('看！對面的小紅人站著'));
    expect(app.voice.log.sublist(app.voice.log.lastIndexOf(level)), [level], reason: 'nothing stopped the level\'s first line: ${app.voice.log}');
    ParentPass.grant();
    app.go('/parent');
    await app.settle(1500);
    expect(app.voice.log.last, '⏹', reason: 'parent mode says nothing, so the level\'s line is hushed');
    await app.end();
  });

  group('the voice (0.1.2)', () {
    late List<String> calls;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      calls = [];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (call) async {
        if (call.method == 'awaitSpeakCompletion') await Future<void>.delayed(const Duration(milliseconds: 30));
        final arg = call.arguments;
        calls.add(call.method == 'speak' ? 'speak ${arg is Map ? arg['text'] : arg}' : call.method);
        return 1;
      });
    });

    tearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), null));

    void life(List<AppLifecycleState> states) {
      for (final s in states) {
        TestWidgetsFlutterBinding.instance.handleAppLifecycleStateChanged(s);
      }
    }

    test('nothing is said after stop(), even a line asked for during the set-up', () async {
      final voice = SystemVoice();
      addTearDown(voice.dispose);
      final said = voice.say('歡迎');
      await voice.stop();
      await said;
      expect(calls.where((c) => c.startsWith('speak')), isEmpty, reason: '$calls');
    });

    test('nothing is said in the background; the newest line waits and is said when the app is back', () async {
      final voice = SystemVoice();
      addTearDown(voice.dispose);
      await voice.say('你好');
      life([AppLifecycleState.inactive, AppLifecycleState.hidden, AppLifecycleState.paused]);
      var done = false;
      unawaited(voice.say('舊的').then((_) => done = true));
      final newest = voice.say('新的');
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(calls.where((c) => c.startsWith('speak')), ['speak 你好'], reason: 'nothing out of sight');
      expect(done, isTrue, reason: 'the older line gives way to the newer one');
      life([AppLifecycleState.hidden, AppLifecycleState.inactive, AppLifecycleState.resumed]);
      await newest;
      expect(calls.where((c) => c.startsWith('speak')), ['speak 你好', 'speak 新的']);
    });
  });
}
