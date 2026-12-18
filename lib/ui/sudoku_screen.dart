import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../game/game_controller.dart';
import '../game/sudoku_game.dart';
import 'sudoku_dialogs.dart';
import 'sudoku_viewport.dart';

const _surface = Color(0xFF181B20);
const _surfaceLow = Color(0xFF1E2228);
const _surfaceContainer = Color(0xFF232830);
const _surfaceHigh = Color(0xFF2B313B);
const _outline = Color(0xFF323844);
const _gridLine = Color(0xFF777F8B);
const _ink = Color(0xFFEAE7DF);
const _muted = Color(0xFFA6ABB4);
const _mint = Color(0xFF6FD0A8);
const _onMint = Color(0xFF111B16);
const _mintContainer = Color(0xFF1F3B2F);
const _onMintContainer = Color(0xFFA8E8CD);
const _error = Color(0xFFE87C75);
const _display = 'Unbounded';
const _body = 'Noto Sans KR';
const _mono = 'JetBrains Mono';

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
  final String? levelLabel;
  final String? puzzleLabel;
  final String elapsed;
  final int mistakes;
  final int hints;
  final bool paused;
  final bool showTimer;
  final bool highlightSame;
  final bool autoCheck;
  final Set<int> wrongCells;
  final VoidCallback? onPause;
  final VoidCallback? onResume;
  final VoidCallback? onHint;
  final VoidCallback? onRetry;
  final VoidCallback? onViewResult;

  @override
  Widget build(BuildContext context) {
    final game = state.game;
    if (game == null) return const SizedBox.shrink();

    final selected = state.selectedCell;
    final conflicts = autoCheck ? game.conflicts : const <int>{};
    final wrong = autoCheck ? wrongCells : const <int>{};
    final failed = mistakes >= 3;
    final blocked = game.isComplete || failed || paused;
    final notes = selected == null ? 0 : game.notes[selected];
    final editable = !blocked && selected != null && game.givens[selected] == 0;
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
    final used = List<int>.filled(10, 0);
    for (var index = 0; index < game.values.length; index++) {
      if (!wrong.contains(index) && !conflicts.contains(index)) {
        used[game.values[index]]++;
      }
    }
    void enterDigit(int digit) => controller.digit(digit, state.session);
    void erase() => controller.erase(state.session);

    final board = Column(
      children: [
        AspectRatio(
          aspectRatio: 1,
          child: Stack(
            fit: StackFit.expand,
            children: [
              ExcludeFocus(
                excluding: blocked,
                child: ExcludeSemantics(
                  excluding: blocked,
                  child: Semantics(
                    label: 'Sudoku Board',
                    container: true,
                    explicitChildNodes: true,
                    child: _Board(
                      game: game,
                      selected: selected,
                      conflicts: conflicts,
                      wrong: wrong,
                      highlightSame: highlightSame,
                      blocked: blocked,
                      onSelect: (cell) =>
                          controller.select(cell, state.session),
                      onDigit: enterDigit,
                      onErase: erase,
                    ),
                  ),
                ),
              ),
              if (blocked) _overlay(game.isComplete),
            ],
          ),
        ),
        const SizedBox(height: 4),
        Align(
          alignment: Alignment.centerRight,
          child: Semantics(
            liveRegion: true,
            label: 'Mistakes',
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.close, size: 14, color: _mint),
                const SizedBox(width: 4),
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$mistakes/3',
                      style: const TextStyle(
                        fontFamily: _mono,
                        fontSize: 12,
                        height: 16 / 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: .2,
                        color: _mint,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (!blocked && conflicts.isNotEmpty)
          Semantics(
            liveRegion: true,
            child: const Text(
              'Underlined numbers are duplicates',
              style: TextStyle(color: _error),
            ),
          ),
        if (game.historyWasDamaged)
          Semantics(
            liveRegion: true,
            child: const Text(
              'Your puzzle was restored. Undo history was cleared '
              'because it could not be verified.',
              textAlign: TextAlign.center,
            ),
          ),
      ],
    );

    return ColoredBox(
      color: _surface,
      child: LayoutBuilder(
        builder: (context, limits) {
          if (limits.maxWidth <= 34) return const SizedBox.shrink();
          final wide = limits.maxWidth >= 560 && limits.maxHeight < 660;
          final width = math.min(limits.maxWidth, wide ? 760.0 : 448.0);
          final keypad = _Keypad(
            wide: wide,
            noteMode: state.noteMode,
            hints: hints,
            selectedDigit: selected == null ? 0 : game.values[selected],
            used: used,
            onDigit: editable && (!state.noteMode || game.values[selected] == 0)
                ? enterDigit
                : null,
            onNotes: blocked
                ? null
                : () => controller.toggleNotes(state.session),
            onErase: editable && (game.values[selected] != 0 || notes != 0)
                ? erase
                : null,
            onUndo: !blocked && game.history.isNotEmpty
                ? () => controller.undo(state.session)
                : null,
            onHint: !blocked && hints > 0 ? onHint : null,
          );
          return Center(
            child: Container(
              width: width,
              decoration: const BoxDecoration(
                border: Border.symmetric(vertical: BorderSide(color: _outline)),
              ),
              child: Material(
                color: _surface,
                child: DefaultTextStyle(
                  style: const TextStyle(fontFamily: _body, color: _ink),
                  child: Column(
                    children: [
                      _header(
                        context,
                        number.isEmpty ? level : '$level · $number',
                        canPause: !failed && !game.isComplete,
                        compact: width < 224,
                      ),
                      Expanded(
                        child: _PlayBody(
                          wide: wide,
                          board: board,
                          keypad: keypad,
                          onChooseCell: blocked
                              ? null
                              : () => _chooseCell(
                                  context,
                                  game,
                                  conflicts,
                                  wrong,
                                ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _chooseCell(
    BuildContext context,
    SudokuGame game,
    Set<int> conflicts,
    Set<int> wrong,
  ) async {
    final navigator = Navigator.of(context, rootNavigator: true);
    final cell = await showSudokuCellPicker(
      context,
      anchorPoint: sudokuDialogAnchor(navigator.context),
      selected: state.selectedCell,
      describe: (index) => _cellDescription(game, index),
      label: (index) => _cellLabel(
        game,
        index,
        conflict: conflicts.contains(index),
        wrong: wrong.contains(index),
      ),
    );
    if (cell != null && context.mounted) {
      await controller.select(cell, state.session);
    }
  }

  Widget _header(
    BuildContext context,
    String title, {
    required bool canPause,
    required bool compact,
  }) {
    final timer = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Icon(Icons.schedule, size: 14, color: _muted),
        const SizedBox(width: 4),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              elapsed,
              textScaler: MediaQuery.textScalerOf(context)
                  .clamp(maxScaleFactor: 1.3),
              maxLines: 1,
              style: const TextStyle(
                fontFamily: _mono,
                fontSize: 13,
                height: 18 / 13,
                fontWeight: FontWeight.w500,
                letterSpacing: .2,
              ),
            ),
          ),
        ),
      ],
    );
    final heading = Text(
      title,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(
        fontSize: 15,
        height: 20 / 15,
        fontWeight: FontWeight.w600,
      ),
    );
    final back = _headerButton(
      'Back',
      Icons.arrow_back,
      onBack,
      bordered: true,
    );
    final pause = _headerButton(
      paused && canPause ? 'Resume' : 'Pause',
      paused && canPause ? Icons.play_arrow : Icons.pause,
      canPause ? (paused ? onResume : onPause) : null,
    );
    const titleGap = 8.0;
    final controls = LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < (kMinInteractiveDimension + titleGap) * 2) {
          return Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 4,
            children: [
              Wrap(spacing: 4, runSpacing: 4, children: [back, pause]),
              heading,
            ],
          );
        }
        return Row(
          children: [
            back,
            const SizedBox(width: titleGap),
            Expanded(child: heading),
            const SizedBox(width: titleGap),
            if (showTimer && !compact) ...[timer, const SizedBox(width: 12)],
            pause,
          ],
        );
      },
    );
    return DecoratedBox(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: _outline)),
      ),
      child: Padding(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 16,
          vertical: 6,
        ),
        child: compact && showTimer
            ? Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [controls, timer],
              )
            : controls,
      ),
    );
  }

  Widget _overlay(bool complete) {
    final failed = !complete && mistakes >= 3;
    final title = complete
        ? 'Puzzle Solved'
        : failed
        ? '3 Mistakes'
        : 'Paused';
    final icon = complete
        ? Icons.check_circle_outline
        : failed
        ? Icons.error_outline
        : Icons.pause_circle_outline;
    final color = failed ? _error : _mint;
    return ColoredBox(
      color: _surface.withValues(alpha: .95),
      child: Container(
        decoration: BoxDecoration(
          border: Border.all(
            color: !complete && !failed ? _outline : color,
            width: 2,
          ),
        ),
        padding: const EdgeInsets.all(8),
        child: Center(
          child: SingleChildScrollView(
            primary: false,
            child: Semantics(
              liveRegion: true,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, color: color, size: 32),
                  const SizedBox(height: 12),
                  Text(
                    title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontSize: 18,
                      height: 24 / 18,
                      letterSpacing: -.2,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (complete)
                        _overlayButton(
                          'View Results',
                          Icons.emoji_events_outlined,
                          onViewResult,
                        )
                      else if (failed) ...[
                        _overlayButton('Retry', Icons.refresh, onRetry),
                        _overlayButton(
                          'Home',
                          Icons.home_outlined,
                          onBack,
                          primary: false,
                        ),
                      ] else
                        _overlayButton('Resume', Icons.play_arrow, onResume),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayBody extends StatelessWidget {
  const _PlayBody({
    required this.wide,
    required this.board,
    required this.keypad,
    this.onChooseCell,
  });

  final bool wide;
  final Widget board;
  final Widget keypad;
  final VoidCallback? onChooseCell;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      final contentWidth = limits.maxWidth - 32;
      final keypadWidth = wide
          ? math.min(contentWidth * .40, 288.0)
          : contentWidth;
      final boardWidth = wide
          ? math.min(
              contentWidth - keypadWidth - 16,
              math.max(144.0, limits.maxHeight - 52),
            )
          : contentWidth;
      final chooseCell =
          onChooseCell != null &&
          Theme.of(context).platform == TargetPlatform.android &&
          boardWidth < 9 * kMinInteractiveDimension + 4;
      Widget withCellChooser(Widget content, {required bool show}) => Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          if (show)
            OutlinedButton(
              style: sudokuChoiceButtonStyle,
              onPressed: onChooseCell,
              child: const Text('Choose cell'),
            ),
          KeyedSubtree(key: const ValueKey('content'), child: content),
        ],
      );
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: math.max(0, limits.maxHeight - 32),
          ),
          child: Flex(
            direction: wide ? Axis.horizontal : Axis.vertical,
            mainAxisAlignment: wide
                ? MainAxisAlignment.center
                : MainAxisAlignment.spaceBetween,
            crossAxisAlignment: wide
                ? CrossAxisAlignment.start
                : CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: boardWidth,
                child: withCellChooser(board, show: chooseCell && !wide),
              ),
              SizedBox(width: wide ? 16 : 0, height: wide ? 0 : 16),
              SizedBox(
                width: keypadWidth,
                child: withCellChooser(keypad, show: chooseCell && wide),
              ),
            ],
          ),
        ),
      );
    },
  );
}

Widget _headerButton(
  String label,
  IconData icon,
  VoidCallback? action, {
  bool bordered = false,
}) => IconButton(
  tooltip: label,
  onPressed: action,
  icon: Icon(icon, size: 20),
  style: IconButton.styleFrom(
    foregroundColor: _ink,
    disabledForegroundColor: _ink,
    backgroundColor: bordered ? _surfaceContainer : Colors.transparent,
    side: bordered ? const BorderSide(color: _outline) : null,
    fixedSize: const Size.square(kMinInteractiveDimension),
    minimumSize: Size.zero,
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    padding: EdgeInsets.zero,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(2)),
    ),
  ),
);

Widget _overlayButton(
  String label,
  IconData icon,
  VoidCallback? action, {
  bool primary = true,
}) => TextButton.icon(
  onPressed: action,
  icon: Icon(icon, size: 18),
  label: Text(label),
  style: TextButton.styleFrom(
    foregroundColor: primary ? _onMint : _ink,
    backgroundColor: primary ? _mint : _surfaceContainer,
    side: BorderSide(color: primary ? _mint : _outline),
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(2)),
    ),
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
    minimumSize: const Size.square(kMinInteractiveDimension),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    textStyle: const TextStyle(
      fontFamily: _body,
      fontSize: 13,
      height: 18 / 13,
      fontWeight: FontWeight.w600,
    ),
  ),
);

class _Board extends StatefulWidget {
  const _Board({
    required this.game,
    required this.selected,
    required this.conflicts,
    required this.wrong,
    required this.highlightSame,
    required this.blocked,
    required this.onSelect,
    required this.onDigit,
    required this.onErase,
  });

  final SudokuGame game;
  final int? selected;
  final Set<int> conflicts;
  final Set<int> wrong;
  final bool highlightSame;
  final bool blocked;
  final ValueChanged<int> onSelect;
  final ValueChanged<int> onDigit;
  final VoidCallback onErase;

  @override
  State<_Board> createState() => _BoardState();
}

class _BoardState extends State<_Board> {
  final _focus = List.generate(81, (index) => FocusNode());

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
    final digit = _digitKeys[key];
    final erase =
        key == LogicalKeyboardKey.backspace || key == LogicalKeyboardKey.delete;
    if (digit == null && !erase) return KeyEventResult.ignored;
    if (widget.game.givens[index] == 0) {
      widget.onSelect(index);
      if (digit != null) {
        widget.onDigit(digit);
      } else {
        widget.onErase();
      }
    }
    return KeyEventResult.handled;
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.ltr,
    child: FocusTraversalGroup(
      policy: ReadingOrderTraversalPolicy(),
      child: CustomPaint(
        foregroundPainter: const _GridPainter(),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Column(
            children: [
              for (var row = 0; row < 9; row++)
                Expanded(
                  child: Row(
                    children: [
                      for (var column = 0; column < 9; column++)
                        Expanded(child: _cell(row * 9 + column)),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _cell(int index) {
    final value = widget.game.values[index];
    final given = widget.game.givens[index] != 0;
    final notes = widget.game.notes[index];
    final selected = widget.selected == index;
    final conflict = widget.conflicts.contains(index);
    final wrong = widget.wrong.contains(index);
    final current = widget.selected;
    final related =
        current != null &&
        (current ~/ 9 == index ~/ 9 ||
            current % 9 == index % 9 ||
            (current ~/ 27 == index ~/ 27 &&
                current % 9 ~/ 3 == index % 9 ~/ 3));
    final match =
        widget.highlightSame &&
        current != null &&
        value != 0 &&
        value == widget.game.values[current];
    final background = selected
        ? _mintContainer
        : related
        ? _surfaceHigh
        : _surfaceLow;
    final foreground = wrong || conflict
        ? _error
        : selected
        ? _onMintContainer
        : match
        ? _mint
        : given
        ? _ink
        : _onMintContainer;

    void select() {
      widget.onSelect(index);
      _focus[index].requestFocus();
    }

    return Focus(
      focusNode: _focus[index],
      includeSemantics: false,
      onFocusChange: (focused) {
        if (focused && !widget.blocked) widget.onSelect(index);
      },
      onKeyEvent: (_, event) => _handleKey(index, event),
      child: Semantics(
        key: ValueKey('cell-$index'),
        container: true,
        excludeSemantics: true,
        button: true,
        selected: selected,
        label: _cellLabel(widget.game, index, conflict: conflict, wrong: wrong),
        onTap: widget.blocked ? null : select,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: widget.blocked ? null : select,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: background,
              border: selected ? Border.all(color: _mint, width: 2) : null,
            ),
            child: LayoutBuilder(
              builder: (context, limits) {
                final side = math.min(limits.maxHeight, limits.maxWidth);
                final scaler = MediaQuery.textScalerOf(context);
                final size = math.min(scaler.scale(18), side * .66);
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    if (value != 0)
                      Center(
                        child: Text(
                          '$value',
                          textScaler: TextScaler.noScaling,
                          style: TextStyle(
                            color: foreground,
                            fontFamily: _display,
                            fontSize: size,
                            height: 1,
                            letterSpacing: -.2,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      )
                    else if (notes != 0)
                      Padding(
                        padding: const EdgeInsets.all(2),
                        child: _Candidates(
                          mask: notes,
                          color: selected ? _onMintContainer : _muted,
                          fontSize: math.min(scaler.scale(12), (side - 4) / 3),
                        ),
                      ),
                    if (conflict)
                      Align(
                        alignment: const Alignment(0, .72),
                        child: SizedBox(
                          key: ValueKey('conflict-$index'),
                          width: side * .43,
                          height: 2,
                          child: ColoredBox(color: foreground),
                        ),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}

class _Candidates extends StatelessWidget {
  const _Candidates({
    required this.mask,
    required this.color,
    required this.fontSize,
  });

  final int mask;
  final Color color;
  final double fontSize;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var row = 0; row < 3; row++)
        Expanded(
          child: Row(
            children: [
              for (var column = 0; column < 3; column++)
                Expanded(
                  child: Center(
                    child: mask & (1 << (row * 3 + column + 1)) == 0
                        ? null
                        : Text(
                            '${row * 3 + column + 1}',
                            textScaler: TextScaler.noScaling,
                            style: TextStyle(
                              color: color,
                              fontFamily: _mono,
                              fontWeight: FontWeight.w500,
                              fontSize: fontSize,
                              height: 1,
                            ),
                          ),
                  ),
                ),
            ],
          ),
        ),
    ],
  );
}

class _GridPainter extends CustomPainter {
  const _GridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final brush = Paint();
    for (var division = 1; division < 9; division++) {
      final separator = division % 3 == 0;
      final x = 2 + (division * (size.width - 4) / 9);
      final y = 2 + (division * (size.height - 4) / 9);
      brush
        ..color = separator ? _muted : _gridLine
        ..strokeWidth = separator ? 2 : 1;
      canvas.drawLine(Offset(x, 2), Offset(x, size.height - 2), brush);
      canvas.drawLine(Offset(2, y), Offset(size.width - 2, y), brush);
    }
    brush
      ..color = _muted
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    canvas.drawRect((Offset.zero & size).deflate(1), brush);
  }

  @override
  bool shouldRepaint(_GridPainter oldDelegate) => false;
}

class _Keypad extends StatelessWidget {
  const _Keypad({
    required this.wide,
    required this.noteMode,
    required this.hints,
    required this.selectedDigit,
    required this.used,
    required this.onDigit,
    required this.onNotes,
    required this.onErase,
    required this.onUndo,
    required this.onHint,
  });

  final bool wide;
  final bool noteMode;
  final int hints;
  final int selectedDigit;
  final List<int> used;
  final ValueChanged<int>? onDigit;
  final VoidCallback? onNotes;
  final VoidCallback? onErase;
  final VoidCallback? onUndo;
  final VoidCallback? onHint;

  static const _toolLabelStyle = TextStyle(
    fontFamily: _body,
    fontSize: 13,
    height: 18 / 13,
    fontWeight: FontWeight.w600,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, limits) {
      final width = limits.maxWidth;
      const toolGap = 8.0;
      const digitGap = 4.0;
      final textScaler = MediaQuery.textScalerOf(context);
      final direction = Directionality.of(context);
      final widestLabel = ['Undo', 'Erase', 'Notes', 'Hint']
          .map(
            (label) => TextPainter.computeWidth(
              text: TextSpan(text: label, style: _toolLabelStyle),
              textDirection: direction,
              textScaler: textScaler,
            ),
          )
          .reduce(math.max);
      final toolMinimum = math.max(
        kMinInteractiveDimension,
        widestLabel.ceilToDouble() + 8,
      );
      final toolsPerRow = ((width + toolGap) / (toolMinimum + toolGap)).floor();
      final toolColumns = toolsPerRow >= 4
          ? 4
          : toolsPerRow >= 2
          ? 2
          : 1;
      final toolWidth = ((width - (toolColumns - 1) * toolGap) / toolColumns)
          .floorToDouble();
      final digitColumns =
          ((width + digitGap) / (kMinInteractiveDimension + digitGap))
              .floor()
              .clamp(1, wide ? 3 : 5);
      final digitWidth =
          ((width - (digitColumns - 1) * digitGap) / digitColumns)
              .floorToDouble();
      return Column(
        children: [
          Wrap(
            alignment: WrapAlignment.center,
            spacing: toolGap,
            runSpacing: toolGap,
            children: [
              _tool(toolWidth, 'undo', 'Undo', Icons.undo, onUndo),
              _tool(
                toolWidth,
                'erase',
                'Erase',
                Icons.backspace_outlined,
                onErase,
              ),
              _tool(
                toolWidth,
                'notes',
                'Notes',
                Icons.edit_note,
                onNotes,
                toggled: noteMode,
                badge: noteMode ? 'ON' : 'OFF',
              ),
              _tool(
                toolWidth,
                'hint',
                'Hint',
                Icons.lightbulb_outline,
                onHint,
                badge: '$hints',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: digitGap,
            runSpacing: digitGap,
            children: [
              for (var digit = 1; digit <= 9; digit++)
                SizedBox(width: digitWidth, child: _digit(digit)),
            ],
          ),
        ],
      );
    },
  );

  Widget _tool(
    double width,
    String id,
    String label,
    IconData icon,
    VoidCallback? action, {
    String? badge,
    bool? toggled,
  }) {
    final active = toggled == true;
    return SizedBox(
      width: width,
      child: Semantics(
        toggled: toggled,
        child: TextButton(
          key: ValueKey(id),
          onPressed: action,
          style: _controlStyle(
            background: active ? _surfaceContainer : _surfaceLow,
            foreground: active ? _ink : _muted,
            border: active ? _mint : _outline,
            height: 54,
          ),
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 20, color: active ? _mint : _ink),
                Text.rich(
                  TextSpan(
                    text: label,
                    children: [
                      if (badge != null)
                        TextSpan(
                          text: ' $badge',
                          style: TextStyle(
                            fontFamily: _mono,
                            color: toggled == false ? _muted : _mint,
                          ),
                        ),
                    ],
                  ),
                  textAlign: TextAlign.center,
                  style: _toolLabelStyle,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _digit(int digit) {
    final done = used[digit] >= 9;
    final active = !done && selectedDigit == digit;
    final button = TextButton(
      key: ValueKey('digit-$digit'),
      onPressed: done || onDigit == null ? null : () => onDigit!(digit),
      style: _controlStyle(
        background: active
            ? _mint
            : done
            ? _surface
            : _surfaceLow,
        foreground: active
            ? _onMint
            : done
            ? _muted
            : _ink,
        border: active ? _mint : _outline,
        height: 50,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1),
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$digit',
            style: const TextStyle(
              fontFamily: _display,
              fontSize: 18,
              height: 24 / 18,
              letterSpacing: -.2,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    );
    return done ? Opacity(opacity: .35, child: button) : button;
  }

  ButtonStyle _controlStyle({
    required Color background,
    required Color foreground,
    required Color border,
    required double height,
  }) => TextButton.styleFrom(
    foregroundColor: foreground,
    disabledForegroundColor: foreground,
    backgroundColor: background,
    disabledBackgroundColor: background,
    minimumSize: Size(0, height),
    padding: EdgeInsets.zero,
    shape: const RoundedRectangleBorder(),
    side: BorderSide(color: border),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  );
}

String _cellDescription(SudokuGame game, int index) =>
    switch ((game.givens[index] != 0, game.values[index], game.notes[index])) {
      (true, final value, _) => 'given $value',
      (_, final value, _) when value > 0 => '$value',
      (_, _, final notes) when notes > 0 =>
        'notes ${_noteDigits(notes).join(', ')}',
      _ => 'blank',
    };

String _cellLabel(
  SudokuGame game,
  int index, {
  required bool conflict,
  required bool wrong,
}) {
  final status = conflict
      ? ', conflicting number'
      : wrong
      ? ', incorrect number'
      : '';
  return 'Row ${index ~/ 9 + 1}, column ${index % 9 + 1}, '
      '${_cellDescription(game, index)}$status';
}

Iterable<int> _noteDigits(int mask) sync* {
  for (var number = 1; number <= 9; number++) {
    if (mask & (1 << number) != 0) yield number;
  }
}

final _digitKeys = {
  LogicalKeyboardKey.digit1: 1,
  LogicalKeyboardKey.digit2: 2,
  LogicalKeyboardKey.digit3: 3,
  LogicalKeyboardKey.digit4: 4,
  LogicalKeyboardKey.digit5: 5,
  LogicalKeyboardKey.digit6: 6,
  LogicalKeyboardKey.digit7: 7,
  LogicalKeyboardKey.digit8: 8,
  LogicalKeyboardKey.digit9: 9,
  LogicalKeyboardKey.numpad1: 1,
  LogicalKeyboardKey.numpad2: 2,
  LogicalKeyboardKey.numpad3: 3,
  LogicalKeyboardKey.numpad4: 4,
  LogicalKeyboardKey.numpad5: 5,
  LogicalKeyboardKey.numpad6: 6,
  LogicalKeyboardKey.numpad7: 7,
  LogicalKeyboardKey.numpad8: 8,
  LogicalKeyboardKey.numpad9: 9,
};
