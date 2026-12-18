import 'package:flutter/foundation.dart' show listEquals;

import '../storage/game_store.dart' show gameSnapshotFingerprint;
import 'puzzle_catalog.dart';
import 'sudoku_game.dart';

const _snapshotSizeLimit = 4096;
const _maxNoteMask = 1022;
final _decimalDigitPattern = RegExp(r'^\p{Nd}$', unicode: true);

String encodeGame(SudokuGame game) {
  final board =
      '2|${game.puzzleId}|${game.values.join()}|${game.notes.join(',')}';
  final history = game.history
      .map((move) {
        final record = '${move.cell}:${move.value}:${move.notes}';
        return move.groupSize == 1 ? record : '$record:${move.groupSize}';
      })
      .join(',');
  final boardHash = gameSnapshotFingerprint(board);
  final historyHash = _historyHash(board, history);
  return '$board|$boardHash|$historyHash|$history';
}

String _historyHash(String board, String history) =>
    gameSnapshotFingerprint('$board|$history');

SudokuGame? decodeGame(String snapshot, SudokuCatalog catalog) {
  final oversized = snapshot.length > _snapshotSizeLimit;
  if (oversized && !snapshot.startsWith('2|')) return null;

  final source = oversized
      ? snapshot.substring(0, _snapshotSizeLimit)
      : snapshot;
  final parts = source.split('|');
  if (parts.length < 5 || !catalog.ids.contains(parts[1])) return null;
  final board = parts.take(4).join('|');
  if (parts.first != '1' &&
      (parts.first != '2' || gameSnapshotFingerprint(board) != parts[4])) {
    return null;
  }
  final game = catalog.newGame(parts[1]);
  final grid = parts[2];
  final encodedNotes = parts[3].split(',');
  if (grid.length != game.givens.length || encodedNotes.length != grid.length) {
    return null;
  }

  final values = <int>[];
  final notes = <int>[];
  for (var cell = 0; cell < grid.length; cell++) {
    final given = game.givens[cell];
    final value = grid.codeUnitAt(cell) - 48;
    final note = _parseField(encodedNotes[cell]);
    if (note == null ||
        (given != 0 && value != given) ||
        !_validCellState(value, note)) {
      return null;
    }
    values.add(value);
    notes.add(note);
  }

  final restored = game.copyWith(values: values, notes: notes);
  final history = switch (parts) {
    ['1', _, _, _, final records] => _decodeHistory(records, restored, true),
    ['2', _, _, _, _, final hash, final records]
        when !oversized && _historyHash(board, records) == hash =>
      _decodeHistory(records, restored, false),
    _ => null,
  };
  return restored.copyWith(
    history: history ?? const [],
    historyWasDamaged: history == null,
  );
}

List<SudokuMove>? _decodeHistory(String encoded, SudokuGame game, bool legacy) {
  if (encoded.isEmpty) return const [];
  final records = encoded.split(',');
  if (records.length > sudokuHistoryLimit) return null;

  final history = <SudokuMove>[];
  for (final record in records) {
    final fields = record.split(':').map(_parseField).toList();
    final move = switch (fields) {
      [int cell, int value, int notes] => SudokuMove(cell, value, notes),
      [int cell, int value, int notes, int size]
          when !legacy && size >= 2 && size <= sudokuMoveGroupLimit =>
        SudokuMove(cell, value, notes, groupSize: size),
      _ => null,
    };
    if (move == null ||
        move.cell >= game.givens.length ||
        game.givens[move.cell] != 0 ||
        !_validCellState(move.value, move.notes))
      return null;
    history.add(move);
  }

  final values = game.values.toList();
  final notes = game.notes.toList();
  for (var end = history.length; end > 0;) {
    final last = history[end - 1];
    final start = end - last.groupSize;
    if (start < 0) return null;
    final digit = values[last.cell];
    if (last.groupSize > 1 && (digit == 0 || digit == last.value)) {
      return null;
    }
    final bit = 1 << digit;
    final seen = last.groupSize == 1 ? null : {last.cell};
    for (var index = end - 1; index >= start; index--) {
      final move = history[index];
      final value = values[move.cell];
      final note = notes[move.cell];
      if (index == end - 1) {
        final changed = note ^ move.notes;
        if ((changed == 0 && value == move.value) ||
            (note != 0 &&
                (move.value != 0 ||
                    changed == 0 ||
                    changed & (changed - 1) != 0))) {
          return null;
        }
      } else if (move.groupSize != 1 ||
          !seen!.add(move.cell) ||
          !SudokuGame.sharesUnit(last.cell, move.cell) ||
          move.value != 0 ||
          value != 0 ||
          move.notes & bit == 0 ||
          move.notes & ~bit != note) {
        return null;
      }
      values[move.cell] = move.value;
      notes[move.cell] = move.notes;
    }
    if (!values.contains(0) &&
        game.copyWith(values: values).conflicts.isEmpty) {
      return null;
    }
    end = start;
  }
  if (legacy &&
      history.length < sudokuHistoryLimit &&
      (!listEquals(values, game.givens) || notes.any((mask) => mask != 0))) {
    return null;
  }
  return history;
}

bool _validCellState(int value, int notes) =>
    value >= 0 && value <= 9 && notes.isEven && (value == 0 || notes == 0);

// All numeric fields are nonnegative and at most the largest note mask.
// Keep Kotlin's signed decimal spelling, including negative zero.
int? _parseField(String text) {
  if (text.isEmpty) return null;
  final first = text.codeUnitAt(0);
  final negative = first == 45;
  final start = negative || first == 43 ? 1 : 0;
  if (start == text.length) return null;
  var number = 0;
  for (var index = start; index < text.length; index++) {
    final unit = text.codeUnitAt(index);
    final digit = unit >= 48 && unit <= 57 ? unit - 48 : _unicodeDigit(unit);
    if (digit == null) return null;
    number = number * 10 + digit;
    if (number > _maxNoteMask || (negative && number != 0)) return null;
  }
  return number;
}

int? _unicodeDigit(int unit) {
  if (!_decimalDigitPattern.hasMatch(String.fromCharCode(unit))) return null;
  // Kotlin/JVM parses decimal digits by UTF-16 code unit.
  var start = unit;
  while (_decimalDigitPattern.hasMatch(String.fromCharCode(start - 1))) {
    start--;
  }
  return (unit - start) % 10;
}
