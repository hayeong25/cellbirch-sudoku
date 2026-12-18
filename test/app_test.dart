import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku_offline/game/game_snapshot.dart';
import 'package:sudoku_offline/game/puzzle_catalog.dart';
import 'package:sudoku_offline/main.dart';
import 'package:sudoku_offline/storage/game_store.dart';
import 'package:sudoku_offline/ui/sudoku_screen.dart';

final class MemoryGameStore implements GameStore, GameProfileStore {
  MemoryGameStore(this.snapshot, {this.beforeRead});

  String? snapshot;
  String? profile;
  final Future<void>? beforeRead;
  bool unreadable = false;
  bool failNextProfileRead = false;
  bool failProfileWrites = false;
  bool failProfileWritesAfterBoard = false;
  int resetCount = 0;
  int profileWrites = 0;

  @override
  Future<String?> readSnapshot() async {
    await beforeRead;
    if (unreadable) throw const UnreadableSaveException();
    return snapshot;
  }

  @override
  Future<void> writeSnapshot(String value) async {
    snapshot = value;
    if (failProfileWritesAfterBoard) failProfileWrites = true;
  }

  @override
  Future<void> resetSnapshot(String value) async {
    resetCount++;
    unreadable = false;
    snapshot = value;
  }

  @override
  Future<String?> readProfile() async {
    if (failNextProfileRead) {
      failNextProfileRead = false;
      throw PlatformException(code: 'storage_io');
    }
    return profile;
  }

  @override
  Future<void> writeProfile(String value) async {
    profileWrites++;
    if (failProfileWrites) throw PlatformException(code: 'storage_io');
    profile = value;
  }
}

Future<void> _waitForHome(WidgetTester tester) async {
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

Future<void> _playEasy(WidgetTester tester) async {
  await tester.tap(find.text('Easy'));
  await tester.pump();
  await tester.tap(find.byKey(const ValueKey('new-game-play')));
  await tester.pumpAndSettle();
}

void main() {
  late SudokuCatalog catalog;

  setUp(() {
    catalog = SudokuCatalog.fromJson(
      File('assets/puzzles.json').readAsStringSync(),
    );
  });

  testWidgets('shows entry for 2 seconds before opening home', (tester) async {
    final rasterized = Completer<void>();
    await tester.pumpWidget(
      SudokuApp(
        catalog: catalog,
        store: MemoryGameStore(null),
        firstFrameRasterized: rasterized.future,
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    expect(find.text('Calm logic, anywhere.'), findsOneWidget);
    rasterized.complete();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('Calm logic, anywhere.'));
    await tester.pump(const Duration(milliseconds: 999));
    expect(find.text('Calm logic, anywhere.'), findsOneWidget);
    expect(find.text('Easy'), findsNothing);
    await tester.pump(const Duration(milliseconds: 1));
    await tester.pumpAndSettle();

    expect(find.text('Cellbirch Sudoku'), findsOneWidget);
    expect(find.text('Easy'), findsOneWidget);
    expect(find.text('Continue'), findsNothing);
  });

  testWidgets('shows the installed version on entry and in settings', (
    tester,
  ) async {
    await tester.pumpWidget(
      SudokuApp(
        catalog: catalog,
        store: MemoryGameStore(null),
        appVersion: Future.value('1.2.3'),
      ),
    );
    await tester.pump();
    expect(find.text('v1.2.3'), findsOneWidget);

    await _waitForHome(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('v1.2.3'), findsOneWidget);
  });

  testWidgets('keeps entry visible during a slow initial save read', (
    tester,
  ) async {
    final ready = Completer<void>();
    await tester.pumpWidget(
      SudokuApp(
        catalog: catalog,
        store: MemoryGameStore(null, beforeRead: ready.future),
      ),
    );
    await tester.pump(const Duration(seconds: 3));
    expect(find.text('Calm logic, anywhere.'), findsOneWidget);
    expect(find.text('Loading your puzzle…'), findsNothing);

    ready.complete();
    await tester.pumpAndSettle();
    expect(find.text('NEW GAME'), findsOneWidget);
  });

  testWidgets('opening the app does not write an idle profile', (tester) async {
    final store = MemoryGameStore(encodeGame(catalog.newGame()))
      ..profile = '{"settings":["timer"]}';
    await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
    await _waitForHome(tester);

    expect(store.profileWrites, 0);
    expect(store.profile, '{"settings":["timer"]}');
  });

  testWidgets(
    'startup profile read failure preserves saved data and retry restores it',
    (tester) async {
      final day = DateTime(2020, 1, 1);
      final game = catalog.newGame(catalog.dailyId(day));
      final daily = encodeGame(
        game.input(game.givens.indexOf(0), 2, noteMode: true),
      );
      final storedProfile = jsonEncode({
        'settings': ['timer'],
        'bestTimes': {'easy': 42},
        'dailyDate': day.toIso8601String(),
        'dailySnapshot': daily,
      });
      final store = MemoryGameStore(null)
        ..failNextProfileRead = true
        ..profile = storedProfile;

      await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
      await _waitForHome(tester);
      expect(store.profile, storedProfile);
      expect(find.text('NEW GAME'), findsNothing);
      expect(find.text('Try again'), findsOneWidget);

      await tester.tap(find.text('Try again'));
      await tester.pumpAndSettle();
      expect(find.text('NEW GAME'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      final profile = jsonDecode(store.profile!) as Map<String, dynamic>;
      expect(profile['settings'], ['timer']);
      expect(profile['bestTimes'], {'easy': 42});
      expect(profile['dailySnapshot'], daily);
    },
  );

  testWidgets('settings fits the emulator and scrolls on shorter screens', (
    tester,
  ) async {
    await tester.runAsync(() async {
      final font = FontLoader('Noto Sans KR');
      for (final weight in [400, 600, 700]) {
        font.addFont(rootBundle.load('assets/fonts/NotoSansKR-$weight.ttf'));
      }
      await font.load();
    });
    await tester.binding.setSurfaceSize(const Size(411, 659));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      SudokuApp(catalog: catalog, store: MemoryGameStore(null)),
    );
    await _waitForHome(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    final scroll = find.byType(Scrollable);
    final position = tester.state<ScrollableState>(scroll).position;
    expect(position.maxScrollExtent, 0);
    expect(find.text('Privacy Policy').hitTestable(), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Sound')).dy,
      lessThan(tester.getTopLeft(find.text('Haptics')).dy),
    );
    expect(find.text('Reset Stats').hitTestable(), findsOneWidget);
    final gameplay = find.text('GAMEPLAY');
    Rect panelBounds(Finder label) => tester.getRect(
      find.ancestor(
        of: label,
        matching: find.byWidgetPredicate(
          (widget) => widget is Material && widget.shape is Border,
        ),
      ),
    );
    final gameplayPanel = panelBounds(gameplay);
    final soundPanel = panelBounds(find.text('SOUND & HAPTICS'));
    final privacyPanel = panelBounds(find.text('Privacy Policy'));
    expect(soundPanel.top - gameplayPanel.bottom, 12);
    expect(privacyPanel.top - soundPanel.bottom, 12);
    expect(find.text('How to Play'), findsNothing);

    final autoCheck = find.text('Auto-Check');
    final sound = find.text('Sound');
    EdgeInsetsGeometry rowPadding(Finder label) {
      final row = find.ancestor(of: label, matching: find.byType(InkWell));
      final padding = tester.widget<InkWell>(row).child! as Padding;
      return padding.padding;
    }

    expect(rowPadding(autoCheck), rowPadding(sound));
    expect(rowPadding(autoCheck), rowPadding(find.text('Privacy Policy')));
    for (final label in [
      'Auto-Check',
      'Sound',
      'Haptics',
      'Privacy Policy',
      'Reset Stats',
    ]) {
      expect(tester.widget<Text>(find.text(label)).style?.fontSize, 13);
    }
    expect(
      tester
          .widget<Text>(find.text('Highlight incorrect numbers'))
          .style
          ?.fontSize,
      12,
    );
    final vibrationHeader = find.byWidgetPredicate(
      (widget) =>
          widget is Icon &&
          widget.icon == Icons.vibration_outlined &&
          widget.size == 16,
    );
    expect(tester.widget<Icon>(vibrationHeader).color, const Color(0xFF6FD0A8));
    expect(find.text('Same as the selected digit'), findsOneWidget);

    final beforeDrag = tester.getRect(gameplay);
    await tester.drag(scroll, const Offset(0, 100));
    await tester.pumpAndSettle();
    expect(tester.getRect(gameplay), beforeDrag);

    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpAndSettle();
    expect(position.maxScrollExtent, greaterThan(0));
    await tester.ensureVisible(find.text('Reset Stats'));
    await tester.pumpAndSettle();
    expect(find.text('Reset Stats').hitTestable(), findsOneWidget);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    position.jumpTo(0);

    await tester.binding.setSurfaceSize(const Size(390, 480));
    await tester.pumpAndSettle();
    expect(position.maxScrollExtent, greaterThan(0));
    await tester.drag(scroll, const Offset(0, -600));
    await tester.pumpAndSettle();
    expect(position.pixels, position.maxScrollExtent);
    expect(find.text('Reset Stats').hitTestable(), findsOneWidget);
    expect(find.byType(StretchingOverscrollIndicator), findsNothing);
  });

  testWidgets('keeps a damaged profile until a reset is confirmed', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 180));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final snapshot = encodeGame(catalog.newGame().input(0, 5, noteMode: false));
    final store = MemoryGameStore(snapshot)..profile = '{invalid';
    await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
    await _waitForHome(tester);

    expect(store.profile, '{invalid');
    expect(tester.takeException(), isNull);
    final resetAction = find.text('Reset settings and records');
    await tester.ensureVisible(resetAction);
    await tester.pumpAndSettle();
    expect(resetAction.hitTestable(), findsOneWidget);
    await tester.binding.setSurfaceSize(null);
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset settings and records'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.profile, '{invalid');

    await tester.tap(find.text('Reset settings and records'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('Continue'), findsOneWidget);
    expect(store.profile, isNot('{invalid'));
    expect(store.snapshot, snapshot);
    expect(store.resetCount, 0);
  });

  testWidgets('keeps malformed profile fields until confirmed recovery', (
    tester,
  ) async {
    const damaged = '{"dailyDate":42,"dailySnapshot":false}';
    final classic = encodeGame(catalog.newGame());
    final store = MemoryGameStore(classic)..profile = damaged;
    await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
    await _waitForHome(tester);

    expect(find.text('Reset settings and records'), findsOneWidget);
    expect(store.profileWrites, 0);
    expect(store.profile, damaged);
    await tester.tap(find.text('Reset settings and records'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reset'));
    await tester.pumpAndSettle();
    expect(find.text('NEW GAME'), findsOneWidget);
    expect(store.profile, '{}');
    expect(store.snapshot, classic);
  });

  testWidgets('protects a Daily board assigned to the wrong date', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final classic = encodeGame(catalog.newGame());
    final daily = encodeGame(catalog.newGame('easy-001'));
    final profile = jsonEncode({
      'dailyDate': today.toIso8601String(),
      'dailySnapshot': daily,
    });
    final store = MemoryGameStore(classic)..profile = profile;
    await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
    await _waitForHome(tester);
    final action = find.byKey(const ValueKey('daily-action'));
    await tester.ensureVisible(action);
    await tester.tap(action);
    await tester.pumpAndSettle();

    expect(find.text('Saved progress could not be opened.'), findsOneWidget);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(store.profile, profile);
    expect(store.profileWrites, 0);
    await tester.tap(find.text('Discard saved progress?'));
    await tester.pumpAndSettle();
    expect(store.profile, profile);
    await tester.tap(find.text('Start new puzzle'));
    await tester.pumpAndSettle();
    expect((jsonDecode(store.profile!) as Map)['dailySnapshot'], isNull);
    expect(store.snapshot, classic);
  });

  testWidgets('opens privacy policy directly from settings', (tester) async {
    await tester.pumpWidget(
      SudokuApp(catalog: catalog, store: MemoryGameStore(null)),
    );
    await _waitForHome(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    final privacy = find.text('Privacy Policy');
    expect(privacy, findsOneWidget);
    await tester.ensureVisible(privacy);
    await tester.tap(privacy);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsOneWidget);
    final policy = tester.widget<Text>(
      find.textContaining('This app works offline'),
    );
    expect(policy.data!.split('\n\n'), hasLength(3));
  });

  testWidgets('cancelling the discard flow preserves a saved game', (
    tester,
  ) async {
    final game = catalog.newGame().input(0, 5, noteMode: false);
    final original = encodeGame(game);
    final store = MemoryGameStore(original);
    await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
    await _waitForHome(tester);

    await _playEasy(tester);
    expect(find.text('Start a new game?'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(store.snapshot, original);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    expect(find.bySemanticsLabel(RegExp('Row 1, column 1, 5')), findsOneWidget);
  });

  testWidgets('uses the Stitch palette under both system brightness values', (
    tester,
  ) async {
    addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
    await tester.pumpWidget(
      SudokuApp(catalog: catalog, store: MemoryGameStore(null)),
    );
    await _waitForHome(tester);
    await _playEasy(tester);

    for (final brightness in Brightness.values) {
      tester.platformDispatcher.platformBrightnessTestValue = brightness;
      await tester.pumpAndSettle();
      final context = tester.element(find.byKey(const ValueKey('cell-0')));
      final colors = Theme.of(context).colorScheme;
      expect(colors.brightness, Brightness.dark);
      expect(colors.surface, const Color(0xFF181B20));
      expect(colors.primary, const Color(0xFF6FD0A8));
      final region = tester.widget<AnnotatedRegion<SystemUiOverlayStyle>>(
        find.byType(AnnotatedRegion<SystemUiOverlayStyle>).first,
      );
      expect(region.value.statusBarIconBrightness, Brightness.light);
      expect(region.value.statusBarBrightness, Brightness.dark);
    }
  });

  testWidgets(
    'candidate glyphs grow within the same square at large text sizes',
    (tester) async {
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final game = catalog.newGame().input(0, 2, noteMode: true);
      await tester.pumpWidget(
        SudokuApp(catalog: catalog, store: MemoryGameStore(encodeGame(game))),
      );
      await _waitForHome(tester);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      final candidate = find.descendant(
        of: find.byKey(const ValueKey('cell-0')),
        matching: find.text('2'),
      );
      final standard = tester.widget<Text>(candidate).style!.fontSize!;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      await tester.pumpAndSettle();
      final enlarged = tester.widget<Text>(candidate).style!.fontSize!;
      expect(enlarged, greaterThan(standard));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('a new puzzle can select the same board position', (
    tester,
  ) async {
    await tester.pumpWidget(
      SudokuApp(catalog: catalog, store: MemoryGameStore(null)),
    );
    await _waitForHome(tester);
    await _playEasy(tester);
    final board = find.byType(SudokuScreen);
    final model = tester.widget<SudokuScreen>(board).controller;
    final cell = find.byKey(const ValueKey('cell-0'));
    await tester.tap(cell);
    await tester.pumpAndSettle();
    expect(model.state.selectedCell, 0);

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await _playEasy(tester);
    await tester.tap(find.text('Start New'));
    await tester.pumpAndSettle();
    expect(model.state.selectedCell, isNull);
    await tester.tap(cell);
    await tester.pumpAndSettle();
    expect(model.state.selectedCell, 0);
  });

  testWidgets('late edits require a new discard confirmation', (tester) async {
    final game = catalog.newGame().input(0, 5, noteMode: false);
    final store = MemoryGameStore(encodeGame(game));
    await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
    await _waitForHome(tester);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    final controller = tester
        .widget<SudokuScreen>(find.byType(SudokuScreen))
        .controller;

    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await _playEasy(tester);
    expect(find.text('Start a new game?'), findsOneWidget);

    await controller.select(1, controller.state.session);
    await controller.digit(7, controller.state.session);
    final latest = store.snapshot;
    await tester.tap(find.text('Start New'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Your progress changed.'), findsOneWidget);
    expect(store.snapshot, latest);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.snapshot, latest);
    expect(controller.state.game!.values[1], 7);
  });

  testWidgets('corrupt data is reset only after confirming the reset dialog', (
    tester,
  ) async {
    final store = MemoryGameStore('damaged')..unreadable = true;
    await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
    await _waitForHome(tester);
    expect(find.text('Discard saved progress?'), findsOneWidget);
    await tester.tap(find.text('Discard saved progress?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(store.snapshot, 'damaged');
    expect(store.resetCount, 0);

    await tester.tap(find.text('Discard saved progress?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Start new puzzle'));
    await tester.pumpAndSettle();
    expect(store.resetCount, 1);
    expect(find.text('Easy'), findsOneWidget);
  });

  testWidgets('settings apply to play and survive an app relaunch', (
    tester,
  ) async {
    final store = MemoryGameStore(null);
    final app = SudokuApp(catalog: catalog, store: store);
    await tester.pumpWidget(app);
    await _waitForHome(tester);

    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    final timer = find.text('Timer');
    final semantics = tester.ensureSemantics();
    try {
      await tester.ensureVisible(timer);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(timer),
        isSemantics(hasToggledState: true, isToggled: false),
      );
      await tester.tap(timer);
      await tester.pumpAndSettle();
      expect(
        tester.getSemantics(timer),
        isSemantics(hasToggledState: true, isToggled: true),
      );
    } finally {
      semantics.dispose();
    }
    await tester.tap(find.byTooltip('Back to Home'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app);
    await _waitForHome(tester);
    await _playEasy(tester);
    expect(find.text('00:00'), findsOneWidget);

    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    expect(find.text('Paused'), findsOneWidget);
    await tester.tap(find.text('Resume'));
    await tester.pumpAndSettle();
    expect(find.text('Paused'), findsNothing);
  });

  testWidgets(
    'classic edit restores board and counters if profile flush fails',
    (tester) async {
      final game = catalog.newGame().input(0, 2, noteMode: false);
      final snapshot = encodeGame(game);
      final store = MemoryGameStore(snapshot)
        ..profile = jsonEncode({
          'settings': ['timer'],
          'classic': {
            'puzzleId': game.puzzleId,
            'fingerprint': gameSnapshotFingerprint(snapshot),
            'elapsed': 83,
            'mistakes': 2,
            'hints': 1,
          },
        });
      await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
      await _waitForHome(tester);
      final screen = find.byType(SudokuScreen);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      final controller = tester.widget<SudokuScreen>(screen).controller;
      expect(controller.state.mistakes, 2);
      expect(controller.state.hints, 1);

      store.failProfileWritesAfterBoard = true;
      await controller.hint();
      await tester.pump();
      final editedSnapshot = store.snapshot;
      expect(editedSnapshot, isNot(snapshot));
      expect(controller.state.hints, 0);

      final restarted = MemoryGameStore(editedSnapshot)
        ..profile = store.profile;
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(SudokuApp(catalog: catalog, store: restarted));
      await _waitForHome(tester);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      final loaded = tester.widget<SudokuScreen>(screen);
      expect(encodeGame(loaded.controller.state.game!), editedSnapshot);
      expect(loaded.controller.state.mistakes, 2);
      expect(loaded.controller.state.hints, 0);
      expect(loaded.elapsed, '01:23');
    },
  );

  testWidgets(
    'classic completion recovers its best time after interrupted flush',
    (tester) async {
      final game = catalog.newGame('easy-001');
      final solution = game.solve()!;
      final solved = encodeGame(game.copyWith(values: solution));
      final store = MemoryGameStore(solved)
        ..profile = jsonEncode({
          'bestTimes': {'easy': 95},
          'classic': {
            'puzzleId': game.puzzleId,
            'fingerprint': gameSnapshotFingerprint(encodeGame(game)),
            'elapsed': 45,
          },
          'pendingClassic': {
            'puzzleId': game.puzzleId,
            'fingerprint': gameSnapshotFingerprint(solved),
            'elapsed': 62,
            'mistakes': 1,
            'hints': 0,
          },
        });
      await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
      await _waitForHome(tester);

      expect(find.text('Continue'), findsNothing);
      final persisted = jsonDecode(store.profile!) as Map<String, dynamic>;
      expect(persisted['bestTimes'], {'easy': 62});
      expect(persisted, isNot(contains('pendingClassic')));
      expect(store.snapshot, solved);
    },
  );

  for (final daily in [false, true]) {
    final slot = daily ? 'daily' : 'classic';
    testWidgets('$slot completion ignores elapsed time from another snapshot', (
      tester,
    ) async {
      final game = catalog.newGame(daily ? 'hard-001' : 'easy-001');
      final solved = encodeGame(game.copyWith(values: game.solve()!));
      final day = DateTime(2026, 1, 1).toIso8601String();
      final store = MemoryGameStore(daily ? null : solved)
        ..profile = jsonEncode({
          'bestTimes': {'easy': 95},
          'completedDays': {day: 95},
          if (daily) 'dailyDate': day,
          if (daily) 'dailySnapshot': solved,
          slot: {
            'puzzleId': game.puzzleId,
            'fingerprint': gameSnapshotFingerprint(encodeGame(game)),
            'elapsed': 45,
          },
        });
      await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
      await _waitForHome(tester);

      final persisted = jsonDecode(store.profile!) as Map<String, dynamic>;
      expect(persisted['bestTimes'], {'easy': 95});
      expect(persisted['completedDays'], {day: 95});
      expect(daily ? persisted['dailySnapshot'] : store.snapshot, solved);
    });
  }

  testWidgets('daily completion restores the faster verified time', (
    tester,
  ) async {
    final game = catalog.newGame('hard-001');
    final solved = encodeGame(game.copyWith(values: game.solve()!));
    final day = DateTime(2026, 1, 1).toIso8601String();
    for (final (elapsed, best) in [(45, 45), (105, 95)]) {
      final store = MemoryGameStore(null)
        ..profile = jsonEncode({
          'dailyDate': day,
          'dailySnapshot': solved,
          'completedDays': {day: 95},
          'daily': {
            'puzzleId': game.puzzleId,
            'fingerprint': gameSnapshotFingerprint(solved),
            'elapsed': elapsed,
          },
        });
      await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
      await _waitForHome(tester);

      final persisted = jsonDecode(store.profile!) as Map<String, dynamic>;
      expect(persisted['completedDays'], {day: best});
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('classic metadata keeps the original legacy snapshot fingerprint', (
    tester,
  ) async {
    final game = catalog.newGame();
    final cell = game.givens.indexOf(0);
    final edited = game.input(cell, 2, noteMode: false);
    final snapshot =
        '1|${game.puzzleId}|${edited.values.join()}|${edited.notes.join(',')}|$cell:0:0';
    final fingerprint = gameSnapshotFingerprint(snapshot);
    final store = MemoryGameStore(snapshot)
      ..profile = jsonEncode({
        'settings': ['timer'],
        'activePuzzle': game.puzzleId,
        'activeSnapshot': fingerprint,
        'elapsed': 48,
        'mistakes': 2,
        'hints': 1,
      });

    for (var launch = 0; launch < 2; launch++) {
      await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
      await _waitForHome(tester);
      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();
      final loaded = tester.widget<SudokuScreen>(find.byType(SudokuScreen));
      expect(loaded.controller.state.game, edited);
      expect(loaded.controller.state.mistakes, 2);
      expect(loaded.controller.state.hints, 1);
      expect(loaded.elapsed, '00:48');
      expect(store.snapshot, snapshot);
      await tester.pumpWidget(const SizedBox.shrink());
    }
  });

  testWidgets('sound and haptics emit feedback only while enabled', (
    tester,
  ) async {
    final store = MemoryGameStore(null)..profile = '{"settings":[]}';
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      calls.add(call);
      return null;
    });
    addTearDown(
      () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
    );

    await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
    await _waitForHome(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    for (final setting in ['Sound', 'Haptics']) {
      await tester.ensureVisible(find.text(setting));
      await tester.tap(find.text(setting));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Back to Home'));
    await tester.pumpAndSettle();
    await _playEasy(tester);

    calls.clear();
    await tester.tap(find.byKey(const ValueKey('cell-0')));
    await tester.pumpAndSettle();
    expect(
      calls.map((call) => call.method),
      containsAll(['HapticFeedback.vibrate', 'SystemSound.play']),
    );
    await tester.tap(find.byTooltip('Back'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();
    for (final setting in ['Sound', 'Haptics']) {
      await tester.ensureVisible(find.text(setting));
      await tester.tap(find.text(setting));
      await tester.pumpAndSettle();
    }
    await tester.tap(find.byTooltip('Back to Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    calls.clear();
    await tester.tap(find.byKey(const ValueKey('cell-1')));
    await tester.pumpAndSettle();
    expect(
      calls.map((call) => call.method),
      isNot(
        anyOf(contains('HapticFeedback.vibrate'), contains('SystemSound.play')),
      ),
    );
    expect((jsonDecode(store.profile!) as Map)['settings'], isEmpty);
  });

  testWidgets('stats reset requires confirmation and leaves progress intact', (
    tester,
  ) async {
    final classic = encodeGame(catalog.newGame().input(0, 5, noteMode: false));
    final daily = encodeGame(
      catalog.newGame(catalog.dailyId(DateTime(2021, 2, 28))),
    );
    final store = MemoryGameStore(classic)
      ..profile = jsonEncode({
        'settings': ['timer'],
        'bestTimes': {'easy': 42, 'medium': 61, 'hard': 122},
        'completedDays': {'2021-02-27T00:00:00.000': 37},
        'dailyDate': '2021-02-28T00:00:00.000',
        'dailySnapshot': daily,
      });
    await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
    await _waitForHome(tester);
    await tester.tap(find.byTooltip('Stats'));
    await tester.pumpAndSettle();
    for (final time in ['00:42', '01:01', '02:02']) {
      expect(find.text(time), findsOneWidget);
    }
    await tester.tap(find.byTooltip('Back to Home'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    final reset = find.text('Reset Stats');
    await tester.ensureVisible(reset);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    final saved = jsonDecode(store.profile!) as Map;
    expect(saved['bestTimes'], hasLength(3));
    expect(saved['completedDays'], hasLength(1));

    await tester.tap(find.text('Tap again to confirm'));
    await tester.pumpAndSettle();
    final cleared = jsonDecode(store.profile!) as Map;
    expect(cleared['bestTimes'], isEmpty);
    expect(cleared['completedDays'], isEmpty);
    expect(cleared['settings'], ['timer']);
    expect(cleared['dailySnapshot'], daily);
    expect(store.snapshot, classic);
  });

  testWidgets('settings and record writes can be retried after failure', (
    tester,
  ) async {
    final store = MemoryGameStore(null)
      ..profile = '{"settings":["timer"],"bestTimes":{"easy":42}}';
    await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
    await _waitForHome(tester);
    await tester.tap(find.byTooltip('Settings'));
    await tester.pumpAndSettle();

    final timer = find.text('Timer');
    await tester.ensureVisible(timer);
    store.failProfileWrites = true;
    await tester.tap(timer);
    await tester.pumpAndSettle();
    expect(
      find.text('Settings and records could not be saved.'),
      findsOneWidget,
    );
    expect((jsonDecode(store.profile!) as Map)['settings'], ['timer']);
    store.failProfileWrites = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect((jsonDecode(store.profile!) as Map)['settings'], isEmpty);

    final reset = find.text('Reset Stats');
    await tester.ensureVisible(reset);
    await tester.tap(reset);
    await tester.pumpAndSettle();
    store.failProfileWrites = true;
    await tester.tap(find.text('Tap again to confirm'));
    await tester.pumpAndSettle();
    expect(
      find.text('Settings and records could not be saved.'),
      findsOneWidget,
    );
    expect((jsonDecode(store.profile!) as Map)['bestTimes'], {'easy': 42});
    store.failProfileWrites = false;
    await tester.tap(find.text('Retry'));
    await tester.pumpAndSettle();
    expect((jsonDecode(store.profile!) as Map)['bestTimes'], isEmpty);
  });
}
