import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:sudoku_offline/game/puzzle_catalog.dart';
import 'package:sudoku_offline/ui/stitch_home.dart';
import 'package:sudoku_offline/ui/stitch_secondary.dart';
import 'package:sudoku_offline/ui/sudoku_dialogs.dart';
import 'package:sudoku_offline/ui/sudoku_viewport.dart';

void main() {
  testWidgets('daily dates expose progress to assistive technology', (
    tester,
  ) async {
    final today = DateUtils.dateOnly(DateTime.now());
    final solved = DateTime(today.year, today.month, 0);
    final inProgress = DateTime(solved.year, solved.month, solved.day - 1);
    final semantics = tester.ensureSemantics();
    try {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: _home(
              canContinue: false,
              onContinue: () {},
              onPlay: (_) {},
              currentDaily: inProgress,
              completedDays: {solved: '04:52'},
            ),
          ),
        ),
      );

      final localizations = MaterialLocalizations.of(
        tester.element(find.text('DAILY')),
      );
      String stateOf(DateTime day) => tester
          .getSemantics(
            find.bySemanticsLabel(localizations.formatFullDate(day)),
          )
          .value;

      expect(stateOf(inProgress), 'In progress');
      expect(stateOf(solved), 'Solved, 04:52');
      await tester.tap(find.byTooltip('Next month'));
      await tester.pumpAndSettle();
      expect(stateOf(today), 'Today');
    } finally {
      semantics.dispose();
    }
  });

  testWidgets('large daily picker selects past dates and reports progress', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(411, 659));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final today = DateTime(2026, 5, 12);
    var now = today;
    final ongoing = DateTime(2026, 5, 10);
    final solved = DateTime(2026, 4, 30);
    DateTime? played;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: _home(
            canContinue: true,
            onContinue: () {},
            onPlay: (_) {},
            now: () => now,
            currentDaily: ongoing,
            completedDays: {solved: '04:52'},
            onDaily: (date) => played = date,
          ),
        ),
      ),
    );
    final opener = find.byTooltip('Choose daily date');
    expect(tester.getSize(opener), const Size.square(kMinInteractiveDimension));
    final dialog = find.byType(Dialog);
    Finder inside(Finder finder) =>
        find.descendant(of: dialog, matching: finder);
    String dateLabel(DateTime day) =>
        MaterialLocalizations.of(tester.element(dialog)).formatFullDate(day);

    await tester.tap(opener);
    await tester.pumpAndSettle();
    expect(find.text('Play a daily puzzle'), findsOneWidget);
    expect(inside(find.text('In progress')), findsOneWidget);
    expect(
      inside(find.text(dateLabel(today.add(const Duration(days: 1))))),
      findsNothing,
    );
    final next = inside(find.byTooltip('Next month'));
    final previous = inside(find.byTooltip('Previous month'));
    final cancel = inside(find.widgetWithText(TextButton, 'Cancel'));
    expect(tester.getSize(next), const Size.square(kMinInteractiveDimension));
    expect(
      tester.getSize(previous),
      const Size.square(kMinInteractiveDimension),
    );
    expect(
      tester.getSize(cancel).height,
      greaterThanOrEqualTo(kMinInteractiveDimension),
    );
    expect(
      tester
          .widget<IconButton>(
            find.ancestor(of: next, matching: find.byType(IconButton)),
          )
          .onPressed,
      isNull,
    );
    await tester.tap(cancel);
    await tester.pumpAndSettle();
    expect(played, isNull);

    await tester.tap(opener);
    await tester.pumpAndSettle();
    await tester.tap(previous);
    await tester.pumpAndSettle();
    expect(find.text('April 2026'), findsOneWidget);
    final date = find.widgetWithText(TextButton, dateLabel(solved));
    expect(
      tester.getSize(date).width,
      greaterThanOrEqualTo(kMinInteractiveDimension),
    );
    expect(
      tester.getSize(date).height,
      greaterThanOrEqualTo(kMinInteractiveDimension),
    );
    expect(inside(find.text('Solved, 04:52')), findsOneWidget);
    await tester.tap(date);
    await tester.pumpAndSettle();
    expect(played, solved);
    expect(dialog, findsNothing);

    played = null;
    await tester.tap(opener);
    await tester.pumpAndSettle();
    await tester.tap(next);
    await tester.pumpAndSettle();
    final oldToday = find.widgetWithText(TextButton, dateLabel(today));
    now = DateTime(2026, 5, 11);
    await tester.tap(oldToday);
    await tester.pumpAndSettle();
    expect(played, isNull);
    expect(find.text('MAY 11'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('daily picker can start the selected date after folding', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetDisplayFeatures);
    final today = DateTime(2026, 5, 12);
    DateTime? played;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SudokuViewport(
            child: _home(
              canContinue: false,
              onContinue: () {},
              onPlay: (_) {},
              now: () => today,
              onDaily: (date) => played = date,
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('Choose daily date'));
    await tester.pumpAndSettle();

    tester.view.displayFeatures = const [
      ui.DisplayFeature(
        bounds: Rect.fromLTRB(390, 0, 410, 600),
        type: ui.DisplayFeatureType.hinge,
        state: ui.DisplayFeatureState.postureHalfOpened,
      ),
    ];
    await tester.pumpAndSettle();
    final dialog = find.byType(Dialog);
    final dateLabel = MaterialLocalizations.of(tester.element(dialog))
        .formatFullDate(today);
    await tester.tap(find.widgetWithText(TextButton, dateLabel));
    await tester.pumpAndSettle();
    expect(played, today);
    expect(tester.takeException(), isNull);
  });

  testWidgets('home and stats scroll in a short pane with 3.5x text', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(340, 200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    tester.platformDispatcher.textScaleFactorTestValue = 3.5;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    Widget app(Widget body) => MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context)
            .copyWith(padding: const EdgeInsets.only(top: 24, bottom: 24)),
        child: child!,
      ),
      home: Scaffold(body: body),
    );
    await tester.pumpWidget(
      app(_home(canContinue: true, onContinue: () {}, onPlay: (_) {})),
    );
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Settings').hitTestable(), findsOneWidget);
    final daily = find.byKey(const ValueKey('daily-action'));
    await tester.ensureVisible(daily);
    await tester.pumpAndSettle();
    expect(daily.hitTestable(), findsOneWidget);

    await tester.pumpWidget(
      app(StitchStatsScreen(bestTimes: const {}, onBack: () {})),
    );
    expect(tester.takeException(), isNull);
    expect(find.byTooltip('Back to Home').hitTestable(), findsOneWidget);
    final time = find.text('Hard');
    await Scrollable.ensureVisible(tester.element(time), alignment: 0.5);
    await tester.pumpAndSettle();
    final viewport = tester.getRect(find.byType(Scrollable));
    expect(viewport.overlaps(tester.getRect(time)), isTrue);
  });

  testWidgets('discard actions remain reachable in short Android landscape', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(640, 220));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    bool? accepted;
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: const TextScaler.linear(2)),
          child: child!,
        ),
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                accepted = await showStitchDiscardDialog(
                  context,
                  currentLevel: 'Normal #084',
                  updated: true,
                );
              },
              child: const Text('Open dialog'),
            ),
          ),
        ),
      ),
    );
    for (final label in ['Cancel', 'Start New']) {
      await _openDialog(tester);
      expect(tester.takeException(), isNull);
      final action = find.text(label);
      await tester.ensureVisible(action);
      await tester.pumpAndSettle();
      await tester.tap(action.hitTestable());
      await tester.pumpAndSettle();
      expect(accepted, label == 'Start New' ? isTrue : isNull);
    }
  });

  testWidgets('privacy and licenses stay in the anchored fold pane', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 600);
    tester.view.devicePixelRatio = 1;
    tester.view.displayFeatures = const [
      ui.DisplayFeature(
        bounds: Rect.fromLTRB(360, 0, 390, 600),
        type: ui.DisplayFeatureType.hinge,
        state: ui.DisplayFeatureState.postureFlat,
      ),
    ];
    addTearDown(tester.view.resetDisplayFeatures);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      _dialogApp(
        (context) =>
            showPrivacyDialog(context, anchorPoint: const Offset(500, 300)),
      ),
    );
    await _openDialog(tester);
    expect(
      tester.getRect(find.byType(AlertDialog)).left,
      greaterThanOrEqualTo(390),
    );
    await tester.tap(find.text('Open source licenses'));
    await tester.pumpAndSettle();
    expect(
      tester.getRect(find.byType(LicensePage)).left,
      greaterThanOrEqualTo(390),
    );
  });
}

Widget _home({
  required bool canContinue,
  required VoidCallback onContinue,
  required ValueChanged<SudokuDifficulty> onPlay,
  ValueChanged<DateTime>? onDaily,
  DateTime Function() now = DateTime.now,
  DateTime? currentDaily,
  Map<DateTime, String> completedDays = const {},
}) => StitchHomeScreen(
  canContinue: canContinue,
  currentLevel: 'Normal · #084',
  currentTime: '04:52',
  currentFill: 35,
  completedDays: completedDays,
  currentDaily: currentDaily,
  onContinue: onContinue,
  onPlay: onPlay,
  onDaily: onDaily ?? (_) {},
  now: now,
  onStats: () {},
  onSettings: () {},
);

Widget _dialogApp(Future<void> Function(BuildContext) open) => MaterialApp(
  home: Scaffold(
    body: Builder(
      builder: (context) => TextButton(
        onPressed: () => open(context),
        child: const Text('Open dialog'),
      ),
    ),
  ),
);

Future<void> _openDialog(WidgetTester tester) async {
  await tester.tap(find.text('Open dialog'));
  await tester.pumpAndSettle();
}
