import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku_offline/game/puzzle_catalog.dart';

Map<String, String> publishedPuzzles() => Map<String, String>.from(
  jsonDecode(File('test/fixtures/published-puzzles.json').readAsStringSync())
      as Map,
);

void main() {
  test('all bundled IDs and givens match the published Kotlin baseline', () {
    const asset = 'assets/puzzles.json';
    final expected = publishedPuzzles();
    expect(expected, hasLength(303));
    expect(
      File(asset).existsSync(),
      isTrue,
      reason: 'Catalog asset is missing',
    );
    final actual = jsonDecode(File(asset).readAsStringSync()) as Map;
    expect(actual.keys, orderedEquals(expected.keys));
    expect(actual, expected);
  });

  TestWidgetsFlutterBinding.ensureInitialized();

  test('daily puzzles follow the published 100-day calendar', () async {
    final catalog = await SudokuCatalog.load();
    final dates = {
      DateTime.utc(2025, 12, 31): 'hard-100',
      DateTime.utc(2026, 1, 1): 'hard-001',
      DateTime.utc(2026, 4, 10, 23, 59): 'hard-100',
      DateTime(2026, 4, 11, 0, 1): 'hard-001',
      DateTime.utc(2026, 4, 11, 23, 59): 'hard-001',
    };
    for (final entry in dates.entries) {
      expect(catalog.dailyId(entry.key), entry.value, reason: '${entry.key}');
    }
  });

  test('all published puzzle IDs retain their difficulty', () async {
    final catalog = await SudokuCatalog.load();
    for (final id in ['puzzle-001', 'puzzle-002', 'puzzle-003']) {
      expect(catalog.difficultyFor(id), SudokuDifficulty.medium, reason: id);
    }
    for (final tier in SudokuDifficulty.values) {
      for (var number = 1; number <= 100; number++) {
        final id = '${tier.name}-${number.toString().padLeft(3, '0')}';
        expect(catalog.difficultyFor(id), tier, reason: id);
      }
    }
  });

  test(
    'each difficulty starts in its tier and wraps after 100 puzzles',
    () async {
      final catalog = await SudokuCatalog.load();
      for (final tier in SudokuDifficulty.values) {
        final first = catalog.nextId(tier, 'puzzle-001');
        expect(first, startsWith('${tier.name}-'));
        expect(catalog.ids, contains(first));
        final played = <String>{};
        var current = first;
        for (var index = 0; index < 100; index++) {
          expect(played.add(current), isTrue, reason: current);
          final index = int.parse(current.split('-').last);
          final next = (index % 100 + 1).toString().padLeft(3, '0');
          current = catalog.nextId(tier, current);
          expect(current, '${tier.name}-$next');
        }
        expect(current, first);
      }
    },
  );

  test('unordered JSON cannot change the default or legacy order', () {
    final expected = publishedPuzzles();
    final reordered = Map.fromEntries(expected.entries.toList().reversed);
    final catalog = SudokuCatalog.fromJson(jsonEncode(reordered));
    expect(catalog.ids, orderedEquals(expected.keys));
    expect(catalog.newGame().puzzleId, 'puzzle-001');
  });
}
