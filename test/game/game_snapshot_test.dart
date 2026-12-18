import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku_offline/game/game_snapshot.dart';
import 'package:sudoku_offline/game/puzzle_catalog.dart';
import 'package:sudoku_offline/game/sudoku_game.dart';

const _board =
    '400806930070090004000504086095040268000380479'
    '047960013162437800030020007700609000';
const _boardHash =
    'c94060f87ea3e0eadc2f96e4aded3f096d3f6143915f11b841dd654c2992c2e8';
const _historyHash =
    'a62060e4c81ef831a0701f5fb7ee4d6210a95d3dec8926f08037bf37a4d78274';
const _moves = '0:0:0,1:0:0';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SudokuCatalog catalog;
  late String v1;
  late String v2;

  setUpAll(() async {
    catalog = await SudokuCatalog.load();
    final notes = List.generate(81, (index) => index == 1 ? 32 : 0).join(',');
    v1 = '1|puzzle-001|$_board|$notes|$_moves';
    v2 = '2|puzzle-001|$_board|$notes|$_boardHash|$_historyHash|$_moves';
  });

  test('a restored digit edit undoes its automatic peer note removals', () {
    final noted = catalog
        .newGame()
        .input(1, 4, noteMode: true)
        .input(1, 9, noteMode: true)
        .input(9, 4, noteMode: true)
        .input(30, 4, noteMode: true);
    final entered = noted.input(0, 4, noteMode: false, clearPeerNotes: true);
    expect(entered.notes[1], 1 << 9);
    expect(entered.notes[9], 0);
    expect(entered.notes[30], 1 << 4);
    expect(entered.undo(), noted);
    expect(decodeGame(encodeGame(entered), catalog)!.undo(), noted);
  });

  test('history trimming preserves or removes entire grouped edits', () {
    final noted = catalog.newGame().input(1, 4, noteMode: true);
    var game = noted.input(0, 4, noteMode: false, clearPeerNotes: true);
    for (var index = 0; index < sudokuHistoryLimit - 3; index++) {
      game = game.input(0, index.isEven ? 5 : 6, noteMode: false);
    }
    game = game.input(0, 7, noteMode: false);
    var restored = decodeGame(encodeGame(game), catalog)!;
    expect(restored, game);
    while (restored.history.length > 2) {
      restored = restored.undo();
    }
    expect(restored.undo(), noted.copyWith(history: []));

    final trimmed = game.input(0, 8, noteMode: false);
    expect(trimmed.history.length, sudokuHistoryLimit - 1);
    expect(decodeGame(encodeGame(trimmed), catalog), trimmed);
  });

  test('invalid grouped records preserve the board and discard history', () {
    final entered = catalog
        .newGame()
        .input(1, 4, noteMode: true)
        .input(0, 4, noteMode: false, clearPeerNotes: true);
    const digit = SudokuMove(0, 0, 0, groupSize: 2);
    final expected = entered.copyWith(history: [], historyWasDamaged: true);
    for (final records in [
      [digit],
      [const SudokuMove(30, 0, 16), digit],
      [const SudokuMove(1, 0, 32), digit],
      [
        const SudokuMove(1, 0, 16),
        const SudokuMove(1, 0, 16),
        const SudokuMove(0, 0, 0, groupSize: 3),
      ],
    ]) {
      final malformed = entered.copyWith(history: records);
      expect(decodeGame(encodeGame(malformed), catalog), expected);
    }
  });

  test('matches snapshots produced by the Kotlin codec in both versions', () {
    const values =
        '020806930070090004000504086095040268000380479'
        '047960013162437800030020007700609000';
    final notes = ['528', ...List.filled(80, '0')].join(',');
    const history = '0:0:0,1:0:0,0:0:512';
    const boardHash =
        '7498762a7fb175ae4a5c326d7fa9156894abd37632d355979da41414c7713c98';
    const historyHash =
        'ec3d5fa78e7b0ff72b6d50815449f2d4e3a975f30bf793b7a4be9706a3069484';
    final kotlinV1 = '1|puzzle-001|$values|$notes|$history';
    final kotlinV2 =
        '2|puzzle-001|$values|$notes|$boardHash|$historyHash|$history';
    final expected = catalog
        .newGame()
        .input(0, 9, noteMode: true)
        .input(1, 2, noteMode: false)
        .input(0, 4, noteMode: true);
    expect(decodeGame(kotlinV1, catalog), expected);
    expect(decodeGame(kotlinV2, catalog), expected);
    expect(encodeGame(expected), kotlinV2);
  });

  test('a changed but structurally valid board fails integrity checking', () {
    expect(
      decodeGame(v2.replaceFirst(_board, '5${_board.substring(1)}'), catalog),
      isNull,
    );
  });

  test('damaged history preserves the board and marks recovery', () {
    final expected = decodeGame(
      v1,
      catalog,
    )!.copyWith(history: [], historyWasDamaged: true);
    expect(
      decodeGame(v2.replaceFirst(_moves, '0:9:0,1:0:0'), catalog),
      expected,
    );
    expect(decodeGame(v2.substring(0, v2.lastIndexOf('|')), catalog), expected);
    expect(decodeGame('$v1|:', catalog), expected);
    expect(
      decodeGame(encodeGame(expected), catalog),
      expected.copyWith(historyWasDamaged: false),
    );
  });

  test('applies the snapshot size limit to both Kotlin formats', () {
    final notes = ['0', '32', ...List.filled(79, '0')].join(',');
    final board = '2|puzzle-001|$_board|$notes';
    final boardHash = sha256.convert(utf8.encode(board));
    final expected = catalog
        .newGame()
        .input(0, 4, noteMode: false)
        .input(1, 5, noteMode: true);
    final recovered = expected.copyWith(history: [], historyWasDamaged: true);

    for (final length in [4096, 4097]) {
      expect(
        decodeGame(v1.padRight(length, 'x'), catalog),
        length == 4097 ? isNull : recovered,
        reason: 'A v1 snapshot of $length UTF-16 code units',
      );
      final zeros = '0' * (length - v2.length);
      final history = '0:0:${zeros}0,1:0:0';
      final historyHash = sha256.convert(utf8.encode('$board|$history'));
      final snapshot = '$board|$boardHash|$historyHash|$history';
      expect(snapshot.length, length);
      expect(
        decodeGame(snapshot, catalog),
        length == 4097 ? recovered : expected,
        reason: 'A verified snapshot of $length UTF-16 code units',
      );
    }
  });

  test('edited givens and invalid note masks fail even with valid hashes', () {
    final game = catalog.newGame();
    final changedGiven = game.values.toList()..[3] = 9;
    expect(
      decodeGame(encodeGame(game.copyWith(values: changedGiven)), catalog),
      isNull,
    );
    for (final mask in [-1, 3, 1024]) {
      final invalidNotes = game.notes.toList()..[0] = mask;
      expect(
        decodeGame(encodeGame(game.copyWith(notes: invalidNotes)), catalog),
        isNull,
      );
    }
    final filledNotes = game.notes.toList()..[3] = 32;
    expect(
      decodeGame(encodeGame(game.copyWith(notes: filledNotes)), catalog),
      isNull,
    );
  });
}
