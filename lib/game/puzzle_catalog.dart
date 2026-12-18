import 'dart:convert';
import 'dart:math';

import 'package:flutter/services.dart';

import 'sudoku_game.dart';

enum SudokuDifficulty { easy, medium, hard }

class SudokuCatalog {
  SudokuCatalog._(this._grids) : ids = List.unmodifiable(_grids.keys);

  factory SudokuCatalog.fromJson(String source) {
    final json = jsonDecode(source);
    if (json is! Map<String, dynamic> ||
        json.length != _expectedIds.length ||
        !_expectedIds.every(json.containsKey)) {
      throw const FormatException('Invalid puzzle identifiers');
    }

    return SudokuCatalog._({
      for (final id in _expectedIds) id: _parseGrid(id, json[id]),
    });
  }

  static List<int> _parseGrid(String id, Object? grid) =>
      grid is String && grid.length == 81 && _digits.hasMatch(grid)
      ? List.unmodifiable(grid.codeUnits.map((digit) => digit - 48))
      : throw FormatException('Invalid puzzle grid for $id');

  static final _activeIds = {
    for (final difficulty in SudokuDifficulty.values)
      difficulty: List.generate(
        100,
        (index) =>
            '${difficulty.name}-${(index + 1).toString().padLeft(3, '0')}',
        growable: false,
      ),
  };
  static final _expectedIds = [
    'puzzle-001',
    'puzzle-002',
    'puzzle-003',
    ..._activeIds.values.expand((ids) => ids),
  ];
  static final _digits = RegExp(r'^[0-9]{81}$');

  final Map<String, List<int>> _grids;
  final List<String> ids;
  final _random = Random();

  static Future<SudokuCatalog> load() async => SudokuCatalog.fromJson(
    await rootBundle.loadString('assets/puzzles.json'),
  );

  String dailyId(DateTime day) {
    final date = DateTime.utc(day.year, day.month, day.day);
    // Keep published dates stable if more hard puzzles are added.
    final index = date.difference(DateTime.utc(2026)).inDays % 100;
    return _activeIds[SudokuDifficulty.hard]![index];
  }

  SudokuDifficulty difficultyFor(String puzzleId) =>
      switch (puzzleId.split('-').first) {
        'easy' => SudokuDifficulty.easy,
        'hard' => SudokuDifficulty.hard,
        _ => SudokuDifficulty.medium,
      };

  String nextId(SudokuDifficulty difficulty, String currentId) {
    final options = _activeIds[difficulty]!;
    final current = options.indexOf(currentId);
    return current < 0
        ? options[_random.nextInt(options.length)]
        : options[(current + 1) % options.length];
  }

  SudokuGame newGame([String? puzzleId]) {
    final id = puzzleId ?? ids.first;
    final givens = _grids[id];
    if (givens == null) {
      throw ArgumentError.value(id, 'puzzleId', 'Unknown puzzle');
    }
    return SudokuGame(
      puzzleId: id,
      givens: givens,
      values: givens,
      notes: List.filled(81, 0),
    );
  }
}
