import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../game/game_controller.dart';
import '../game/sudoku_game.dart';
import 'sudoku_dialogs.dart';
import 'sudoku_viewport.dart';

class SudokuScreen extends StatelessWidget {
  const SudokuScreen({
    required this.state,
    required this.controller,
    required this.onBack,
    this.levelLabel,
    this.puzzleLabel,
    this.elapsed = '00:00',
    this.mistakes = 0,
    this.hints = 2,
    this.paused = false,
    this.showTimer = true,
    this.highlightSame = true,
    this.autoCheck = true,
    this.wrongCells = const {},
    this.onPause,
    this.onResume,
    this.onHint,
    this.onRetry,
    this.onViewResult,
    super.key,
  });

  final SudokuState state;
  final GameController controller;
  final VoidCallback onBack;
  final String? levelLabel, puzzleLabel;
  final String elapsed;
  final int mistakes, hints;
  final bool paused, showTimer, highlightSame, autoCheck;
  final Set<int> wrongCells;
  final VoidCallback? onPause, onResume, onHint, onRetry, onViewResult;

  void _select(int cell) => controller.select(cell, state.session);
  void _digit(int digit) => controller.digit(digit, state.session);
  void _erase() => controller.erase(state.session);

  @override
  Widget build(BuildContext context) {
    final game = state.game;
    if (game == null) return const SizedBox.shrink();

    final colors = Theme.of(context).colorScheme;
    final selected = state.selectedCell;
    final conflicts = autoCheck ? game.conflicts : const <int>{};
    final wrong = autoCheck ? wrongCells : const <int>{};
    final complete = game.isComplete;
    final finished = complete || mistakes >= 3;
    final blocked = finished || paused;
    final value = selected == null ? 0 : game.values[selected];
    final editable = !blocked && selected != null && game.givens[selected] == 0;
    final counts = List.filled(10, 0);
    for (var cell = 0; cell < 81; cell++) {
      if (!wrong.contains(cell) && !conflicts.contains(cell)) {
        counts[game.values[cell]]++;
      }
    }

    final id = game.puzzleId.split('-');
    final level =
        levelLabel ??
        switch (id.first) {
          'easy' => 'Easy',
          'medium' => 'Normal',
          'hard' => 'Hard',
          _ => 'Classic',
        };
    final number = puzzleLabel ?? (id.length > 1 ? '#${id.last}' : '');
    final title = number.isEmpty ? level : '$level · $number';
    final board = AspectRatio(
      aspectRatio: 1,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ExcludeFocus(
            excluding: blocked,
            child: ExcludeSemantics(
              excluding: blocked,
              child: _Board(this, game, conflicts, wrong, blocked),
            ),
          ),
          if (blocked) _overlay(complete, colors),
        ],
      ),
    );
    final tools = [
      _tool(
        'undo',
        'Undo',
        !blocked && game.history.isNotEmpty
            ? () => controller.undo(state.session)
            : null,
      ),
      _tool(
        'erase',
        'Erase',
        editable && (value != 0 || game.notes[selected] != 0) ? _erase : null,
      ),
      _tool(
        'notes',
        state.noteMode ? 'Notes ON' : 'Notes OFF',
        blocked ? null : () => controller.toggleNotes(state.session),
        toggled: state.noteMode,
      ),
      _tool('hint', 'Hint $hints', !blocked && hints > 0 ? onHint : null),
    ];
    final canEnter = editable && (!state.noteMode || value == 0);
    final activeDigit = _controlStyle.copyWith(
      side: WidgetStatePropertyAll(BorderSide(color: colors.primary)),
    );
    final digits = [
      for (var n = 1; n <= 9; n++)
        FilledButton.tonal(
          key: ValueKey('digit-$n'),
          onPressed: canEnter && counts[n] < 9 ? () => _digit(n) : null,
          style: n == value && counts[n] < 9 ? activeDigit : _controlStyle,
          child: _fit(Text('$n')),
        ),
    ];

    return Material(
      child: LayoutBuilder(
        builder: (context, limits) {
          final wide = limits.maxWidth >= 560 && limits.maxHeight < 660;
          final width = math.min(limits.maxWidth, wide ? 760.0 : 448.0);
          final content = math.max(0.0, width - 32);
          final gutter = width <= 320 ? 8.0 : 16.0;
          final keypadWidth = wide
              ? math.min(content * .42, 288.0)
              : math.max(0.0, width - 2 * gutter);
          final boardWidth = wide
              ? math.min(
                  content - keypadWidth - 12,
                  math.max(144.0, limits.maxHeight - 88),
                )
              : content;
          final showChooser =
              !blocked &&
              Theme.of(context).platform == TargetPlatform.android &&
              boardWidth < 9 * kMinInteractiveDimension + 4;
          final chooser = showChooser
              ? _chooser(context, game, conflicts, wrong)
              : null;
          final boardPanel = _panel(boardWidth, [
            if (!wide && chooser != null) chooser,
            board,
            _status(
              !blocked && conflicts.isNotEmpty,
              game.historyWasDamaged,
              colors,
            ),
          ]);
          final controls = _panel(keypadWidth, [
            if (wide && chooser != null) chooser,
            _controlGrid(keypadWidth, tools, toolWidth: _toolWidth(context)),
            _controlGrid(keypadWidth, digits, wide: wide),
          ]);
          final body = Flex(
            direction: wide ? Axis.horizontal : Axis.vertical,
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: wide
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            spacing: wide ? 12 : 8,
            children: [boardPanel, controls],
          );
          final scroll = SingleChildScrollView(
            padding: EdgeInsets.symmetric(horizontal: gutter, vertical: 8),
            child: body,
          );
          return Center(
            child: _panel(width, [
              _header(title, width, finished),
              Expanded(child: scroll),
            ], spacing: 0),
          );
        },
      ),
    );
  }

  Widget _chooser(
    BuildContext context,
    SudokuGame game,
    Set<int> conflicts,
    Set<int> wrong,
  ) => OutlinedButton(
    style: sudokuChoiceButtonStyle,
    onPressed: () async {
      final navigator = Navigator.of(context, rootNavigator: true);
      final cell = await showSudokuCellPicker(
        context,
        anchorPoint: sudokuDialogAnchor(navigator.context),
        selected: state.selectedCell,
        describe: (index) => _cellDescription(game, index),
        label: (index) => _cellLabel(
          game,
          index,
          conflicts.contains(index),
          wrong.contains(index),
        ),
      );
      if (cell != null && context.mounted) _select(cell);
    },
    child: const Text('Choose cell'),
  );

  Widget _header(String title, double width, bool finished) {
    final compact = width < 250;
    final resume = paused && !finished;
    final timer = _fit(Text(elapsed, semanticsLabel: 'Elapsed time, $elapsed'));
    return Column(
      children: [
        Row(
          children: [
            _headerButton('Back', Icons.arrow_back, onBack),
            Expanded(
              child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
            ),
            if (showTimer && !compact) Flexible(child: timer),
            _headerButton(
              resume ? 'Resume' : 'Pause',
              resume ? Icons.play_arrow : Icons.pause,
              finished ? null : (paused ? onResume : onPause),
            ),
          ],
        ),
        if (showTimer && compact) timer,
      ],
    );
  }

  Widget _status(bool conflicts, bool restored, ColorScheme colors) {
    final score = Text(
      '$mistakes/3',
      semanticsLabel: 'Mistakes, $mistakes of 3',
    );
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          spacing: 4,
          children: [
            const ExcludeSemantics(child: Icon(Icons.close, size: 16)),
            Flexible(child: _announcement(_fit(score))),
          ],
        ),
        if (conflicts)
          _statusMessage(
            'Underlined numbers are duplicates',
            color: colors.error,
          ),
        if (restored)
          _statusMessage(
            'Your puzzle was restored. Undo history was cleared '
            'because it could not be verified.',
          ),
      ],
    );
  }

  Widget _overlay(bool complete, ColorScheme colors) {
    final failed = mistakes >= 3;
    final (title, action, callback) = complete
        ? ('Puzzle Solved', 'View Results', onViewResult)
        : failed
        ? ('3 Mistakes', 'Retry', onRetry)
        : ('Paused', 'Resume', onResume);
    return ColoredBox(
      color: colors.surface,
      child: Center(
        child: SingleChildScrollView(
          primary: false,
          padding: const EdgeInsets.all(4),
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                Text(title, textAlign: TextAlign.center),
                FilledButton(onPressed: callback, child: Text(action)),
                if (!complete && failed)
                  OutlinedButton(onPressed: onBack, child: const Text('Home')),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

Widget _statusMessage(String text, {Color? color}) => _announcement(
  Text(
    text,
    textAlign: TextAlign.center,
    style: TextStyle(color: color),
  ),
);

Widget _announcement(Widget child) => Semantics(liveRegion: true, child: child);

Widget _panel(double width, List<Widget> children, {double spacing = 8}) =>
    SizedBox(
      width: width,
      child: Column(spacing: spacing, children: children),
    );

Widget _tool(String id, String label, VoidCallback? action, {bool? toggled}) =>
    Semantics(
      toggled: toggled,
      child: OutlinedButton(
        key: ValueKey(id),
        style: _controlStyle,
        onPressed: action,
        child: Text(label, textAlign: TextAlign.center, style: _toolLabelStyle),
      ),
    );
Widget _headerButton(String label, IconData icon, VoidCallback? action) =>
    IconButton(
      tooltip: label,
      style: _headerStyle,
      onPressed: action,
      icon: Icon(icon),
    );

final _headerStyle = IconButton.styleFrom(
  minimumSize: const Size.square(kMinInteractiveDimension),
  visualDensity: VisualDensity.standard,
);

double _toolWidth(BuildContext context) =>
    TextPainter.computeWidth(
      text: const TextSpan(text: 'Erase', style: _toolLabelStyle),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    ).ceilToDouble() +
    8;

const _toolLabelStyle = TextStyle(fontSize: 13, height: 18 / 13);

final _controlStyle = OutlinedButton.styleFrom(
  minimumSize: const Size.square(kMinInteractiveDimension),
  padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
  visualDensity: VisualDensity.standard,
);

Widget _controlGrid(
  double width,
  List<Widget> buttons, {
  double? toolWidth,
  bool wide = false,
}) {
  const gap = 4.0;
  final minimum = math.max(kMinInteractiveDimension, toolWidth ?? 0);
  final maxColumns = toolWidth != null ? 4 : (wide ? 3 : 5);
  var columns = ((width + gap) / (minimum + gap)).floor().clamp(1, maxColumns);
  if (toolWidth != null && columns == 3) columns = 2;
  final itemWidth = ((width - (columns - 1) * gap) / columns).floorToDouble();
  return Wrap(
    alignment: WrapAlignment.center,
    spacing: gap,
    runSpacing: gap,
    children: [
      for (final button in buttons) SizedBox(width: itemWidth, child: button),
    ],
  );
}

class _Board extends StatefulWidget {
  const _Board(this.play, this.game, this.conflicts, this.wrong, this.blocked);

  final SudokuScreen play;
  final SudokuGame game;
  final Set<int> conflicts, wrong;
  final bool blocked;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  final _focus = List.generate(81, (_) => FocusNode());

  @override
  void dispose() {
    for (final node in _focus) {
      node.dispose();
    }
    super.dispose();
  }

  KeyEventResult _handleKey(int index, KeyEvent event) {
    if (widget.blocked || event is! KeyDownEvent) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isAltPressed ||
        keyboard.isControlPressed ||
        keyboard.isMetaPressed ||
        keyboard.isShiftPressed) {
      return KeyEventResult.ignored;
    }

    final key = event.logicalKey;
    final neighbor = switch (key) {
      LogicalKeyboardKey.arrowLeft when index % 9 > 0 => index - 1,
      LogicalKeyboardKey.arrowRight when index % 9 < 8 => index + 1,
      LogicalKeyboardKey.arrowUp when index >= 9 => index - 9,
      LogicalKeyboardKey.arrowDown when index < 72 => index + 9,
      _ => null,
    };
    if (neighbor != null) {
      _focus[neighbor].requestFocus();
      return KeyEventResult.handled;
    }
    final digit = _keyboardDigit(key);
    final erase =
        key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete;
    if (digit == null && !erase) return KeyEventResult.ignored;
    if (widget.game.givens[index] == 0) {
      widget.play._select(index);
      if (digit != null) {
        widget.play._digit(digit);
      } else {
        widget.play._erase();
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final decoration = BoxDecoration(
      border: Border.all(color: colors.outline, width: 2),
    );
    final candidateSize = MediaQuery.textScalerOf(context).scale(10);
    final cells = _grid(9, (index) => _cell(index, colors, candidateSize));
    final frame = DecoratedBox(
      decoration: decoration,
      child: Padding(padding: const EdgeInsets.all(2), child: cells),
    );
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Semantics(
        label: 'Sudoku Board',
        container: true,
        explicitChildNodes: true,
        child: FocusTraversalGroup(child: frame),
      ),
    );
  }

  Widget _cell(int index, ColorScheme colors, double candidateSize) {
    final game = widget.game;
    final value = game.values[index];
    final notes = game.notes[index];
    final current = widget.play.state.selectedCell;
    final selected = index == current;
    final conflict = widget.conflicts.contains(index);
    final wrong = widget.wrong.contains(index);
    final related = current != null && SudokuGame.sharesUnit(current, index);
    final match =
        widget.play.highlightSame &&
        current != null &&
        value != 0 &&
        value == game.values[current];
    final foreground = conflict || wrong
        ? colors.error
        : selected
        ? colors.onPrimaryContainer
        : match
        ? colors.primary
        : game.givens[index] == 0
        ? colors.onPrimaryContainer
        : colors.onSurface;
    final background = selected
        ? colors.primaryContainer
        : match
        ? colors.secondaryContainer
        : related
        ? colors.surfaceContainerHighest
        : colors.surfaceContainerLow;

    void select() {
      widget.play._select(index);
      _focus[index].requestFocus();
    }

    final row = index ~/ 9;
    final column = index % 9;
    BorderSide line(int position) => position == 8
        ? BorderSide.none
        : BorderSide(color: colors.outline, width: position % 3 == 2 ? 2 : 1);
    final onTap = widget.blocked ? null : select;
    final content = switch (value) {
      0 when notes == 0 => null,
      0 => _grid(3, (position) {
        final digit = position + 1;
        return notes & (1 << digit) == 0
            ? const SizedBox.shrink()
            : _fit(
                Text(
                  '$digit',
                  textScaler: TextScaler.noScaling,
                  style: TextStyle(fontSize: candidateSize),
                ),
              );
      }),
      _ => _fit(
        Text(
          '$value',
          key: conflict ? ValueKey('conflict-$index') : null,
          style: TextStyle(
            color: foreground,
            fontSize: 20,
            fontWeight: FontWeight.bold,
            decoration: conflict ? TextDecoration.underline : null,
            decorationColor: foreground,
          ),
        ),
      ),
    };
    final square = Container(
      foregroundDecoration: selected
          ? BoxDecoration(border: Border.all(color: colors.primary, width: 2))
          : null,
      decoration: BoxDecoration(
        color: background,
        border: Border(right: line(column), bottom: line(row)),
      ),
      padding: const EdgeInsets.all(2),
      child: content,
    );

    return Focus(
      focusNode: _focus[index],
      includeSemantics: false,
      onFocusChange: (focused) {
        if (focused && !widget.blocked) widget.play._select(index);
      },
      onKeyEvent: (_, event) => _handleKey(index, event),
      child: Semantics(
        key: ValueKey('cell-$index'),
        container: true,
        excludeSemantics: true,
        button: true,
        selected: selected,
        label: _cellLabel(game, index, conflict, wrong),
        onTap: onTap,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: onTap,
          child: square,
        ),
      ),
    );
  }
}

Widget _fit(Widget child) => FittedBox(fit: BoxFit.scaleDown, child: child);

Widget _grid(int side, Widget Function(int) cell) => Column(
  children: [
    for (var row = 0; row < side; row++)
      Expanded(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var column = 0; column < side; column++)
              Expanded(child: cell(row * side + column)),
          ],
        ),
      ),
  ],
);
String _cellDescription(SudokuGame game, int index) =>
    switch ((game.givens[index] != 0, game.values[index], game.notes[index])) {
      (true, final value, _) => 'given $value',
      (_, final value, _) when value > 0 => '$value',
      (_, _, final notes) when notes > 0 =>
        'notes ${_noteDigits(notes).join(', ')}',
      _ => 'blank',
    };

String _cellLabel(SudokuGame game, int index, bool conflict, bool wrong) {
  final status = conflict
      ? ', conflicting number'
      : wrong
      ? ', incorrect number'
      : '';
  return 'Row ${index ~/ 9 + 1}, column ${index % 9 + 1}, '
      '${_cellDescription(game, index)}$status';
}

List<int> _noteDigits(int mask) => [
  for (var digit = 1; digit <= 9; digit++)
    if (mask & (1 << digit) != 0) digit,
];

int? _keyboardDigit(LogicalKeyboardKey key) {
  // The top row and number pad each occupy a contiguous range of key IDs.
  for (final first in [LogicalKeyboardKey.digit1, LogicalKeyboardKey.numpad1]) {
    final offset = key.keyId - first.keyId;
    if (offset >= 0 && offset < 9) return offset + 1;
  }
  return null;
}
