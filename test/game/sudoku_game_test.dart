import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku_offline/game/sudoku_game.dart';

const solution =
    '534678912672195348198342567859761423426853791713924856961537284'
    '287419635345286179';

List<int> digits(String board) => board.split('').map(int.parse).toList();

SudokuGame gameWith(List<int> givens) => SudokuGame(
  puzzleId: 'test',
  givens: givens,
  values: givens,
  notes: List.filled(81, 0),
);

void main() {
  test('fixed cells, invalid inputs, and empty undo preserve identity', () {
    final game = gameWith(List.filled(81, 0)..[0] = 5);

    expect(game.input(0, 3, noteMode: false), same(game));
    expect(game.input(0, 3, noteMode: true), same(game));
    expect(game.erase(0), same(game));
    expect(game.input(-1, 3, noteMode: false), same(game));
    expect(game.input(81, 3, noteMode: false), same(game));
    expect(game.input(1, 0, noteMode: false), same(game));
    expect(game.input(1, 10, noteMode: true), same(game));
    expect(game.erase(81), same(game));
    expect(game.erase(1), same(game));
    expect(game.undo(), same(game));
  });

  test('notes toggle and undo restores digits and notes in order', () {
    final game = gameWith(List.filled(81, 0));
    final oneNote = game.input(0, 2, noteMode: true);
    final twoNotes = oneNote.input(0, 9, noteMode: true);

    expect(twoNotes.values[0], 0);
    expect(twoNotes.notes[0], 516);
    expect(twoNotes.input(0, 2, noteMode: true).notes[0], 512);
    expect(twoNotes.erase(0).notes[0], 0);

    final filled = twoNotes.input(0, 4, noteMode: false);
    expect(filled.values[0], 4);
    expect(filled.notes[0], 0);
    expect(filled.input(0, 4, noteMode: false), same(filled));
    expect(filled.input(0, 2, noteMode: true), same(filled));
    expect(filled.undo(), twoNotes);

    final erased = filled.erase(0);
    expect(erased.values[0], 0);
    expect(erased.undo(), filled);
    expect(twoNotes.undo().undo(), game);
  });

  test('reports all duplicate cells across rows, columns, and boxes', () {
    final game = gameWith(List.filled(81, 0));
    final entered = game.input(0, 7, noteMode: false);

    for (final cell in [4, 36, 10]) {
      final conflicting = entered.input(cell, 7, noteMode: false);
      expect(conflicting.conflicts, {0, cell});
      expect(conflicting.erase(cell).conflicts, isEmpty);
    }

    expect(entered.input(40, 7, noteMode: false).conflicts, isEmpty);
    final three = entered
        .input(3, 7, noteMode: false)
        .input(8, 7, noteMode: false);
    expect(three.conflicts, {0, 3, 8});
  });

  test('completed boards block edits and can be reopened by undo', () {
    final solvedDigits = digits(solution);
    final game = gameWith([...solvedDigits.take(80), 0]);
    final wrong = game.input(80, 1, noteMode: false);
    final solved = wrong.input(80, 9, noteMode: false);

    expect(game.isComplete, isFalse);
    expect(wrong.conflicts, contains(80));
    expect(wrong.isComplete, isFalse);
    expect(solved.isComplete, isTrue);
    expect(solved.values, solvedDigits);
    expect(solved.input(80, 1, noteMode: false), same(solved));
    expect(solved.erase(80), same(solved));
    expect(solved.undo(), wrong);
    expect(solved.undo().isComplete, isFalse);
  });
}
