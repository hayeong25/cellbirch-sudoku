import 'package:flutter/foundation.dart' show listEquals;

const sudokuHistoryLimit = 200;
const sudokuMoveGroupLimit = 21;

final class SudokuMove {
  const SudokuMove(this.cell, this.value, this.notes, {this.groupSize = 1});

  final int cell;
  final int value;
  final int notes;
  // The last record of a grouped edit counts itself and its preceding peers.
  final int groupSize;

  @override
  bool operator ==(Object other) =>
      other is SudokuMove &&
      cell == other.cell &&
      value == other.value &&
      notes == other.notes &&
      groupSize == other.groupSize;

  @override
  int get hashCode => Object.hash(cell, value, notes, groupSize);
}

final class SudokuGame {
  SudokuGame({
    required this.puzzleId,
    required List<int> givens,
    required List<int> values,
    required List<int> notes,
    List<SudokuMove> history = const [],
    this.historyWasDamaged = false,
  }) : givens = List.unmodifiable(givens),
       values = List.unmodifiable(values),
       notes = List.unmodifiable(notes),
       history = List.unmodifiable(history);

  SudokuGame._(
    this.puzzleId,
    this.givens,
    this.values,
    this.notes,
    this.history,
    this.historyWasDamaged,
  );

  final String puzzleId;
  final List<int> givens;
  final List<int> values;
  final List<int> notes;
  final List<SudokuMove> history;
  final bool historyWasDamaged;

  static const _digits = [1, 2, 3, 4, 5, 6, 7, 8, 9];
  static const _coordinates = [_row, _column, _box];

  static final _units = [
    for (var unit = 0; unit < 9; unit++)
      for (final coordinate in _coordinates)
        [
          for (var cell = 0; cell < 81; cell++)
            if (coordinate(cell) == unit) cell,
        ],
  ];

  static int _row(int cell) => cell ~/ 9;
  static int _column(int cell) => cell % 9;
  static int _box(int cell) => cell ~/ 27 * 3 + _column(cell) ~/ 3;

  static bool sharesUnit(int first, int second) =>
      _coordinates.any((coordinate) => coordinate(first) == coordinate(second));

  Set<int> get conflicts {
    final conflicts = <int>{};
    for (final unit in _units) {
      final seen = List.filled(10, -1);
      for (final cell in unit) {
        final digit = values[cell];
        if (digit == 0) continue;
        final previous = seen[digit];
        if (previous >= 0) {
          conflicts.add(previous);
          conflicts.add(cell);
        }
        seen[digit] = cell;
      }
    }
    return conflicts;
  }

  bool get isComplete => !values.contains(0) && conflicts.isEmpty;

  bool get hasProgress =>
      history.isNotEmpty ||
      !listEquals(values, givens) ||
      notes.any((note) => note != 0);

  SudokuGame input(
    int cell,
    int digit, {
    required bool noteMode,
    bool clearPeerNotes = false,
  }) {
    if (!_canEdit(cell) || digit < 1 || digit > 9) return this;
    if (noteMode && values[cell] != 0) return this;
    return noteMode
        ? _edit(cell, 0, notes[cell] ^ (1 << digit))
        : _edit(cell, digit, 0, clearPeerNotes: clearPeerNotes);
  }

  SudokuGame erase(int cell) => _canEdit(cell) ? _edit(cell, 0, 0) : this;

  SudokuGame undo() {
    if (history.isEmpty) return this;
    final start = history.length - history.last.groupSize;
    final previousValues = values.toList();
    final previousNotes = notes.toList();
    for (var index = history.length - 1; index >= start; index--) {
      final move = history[index];
      previousValues[move.cell] = move.value;
      previousNotes[move.cell] = move.notes;
    }
    return copyWith(
      values: previousValues,
      notes: previousNotes,
      history: history.sublist(0, start),
    );
  }

  List<int>? solve() {
    final board = givens.toList();

    bool fill() {
      var next = -1;
      var options = const <int>[];
      for (var cell = 0; cell < board.length; cell++) {
        if (board[cell] != 0) continue;
        final used = _units
            .where((unit) => unit.contains(cell))
            .expand((unit) => unit)
            .map((peer) => board[peer])
            .toSet();
        final available = _digits
            .where((digit) => !used.contains(digit))
            .toList();
        if (available.isEmpty) return false;
        if (next == -1 || available.length < options.length) {
          next = cell;
          options = available;
          if (options.length == 1) break;
        }
      }
      if (next == -1) return true;
      for (final digit in options) {
        board[next] = digit;
        if (fill()) return true;
      }
      board[next] = 0;
      return false;
    }

    return fill() ? board : null;
  }

  SudokuGame copyWith({
    List<int>? values,
    List<int>? notes,
    List<SudokuMove>? history,
    bool? historyWasDamaged,
  }) => SudokuGame._(
    puzzleId,
    givens,
    values == null ? this.values : List.unmodifiable(values),
    notes == null ? this.notes : List.unmodifiable(notes),
    history == null ? this.history : List.unmodifiable(history),
    historyWasDamaged ?? this.historyWasDamaged,
  );

  bool _canEdit(int cell) =>
      cell >= 0 && cell < givens.length && givens[cell] == 0 && !isComplete;

  SudokuGame _edit(
    int cell,
    int value,
    int noteMask, {
    bool clearPeerNotes = false,
  }) {
    if (values[cell] == value && notes[cell] == noteMask) return this;
    final nextNotes = notes.toList()..[cell] = noteMask;
    final moves = <SudokuMove>[];
    if (clearPeerNotes) {
      final bit = 1 << value;
      for (var peer = 0; peer < notes.length; peer++) {
        if (peer != cell && notes[peer] & bit != 0 && sharesUnit(cell, peer)) {
          moves.add(SudokuMove(peer, 0, notes[peer]));
          nextNotes[peer] &= ~bit;
        }
      }
    }
    moves.add(
      SudokuMove(cell, values[cell], notes[cell], groupSize: moves.length + 1),
    );
    final minimumStart = history.length + moves.length - sudokuHistoryLimit;
    var start = minimumStart <= 0 ? 0 : history.length;
    while (start > 0 && start > minimumStart) {
      final groupStart = start - history[start - 1].groupSize;
      if (groupStart < minimumStart) break;
      start = groupStart;
    }
    return copyWith(
      values: values.toList()..[cell] = value,
      notes: nextNotes,
      history: [...history.skip(start), ...moves],
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SudokuGame &&
          puzzleId == other.puzzleId &&
          listEquals(givens, other.givens) &&
          listEquals(values, other.values) &&
          listEquals(notes, other.notes) &&
          listEquals(history, other.history) &&
          historyWasDamaged == other.historyWasDamaged;

  @override
  int get hashCode => Object.hash(
    puzzleId,
    Object.hashAll(givens),
    Object.hashAll(values),
    Object.hashAll(notes),
    Object.hashAll(history),
    historyWasDamaged,
  );
}
