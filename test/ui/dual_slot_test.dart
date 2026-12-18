import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku_offline/game/game_snapshot.dart';
import 'package:sudoku_offline/game/puzzle_catalog.dart';
import 'package:sudoku_offline/main.dart';
import 'package:sudoku_offline/storage/game_store.dart';
import 'package:sudoku_offline/ui/sudoku_screen.dart';

final class _MemoryGameStore implements GameStore, GameProfileStore {
  String? _snapshot;
  String? _profile;

  @override
  Future<String?> readSnapshot() async => _snapshot;

  @override
  Future<void> writeSnapshot(String snapshot) async => _snapshot = snapshot;

  @override
  Future<void> resetSnapshot(String snapshot) => writeSnapshot(snapshot);

  @override
  Future<String?> readProfile() async => _profile;

  @override
  Future<void> writeProfile(String profile) async => _profile = profile;
}

const _classicPlay = ValueKey('new-game-play');
final _board = find.byType(SudokuScreen);
final _startNew = find.text('Start New');

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openApp(
  WidgetTester tester,
  SudokuCatalog catalog,
  _MemoryGameStore store,
) async {
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pumpWidget(SudokuApp(catalog: catalog, store: store));
  await tester.pump(const Duration(seconds: 2));
  await tester.pumpAndSettle();
}

Future<void> _home(WidgetTester tester) => _tap(tester, find.byTooltip('Back'));

MaterialLocalizations _localizations(WidgetTester tester) =>
    MaterialLocalizations.of(tester.element(find.byKey(_classicPlay)));

Future<void> _playDaily(WidgetTester tester, DateTime day) async {
  final month = '${day.year}.${day.month.toString().padLeft(2, '0')}';
  if (find.text(month).evaluate().isEmpty) {
    await _tap(tester, find.byTooltip('Previous month'));
  }
  await _tap(
    tester,
    find.bySemanticsLabel(_localizations(tester).formatFullDate(day)),
  );
  await _tap(tester, find.byKey(const ValueKey('daily-action')));
}

({String snapshot, int hints, String? level, String? number}) _progress(
  WidgetTester tester,
) {
  final screen = tester.widget<SudokuScreen>(_board);
  return (
    snapshot: encodeGame(screen.state.game!),
    hints: screen.hints,
    level: screen.levelLabel,
    number: screen.puzzleLabel,
  );
}

void main() {
  late SudokuCatalog catalog;

  setUp(() {
    catalog = SudokuCatalog.fromJson(
      File('assets/puzzles.json').readAsStringSync(),
    );
  });

  testWidgets(
    'classic and daily resume after restart and replace independently',
    (tester) async {
      final store = _MemoryGameStore();
      final today = DateUtils.dateOnly(DateTime.now());
      final older = DateTime(today.year, today.month, 0);
      await _openApp(tester, catalog, store);

      await _tap(tester, find.byKey(_classicPlay));
      await _tap(tester, find.byKey(const ValueKey('hint')));
      final classic = _progress(tester);
      expect(classic.hints, 1);
      await _home(tester);

      await _playDaily(tester, older);
      expect(_startNew, findsNothing);
      expect(_progress(tester).hints, 2);
      await _tap(tester, find.byKey(const ValueKey('hint')));
      final daily = _progress(tester);
      expect(daily.level, 'Daily');
      expect(daily.hints, 1);
      await _home(tester);

      await _openApp(tester, catalog, store);
      await _tap(tester, find.text('Continue').first);
      expect(_progress(tester), classic);
      await _home(tester);
      await _playDaily(tester, older);
      expect(_startNew, findsNothing);
      expect(_progress(tester), daily);
      await _home(tester);

      await _tap(tester, find.text('Easy'));
      await _tap(tester, find.byKey(_classicPlay));
      await _tap(tester, _startNew);
      final replacement = _progress(tester);
      expect(replacement.level, 'Easy');
      expect(replacement.snapshot, isNot(classic.snapshot));
      await _home(tester);
      await _playDaily(tester, older);
      expect(_progress(tester), daily);
      await _home(tester);

      await _playDaily(tester, older.subtract(const Duration(days: 1)));
      await _tap(tester, _startNew);
      final replacementDaily = _progress(tester);
      expect(replacementDaily.level, 'Daily');
      expect(replacementDaily.number, isNot(daily.number));
      expect(replacementDaily.hints, 2);
      await _home(tester);
      await _tap(tester, find.text('Continue').first);
      expect(_progress(tester), replacement);
    },
  );
}
