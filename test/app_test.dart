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
  MemoryGameStore(this.snapshot);

  String? snapshot;
  String? profile;
  bool failNextProfileRead = false;
  bool failProfileWrites = false;
  int resetCount = 0;

  @override
  Future<String?> readSnapshot() async => snapshot;

  @override
  Future<void> writeSnapshot(String value) async => snapshot = value;

  @override
  Future<void> resetSnapshot(String value) async {
    resetCount++;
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

  testWidgets('undoing the only resumed edit clears the checkpoint', (
    tester,
  ) async {
    final game = catalog.newGame();
    final edited = game.input(game.givens.indexOf(0), 2, noteMode: true);
    final store = MemoryGameStore(encodeGame(edited));
    await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
    await _waitForHome(tester);
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('undo')));
    await tester.pumpAndSettle();

    expect(store.snapshot, encodeGame(game));
    expect((jsonDecode(store.profile!) as Map)['classic'], {
      'puzzleId': null,
      'fingerprint': null,
      'elapsed': 0,
      'mistakes': 0,
      'hints': 2,
    });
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
