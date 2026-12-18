import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../game/puzzle_catalog.dart';
import 'sudoku_dialogs.dart';
import 'sudoku_viewport.dart';

class StitchEntryScreen extends StatelessWidget {
  const StitchEntryScreen({super.key, required this.version});

  final String? version;

  @override
  Widget build(BuildContext context) {
    final version = this.version;
    return _page(
      (_, _) => Column(
        spacing: 16,
        children: [
          if (version != null)
            Align(
              alignment: Alignment.topRight,
              child: Text(version.startsWith('v') ? version : 'v$version'),
            ),
          const SizedBox(height: 24),
          _logo(80),
          Text(
            'Cellbirch Sudoku',
            style: Theme.of(context).textTheme.headlineMedium,
            textAlign: TextAlign.center,
          ),
          const Text('Calm logic, anywhere.', textAlign: TextAlign.center),
        ],
      ),
    );
  }
}

class StitchHomeScreen extends StatefulWidget {
  const StitchHomeScreen({
    super.key,
    required this.canContinue,
    required this.currentLevel,
    required this.currentTime,
    required this.currentFill,
    required this.completedDays,
    required this.currentDaily,
    required this.onContinue,
    required this.onPlay,
    required this.onDaily,
    required this.onStats,
    required this.onSettings,
    this.now = DateTime.now,
  });

  final bool canContinue;
  final String currentLevel;
  final String currentTime;
  final int currentFill;
  final Map<DateTime, String> completedDays;
  final DateTime? currentDaily;
  final VoidCallback onContinue;
  final ValueChanged<SudokuDifficulty> onPlay;
  final ValueChanged<DateTime> onDaily;
  final VoidCallback onStats;
  final VoidCallback onSettings;
  final DateTime Function() now;

  @override
  State<StitchHomeScreen> createState() => _StitchHomeScreenState();
}

Future<bool?> showStitchDiscardDialog(
  BuildContext context, {
  required String currentLevel,
  required bool updated,
  Offset? anchorPoint,
}) => showSudokuConfirmation(
  context,
  title: 'Start a new game?',
  message:
      '${updated ? 'Your progress changed. ' : ''}'
      'Your current $currentLevel game will be replaced.',
  confirmLabel: 'Start New',
  anchorPoint: anchorPoint,
  cancelResult: null,
);

class _StitchHomeScreenState extends State<StitchHomeScreen> {
  SudokuDifficulty _difficulty = SudokuDifficulty.medium;
  late DateTime _selectedDate;
  Timer? _midnight;

  @override
  void initState() {
    super.initState();
    final today = DateUtils.dateOnly(widget.now());
    final current = widget.currentDaily;
    final candidate = current == null ? today : DateUtils.dateOnly(current);
    _selectedDate = candidate.isAfter(today) ? today : candidate;
    _scheduleMidnight();
  }

  void _scheduleMidnight() {
    final now = widget.now();
    final today = DateUtils.dateOnly(now);
    final tomorrow = DateTime(now.year, now.month, now.day + 1);
    _midnight = Timer(tomorrow.difference(now), () {
      setState(() {
        if (_selectedDate == today && widget.currentDaily == null) {
          _selectedDate = DateUtils.dateOnly(widget.now());
        }
      });
      _scheduleMidnight();
    });
  }

  @override
  void dispose() {
    _midnight?.cancel();
    super.dispose();
  }

  void _playDaily() {
    final today = DateUtils.dateOnly(widget.now());
    if (_selectedDate.isAfter(today)) {
      setState(() => _selectedDate = today);
      _midnight?.cancel();
      _scheduleMidnight();
      return;
    }
    widget.onDaily(_selectedDate);
  }

  Future<void> _chooseDailyDate() async {
    var first = _firstOfMonth(_selectedDate);
    final date = await showDialog<DateTime>(
      context: context,
      anchorPoint: sudokuDialogAnchor(
        Navigator.of(context, rootNavigator: true).context,
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, update) {
          final today = DateUtils.dateOnly(widget.now());
          final latest = _firstOfMonth(today);
          final month = _Month(first.isAfter(latest) ? latest : first, today);
          return SudokuChoiceDialog(
            key: ValueKey(month.first),
            title: 'Play a daily puzzle',
            child: _column(4, [
              month.navigation(
                MaterialLocalizations.of(context).formatMonthYear(month.first),
                (step) => update(() => first = month.shift(step)),
                picker: true,
              ),
              for (var day = month.playableDays; day >= 1; day--)
                _dateChoice(context, month.date(day), today),
            ]),
          );
        },
      ),
    );
    if (date != null && mounted) {
      setState(() => _selectedDate = date);
      _playDaily();
    }
  }

  Widget _dateChoice(BuildContext context, DateTime date, DateTime today) {
    final (_, _, status) = _dayProgress(date, today);
    return Semantics(
      selected: date == _selectedDate,
      child: TextButton(
        style: sudokuChoiceButtonStyle,
        onPressed: () => Navigator.pop(context, date),
        child: _column(
          0,
          [
            Text(MaterialLocalizations.of(context).formatFullDate(date)),
            if (status != null) Text(status),
          ],
          alignment: CrossAxisAlignment.start,
          size: MainAxisSize.min,
        ),
      ),
    );
  }

  (bool, String?, String?) _dayProgress(DateTime date, DateTime today) {
    final active = DateUtils.isSameDay(date, widget.currentDaily);
    final time = widget.completedDays[date];
    return (active, time, _dailyStatus(date == today, active, time));
  }

  void _moveMonth(_Month month, int step) {
    final first = month.shift(step);
    setState(() {
      _selectedDate = DateUtils.isSameMonth(first, month.today)
          ? month.today
          : step < 0
          ? DateTime(first.year, first.month + 1, 0)
          : first;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final month = _Month(
      _firstOfMonth(_selectedDate),
      DateUtils.dateOnly(widget.now()),
    );
    final actions = [
      if (theme.platform == TargetPlatform.android)
        _iconAction(
          Icons.calendar_month_outlined,
          'Choose daily date',
          _chooseDailyDate,
        ),
      _iconAction(Icons.bar_chart, 'Stats', widget.onStats),
      _iconAction(Icons.settings_outlined, 'Settings', widget.onSettings),
    ];
    final titleStyle = theme.textTheme.titleMedium;
    final title = Semantics(
      header: true,
      child: Text(
        'Cellbirch Sudoku',
        style: titleStyle?.copyWith(fontSize: 18),
      ),
    );
    return _page((context, compact) {
      final dense = widget.canContinue && month.cellCount > 35 && !compact;
      Widget gameCard(
        String label,
        Widget content,
        Widget action, {
        Key? key,
      }) => _section(
        label,
        _withAction(content, action, stacked: compact),
        key: key,
        dense: dense,
      );
      return _column(8, [
        if (compact)
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [_logo(32), ...actions, title],
          )
        else
          Row(
            spacing: 8,
            children: [
              _logo(32),
              Expanded(child: title),
              ...actions,
            ],
          ),
        if (widget.canContinue)
          gameCard(
            'IN PROGRESS',
            Semantics(
              value:
                  '${widget.currentTime}, ${widget.currentFill} of 81 cells filled',
              child: Text(widget.currentLevel, style: titleStyle),
            ),
            _playButton('Continue', widget.onContinue),
          ),
        gameCard(
          'NEW GAME',
          _difficultySelector(),
          _playButton(
            'Play',
            () => widget.onPlay(_difficulty),
            key: const ValueKey('new-game-play'),
          ),
          key: const ValueKey('new-game-card'),
        ),
        _calendar(month, compact),
      ]);
    }, fit: widget.canContinue);
  }

  Widget _difficultySelector() => Semantics(
    label: 'Select Difficulty',
    explicitChildNodes: true,
    child: Wrap(
      spacing: 4,
      children: [
        for (final difficulty in SudokuDifficulty.values)
          ChoiceChip(
            label: Text(difficultyLabel(difficulty)),
            selected: _difficulty == difficulty,
            showCheckmark: false,
            onSelected: (_) => setState(() => _difficulty = difficulty),
          ),
      ],
    ),
  );

  Widget _calendar(_Month month, bool compact) {
    final (active, time, status) = _dayProgress(_selectedDate, month.today);
    final label = MaterialLocalizations.of(context)
        .formatShortMonthDay(_selectedDate)
        .toUpperCase();
    final days = [
      for (var day = 1; day <= month.days; day++) _day(month, day, compact),
    ];
    return _section(
      'DAILY',
      _column(6, [
        month.navigation(
          month.numericLabel,
          (step) => _moveMonth(month, step),
          size: compact ? 48 : 32,
        ),
        if (compact)
          Wrap(
            spacing: 4,
            runSpacing: 4,
            children: [for (final day in days) SizedBox(width: 48, child: day)],
          )
        else
          _column(3, [
            _week([
              for (final label in 'MTWTFSS'.split(''))
                Text(label, textAlign: TextAlign.center),
            ]),
            for (var first = -month.offset; first < days.length; first += 7)
              _week([
                for (var index = first; index < first + 7; index++)
                  index >= 0 && index < days.length
                      ? days[index]
                      : const SizedBox.shrink(),
              ]),
          ]),
        _withAction(
          _column(0, [
            Text(label, style: Theme.of(context).textTheme.titleMedium),
            Text(status ?? 'Unsolved'),
          ], alignment: CrossAxisAlignment.start),
          _playButton(
            active
                ? 'Continue'
                : time != null
                ? 'Replay'
                : 'Play',
            _playDaily,
            key: const ValueKey('daily-action'),
          ),
          stacked: compact,
        ),
      ]),
    );
  }

  Widget _day(_Month month, int day, bool compact) {
    final date = month.date(day);
    final (active, time, status) = _dayProgress(date, month.today);
    final selected = date == _selectedDate;
    final enabled = day <= month.playableDays;
    final colors = Theme.of(context).colorScheme;
    final (background, foreground) = switch ((
      active,
      time != null,
      date == month.today,
    )) {
      (true, _, _) => (colors.tertiaryContainer, colors.onTertiaryContainer),
      (_, true, _) => (colors.primary, colors.onPrimary),
      (_, _, true) => (colors.primaryContainer, colors.onPrimaryContainer),
      _ => (colors.surfaceContainerHigh, colors.onSurface),
    };
    void select() => setState(() => _selectedDate = date);
    return Semantics(
      button: true,
      enabled: enabled,
      selected: selected,
      label: MaterialLocalizations.of(context).formatFullDate(date),
      value: status,
      onTap: enabled ? select : null,
      excludeSemantics: true,
      child: TextButton(
        onPressed: enabled ? select : null,
        style: TextButton.styleFrom(
          foregroundColor: foreground,
          backgroundColor: background,
          disabledBackgroundColor: colors.surfaceContainerLow,
          minimumSize: Size(0, compact ? 48 : 36),
          maximumSize: compact ? const Size(48, 48) : null,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: EdgeInsets.zero,
          side: selected ? BorderSide(color: colors.outline, width: 2) : null,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
        ),
        child: FittedBox(fit: BoxFit.scaleDown, child: Text('$day')),
      ),
    );
  }
}

Widget _logo(double width) => Image.asset(
  'assets/cellbirch_icon.png',
  width: width,
  excludeFromSemantics: true,
);

Widget _page(Widget Function(BuildContext, bool) build, {bool fit = false}) =>
    SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 448),
          child: LayoutBuilder(
            builder: (context, size) {
              final scale = MediaQuery.textScalerOf(context).scale(14);
              final child = Padding(
                padding: const EdgeInsets.all(12),
                child: build(context, size.maxWidth < 364 || scale > 20),
              );
              if (!fit ||
                  size.maxWidth < 390 ||
                  size.maxHeight < 590 ||
                  scale > 14) {
                return SingleChildScrollView(primary: false, child: child);
              }
              return FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.topCenter,
                child: SizedBox(width: size.maxWidth, child: child),
              );
            },
          ),
        ),
      ),
    );

Widget _section(String label, Widget child, {Key? key, bool dense = false}) =>
    Card(
      key: key,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: dense ? 4 : 8),
        child: _column(4, [Semantics(header: true, child: Text(label)), child]),
      ),
    );

Widget _withAction(Widget content, Widget action, {required bool stacked}) =>
    stacked
    ? _column(6, [content, action])
    : Row(
        spacing: 8,
        children: [
          Expanded(child: content),
          action,
        ],
      );

Widget _column(
  double spacing,
  List<Widget> children, {
  CrossAxisAlignment alignment = CrossAxisAlignment.stretch,
  MainAxisSize size = MainAxisSize.max,
}) => Column(
  spacing: spacing,
  crossAxisAlignment: alignment,
  mainAxisSize: size,
  children: children,
);

Widget _week(List<Widget> days) =>
    Row(spacing: 3, children: [for (final day in days) Expanded(child: day)]);

Widget _playButton(String label, VoidCallback onPressed, {Key? key}) =>
    FilledButton(
      key: key,
      onPressed: onPressed,
      style: FilledButton.styleFrom(minimumSize: const Size(88, 48)),
      child: Text(label, textAlign: TextAlign.center),
    );

String? _dailyStatus(bool today, bool inProgress, String? completedTime) {
  final parts = [
    if (today) 'Today',
    if (inProgress)
      'In progress'
    else if (completedTime != null)
      'Solved, $completedTime',
  ];
  return parts.isEmpty ? null : parts.join(', ');
}

DateTime _firstOfMonth(DateTime date) => DateTime(date.year, date.month);

class _Month {
  _Month(this.first, this.today)
    : days = DateUtils.getDaysInMonth(first.year, first.month);

  final DateTime first;
  final DateTime today;
  final int days;

  bool get isCurrent => DateUtils.isSameMonth(first, today);
  int get playableDays => isCurrent
      ? today.day
      : first.isAfter(today)
      ? 0
      : days;
  int get offset => first.weekday - DateTime.monday;
  int get cellCount => offset + days;
  String get numericLabel =>
      '${first.year}.${first.month.toString().padLeft(2, '0')}';

  DateTime date(int day) => DateTime(first.year, first.month, day);
  DateTime shift(int step) => DateTime(first.year, first.month + step);

  Widget navigation(
    String label,
    ValueChanged<int> move, {
    double size = kMinInteractiveDimension,
    bool picker = false,
  }) {
    final previous = _iconAction(
      Icons.chevron_left,
      'Previous month',
      () => move(-1),
      size: size,
    );
    final next = _iconAction(
      Icons.chevron_right,
      'Next month',
      isCurrent ? null : () => move(1),
      size: size,
    );
    final heading = Text(label, textAlign: TextAlign.center);
    if (picker) {
      return _column(4, [
        heading,
        Wrap(alignment: WrapAlignment.spaceBetween, children: [previous, next]),
      ]);
    }
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [previous, heading, next],
    );
  }
}

Widget _iconAction(
  IconData icon,
  String label,
  VoidCallback? onTap, {
  double size = kMinInteractiveDimension,
}) => SizedBox.square(
  dimension: size,
  child: IconButton(
    onPressed: onTap,
    tooltip: label,
    padding: EdgeInsets.zero,
    iconSize: 20,
    icon: Icon(icon),
  ),
);
