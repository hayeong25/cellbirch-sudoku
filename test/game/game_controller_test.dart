import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku_offline/game/game_controller.dart';
import 'package:sudoku_offline/game/game_snapshot.dart';
import 'package:sudoku_offline/game/puzzle_catalog.dart';
import 'package:sudoku_offline/game/sudoku_game.dart';
import 'package:sudoku_offline/storage/game_store.dart';

final catalog = SudokuCatalog.fromJson(
  File('assets/puzzles.json').readAsStringSync(),
);
final initial = catalog.newGame();
final next = catalog.newGame('puzzle-002');
final blanks = [
  for (var cell = 0; cell < initial.givens.length; cell++)
    if (initial.givens[cell] == 0) cell,
];

class TestStore implements GameStore {
  TestStore([SudokuGame? game]) : snapshot = encodeGame(game ?? initial);

  String? snapshot;
  Object? readError;
  Future<void> Function(String)? beforeWrite;
  final writes = <String>[];
  final resets = <String>[];

  @override
  Future<String?> readSnapshot() async {
    final error = readError;
    if (error != null) throw error;
    return snapshot;
  }

  @override
  Future<void> writeSnapshot(String snapshot) async {
    await beforeWrite?.call(snapshot);
    this.snapshot = snapshot;
    writes.add(snapshot);
  }

  @override
  Future<void> resetSnapshot(String snapshot) async {
    this.snapshot = snapshot;
    resets.add(snapshot);
  }
}

PlatformException ioFailure() => PlatformException(code: 'storage_io');

Future<GameController> create(TestStore store) async {
  final controller = GameController(catalog: catalog, store: store);
  addTearDown(controller.dispose);
  await controller.ready;
  return controller;
}

void main() {
  test(
    'two Daily dates can use the same board without sharing a session',
    () async {
      final store = TestStore();
      final model = await create(store);
      final firstDay = DateTime(2026, 1, 1);
      final secondDay = DateTime(2026, 4, 11);

      await model.newGame(
        initial,
        nextPuzzleId: initial.puzzleId,
        day: firstDay,
      );
      final firstSession = model.state.session;
      expect(model.state.day, firstDay);

      await model.newGame(
        initial,
        nextPuzzleId: initial.puzzleId,
        day: secondDay,
      );
      expect(model.state.day, secondDay);
      expect(model.state.session, firstSession + 1);
      expect(store.writes, [encodeGame(initial), encodeGame(initial)]);
    },
  );

  test('only confirmed unreadable data can be reset', () async {
    final store = TestStore()..readError = ioFailure();
    final model = await create(store);
    expect(model.state.game, isNull);
    expect(model.state.storageError, isTrue);
    expect(model.state.unreadableSave, isFalse);
    await model.resetUnreadable();
    expect(store.resets, isEmpty);

    store.readError = null;
    store.snapshot = 'broken';
    await model.retry();
    expect(model.state.game, isNull);
    expect(model.state.unreadableSave, isTrue);
    expect(store.snapshot, 'broken');
    expect(store.writes, isEmpty);

    await model.resetUnreadable();
    expect(store.resets, [encodeGame(initial)]);
    expect(model.state.game, initial);
    expect(model.state.session, 1);
    expect(model.state.storageError, isFalse);
  });

  test('unshown edits require a fresh replacement confirmation', () async {
    final start = Completer<void>();
    final release = Completer<void>();
    final store = TestStore()
      ..beforeWrite = (_) {
        if (!start.isCompleted) start.complete();
        return release.future;
      };
    final model = await create(store);
    final cell = blanks.first;
    await model.select(cell);
    final editing = model.digit(3);
    await start.future;
    final session = model.state.session;
    final replacing = model.newGame(
      model.state.game!,
      session: session,
      nextPuzzleId: next.puzzleId,
    );
    release.complete();
    await Future.wait([editing, replacing]);

    final first = model.state.puzzleReplacement!;
    final edited = initial.input(cell, 3, noteMode: false);
    expect(first.expected, edited);
    expect(store.writes, [encodeGame(edited)]);
    await model.digit(5, session);
    await model.confirmPuzzleReplacement(first, session);
    final second = model.state.puzzleReplacement!;
    expect(second, isNot(same(first)));
    await model.confirmPuzzleReplacement(first, session);
    expect(model.state.puzzleReplacement, same(second));
    await model.confirmPuzzleReplacement(second, session);
    expect(model.state.game, next);
    expect(model.state.session, session + 1);
    expect(model.state.puzzleReplacement, isNull);
    expect(store.writes, [
      encodeGame(edited),
      encodeGame(edited.input(cell, 5, noteMode: false)),
      encodeGame(next),
    ]);
  });

  test('confirm consumes the token before its only write completes', () async {
    final edited = initial.input(blanks.first, 3, noteMode: false);
    final start = Completer<void>();
    final release = Completer<void>();
    final store = TestStore(edited)
      ..beforeWrite = (_) {
        if (!start.isCompleted) start.complete();
        return release.future;
      };
    final model = await create(store);
    final session = model.state.session;
    await model.newGame(initial, session: session, nextPuzzleId: next.puzzleId);
    final request = model.state.puzzleReplacement!;
    final confirmed = model.confirmPuzzleReplacement(request, session);
    await start.future;
    expect(model.state.game, edited);
    expect(model.state.replacingPuzzle, isTrue);
    expect(model.state.puzzleReplacement, isNull);
    final duplicate = model.confirmPuzzleReplacement(request, session);
    final dismiss = model.dismissPuzzleReplacement(request, session);
    release.complete();
    await Future.wait([confirmed, duplicate, dismiss]);
    expect(store.writes, [encodeGame(next)]);
    expect(model.state.session, session + 1);
    expect(model.state.replacingPuzzle, isFalse);
  });

  test('queued edits cannot change a just completed puzzle', () async {
    const solution =
        '451876932678293154923514786395741268216385479847962513162437895539128647784659321';
    final cell = blanks.first;
    final digits = solution.codeUnits.map((digit) => digit - 48).toList();
    final almost = initial.copyWith(values: digits..[cell] = 0);
    final store = TestStore(almost);
    final model = await create(store);
    await model.select(cell);
    final digit = int.parse(solution[cell]);
    await model.digit(digit % 9 + 1);
    await model.undo();
    expect(model.state.game, almost);
    store.writes.clear();

    final writing = Completer<void>();
    final release = Completer<void>();
    store.beforeWrite = (_) async {
      if (!writing.isCompleted) {
        writing.complete();
        await release.future;
      }
    };
    final finish = model.digit(digit);
    await writing.future;
    final queued = [model.digit(2), model.erase(), model.undo()];
    release.complete();
    await Future.wait([finish, ...queued]);
    await model.undo();

    final completed = almost.input(cell, digit, noteMode: false);
    expect(model.state.game, completed);
    expect(model.state.game!.isComplete, isTrue);
    expect(model.state.canContinue, isFalse);
    expect(store.writes, [encodeGame(completed)]);
  });

  test(
    'retries the same candidate and replays queued edits exactly once',
    () async {
      final start = Completer<void>();
      final release = Completer<void>();
      final store = TestStore();
      final submitted = <String>[];
      store.beforeWrite = (snapshot) async {
        submitted.add(snapshot);
        if (submitted.length == 1) {
          start.complete();
          await release.future;
        }
        if ([1, 2, 4].contains(submitted.length)) throw ioFailure();
      };
      final model = await create(store);
      await model.select(blanks[0]);
      final firstEdit = model.digit(2);
      await start.future;
      final rest = Future.wait([
        model.select(blanks[1]),
        model.toggleNotes(),
        model.digit(5),
        model.select(blanks[2]),
        model.toggleNotes(),
        model.digit(3),
      ]);
      release.complete();
      await firstEdit;
      await rest;
      expect(model.state.game, initial);
      expect(model.state.storageError, isTrue);
      await model.resetUnreadable();
      expect(store.resets, isEmpty);
      await model.retry();
      expect(model.state.storageError, isTrue);
      expect(store.writes, isEmpty);
      await model.retry();
      final first = initial.input(blanks[0], 2, noteMode: false);
      final second = first.input(blanks[1], 5, noteMode: true);
      final third = second.input(blanks[2], 3, noteMode: false);
      expect(model.state.storageError, isTrue);
      expect(store.writes, [encodeGame(first)]);
      await model.retry();
      expect(store.writes, [
        encodeGame(first),
        encodeGame(second),
        encodeGame(third),
      ]);
      expect(submitted, [
        encodeGame(first),
        encodeGame(first),
        encodeGame(first),
        encodeGame(second),
        encodeGame(second),
        encodeGame(third),
      ]);
      expect(model.state.game, third);
      expect(model.state.selectedCell, blanks[2]);
      expect(model.state.noteMode, isFalse);
      expect(model.state.storageError, isFalse);
    },
  );

  test('retrying a replacement drops queued old-session actions', () async {
    final store = TestStore();
    var attempts = 0;
    store.beforeWrite = (_) async {
      if (++attempts == 1) throw ioFailure();
    };
    final model = await create(store);
    final session = model.state.session;
    await model.newGame(initial, session: session);
    await model.select(blanks.first, session);
    await model.toggleNotes(session);
    await model.digit(8, session);
    await model.retry();
    expect(store.writes, [encodeGame(next)]);
    expect(model.state.session, session + 1);
    expect(model.state.selectedCell, isNull);
    expect(model.state.noteMode, isFalse);
    final cell = next.givens.indexOf(0);
    await model.select(cell, model.state.session);
    await model.digit(8, model.state.session);
    expect(model.state.game, next.input(cell, 8, noteMode: false));
  });

  test(
    'disposal lets the active write settle without publishing or replay',
    () async {
      final started = Completer<void>();
      final release = Completer<void>();
      final store = TestStore()
        ..beforeWrite = (_) async {
          if (!started.isCompleted) started.complete();
          await release.future;
        };
      final model = GameController(catalog: catalog, store: store);
      await model.ready;
      var notifications = 0;
      model.addListener(() => notifications++);
      await model.select(blanks.first);
      final writing = model.digit(3);
      await started.future;
      final later = model.digit(8);
      model.dispose();
      release.complete();
      await Future.wait([writing, later]);

      final persisted = initial.input(blanks.first, 3, noteMode: false);
      expect(store.writes, [encodeGame(persisted)]);
      expect(store.snapshot, encodeGame(persisted));
      expect(model.state.game, initial);
      expect(notifications, 1);
    },
  );
}
