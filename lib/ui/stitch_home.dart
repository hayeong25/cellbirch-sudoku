import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../game/puzzle_catalog.dart';
import 'sudoku_dialogs.dart';
import 'sudoku_viewport.dart';

const _panel = Color(0xFF1E2228);
const _strip = Color(0xFF232830);
const _raised = Color(0xFF2B313B);
const _line = Color(0xFF323844);
const _ink = Color(0xFFEAE7DF);
const _muted = Color(0xFFA6ABB4);
const _mint = Color(0xFF6FD0A8);
const _darkInk = Color(0xFF111B16);
const _mintPanel = Color(0xFF1F3B2F);
const _amber = Color(0xFFE6BD72);

const _headline = TextStyle(
  fontFamily: 'Noto Sans KR',
  fontSize: 18,
  fontWeight: FontWeight.w700,
  height: 24 / 18,
  letterSpacing: -0.2,
  color: _ink,
);
const _body = TextStyle(
  fontFamily: 'Noto Sans KR',
  fontSize: 14,
  height: 20 / 14,
  color: _muted,
);
const _label = TextStyle(
  fontFamily: 'Noto Sans KR',
  fontSize: 13,
  fontWeight: FontWeight.w600,
  height: 18 / 13,
);
const _mono = TextStyle(
  fontFamily: 'JetBrains Mono',
  fontSize: 12,
  fontWeight: FontWeight.w500,
  height: 16 / 12,
  letterSpacing: 0.2,
  color: _muted,
);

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
}) => showDialog<bool>(
  context: context,
  anchorPoint: anchorPoint,
  barrierColor: const Color(0xD9181B20),
  builder: (dialogContext) => Dialog(
    insetPadding: const EdgeInsets.all(16),
    shape: const RoundedRectangleBorder(),
    backgroundColor: _panel,
    elevation: 0,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 384),
      child: _Card(
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _CardHeader(Icons.warning_amber, 'GAME IN PROGRESS'),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 8,
                  children: [
                    const Text('Start a new game?', style: _headline),
                    Text(
                      updated
                          ? 'Your progress changed. Your current $currentLevel game will be replaced.'
                          : 'Your current $currentLevel game will be replaced.',
                      style: _body,
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: _Action(
                        label: 'Cancel',
                        minHeight: kMinInteractiveDimension,
                        primary: false,
                        onTap: () => Navigator.pop(dialogContext),
                      ),
                    ),
                    Expanded(
                      child: _Action(
                        label: 'Start New',
                        minHeight: kMinInteractiveDimension,
                        onTap: () => Navigator.pop(dialogContext, true),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  ),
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
    var month = DateTime(_selectedDate.year, _selectedDate.month);
    final date = await showDialog<DateTime>(
      context: context,
      anchorPoint: sudokuDialogAnchor(
        Navigator.of(context, rootNavigator: true).context,
      ),
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final today = DateUtils.dateOnly(widget.now());
          final latestMonth = DateTime(today.year, today.month);
          final shown = month.isAfter(latestMonth) ? latestMonth : month;
          final isCurrentMonth = shown == latestMonth;
          final lastDay = isCurrentMonth
              ? today.day
              : DateUtils.getDaysInMonth(shown.year, shown.month);
          final localizations = MaterialLocalizations.of(context);
          return SudokuChoiceDialog(
            key: ValueKey(shown),
            title: 'Play a daily puzzle',
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Text(
                  localizations.formatMonthYear(shown),
                  textAlign: TextAlign.center,
                ),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  children: [
                    _IconAction(
                      Icons.chevron_left,
                      'Previous month',
                      () => setDialogState(
                        () => month = DateTime(shown.year, shown.month - 1),
                      ),
                    ),
                    _IconAction(
                      Icons.chevron_right,
                      'Next month',
                      isCurrentMonth
                          ? null
                          : () => setDialogState(
                              () =>
                                  month = DateTime(shown.year, shown.month + 1),
                            ),
                    ),
                  ],
                ),
                for (var day = lastDay; day >= 1; day--)
                  _dailyDateChoice(
                    dialogContext,
                    DateTime(shown.year, shown.month, day),
                    today,
                  ),
              ],
            ),
          );
        },
      ),
    );
    if (date != null && mounted) {
      setState(() => _selectedDate = date);
      _playDaily();
    }
  }

  Widget _dailyDateChoice(BuildContext context, DateTime date, DateTime today) {
    final inProgress = DateUtils.isSameDay(date, widget.currentDaily);
    final status = _dailyStatus(
      date == today,
      inProgress,
      widget.completedDays[date],
    );
    return Semantics(
      selected: date == _selectedDate,
      child: TextButton(
        style: sudokuChoiceButtonStyle,
        onPressed: () => Navigator.pop(context, date),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(MaterialLocalizations.of(context).formatFullDate(date)),
            if (status != null) Text(status),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final month = DateTime(_selectedDate.year, _selectedDate.month);
    final dayCount = DateUtils.getDaysInMonth(month.year, month.month);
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
      final dense =
          widget.canContinue &&
          (month.weekday - DateTime.monday + dayCount) > 35 &&
          !compact;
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
        _calendarCard(month, dayCount, scroll: compact),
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

  void _moveMonth(int direction, DateTime today) {
    final first = DateTime(_selectedDate.year, _selectedDate.month + direction);
    final last = DateTime(first.year, first.month + 1, 0);
    setState(() {
      _selectedDate = DateUtils.isSameMonth(first, today)
          ? today
          : direction < 0
          ? last
          : first;
    });
  }

  Widget _calendarCard(DateTime month, int dayCount, {required bool scroll}) {
    const months = [
      'JAN',
      'FEB',
      'MAR',
      'APR',
      'MAY',
      'JUN',
      'JUL',
      'AUG',
      'SEP',
      'OCT',
      'NOV',
      'DEC',
    ];
    final today = DateUtils.dateOnly(widget.now());
    final offset = month.weekday - DateTime.monday;
    final completed = widget.completedDays;
    final current = widget.currentDaily;
    final activeDay = current == null ? null : DateUtils.dateOnly(current);
    final inProgress = activeDay == _selectedDate;
    final clearTime = completed[_selectedDate];
    final solved = clearTime != null;
    final isToday = DateUtils.isSameDay(_selectedDate, today);
    final dayLabel = _selectedDate.day.toString().padLeft(2, '0');
    final dateStatus = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Text('${months[month.month - 1]} $dayLabel', style: _headline),
        _CardLabel(
          inProgress
              ? Icons.timelapse
              : solved
              ? Icons.check_circle_outline
              : Icons.today_outlined,
          inProgress
              ? 'IN PROGRESS'
              : solved
              ? 'SOLVED · $clearTime'
              : isToday
              ? 'TODAY'
              : 'UNSOLVED',
        ),
      ],
    );
    final action = _Action(
      key: const ValueKey('daily-action'),
      label: inProgress
          ? 'Continue'
          : solved
          ? 'Replay'
          : 'Play',
      playIcon: true,
      minHeight: scroll ? kMinInteractiveDimension : 0,
      onTap: _playDaily,
    );
    final previousMonth = _IconAction(
      Icons.chevron_left,
      'Previous month',
      () => _moveMonth(-1, today),
      size: scroll ? kMinInteractiveDimension : 28,
      compactIcon: true,
    );
    final nextMonth = _IconAction(
      Icons.chevron_right,
      'Next month',
      DateUtils.isSameMonth(month, today) ? null : () => _moveMonth(1, today),
      size: scroll ? kMinInteractiveDimension : 28,
      compactIcon: true,
    );
    final monthLabel = Text(
      '${month.year}.${month.month.toString().padLeft(2, '0')}',
      textAlign: TextAlign.center,
      style: _mono.copyWith(color: _ink),
    );
    Widget dayTile(int day) => _calendarDay(
      month,
      day,
      dayCount,
      today,
      completed,
      activeDay,
      height: scroll ? kMinInteractiveDimension : 40,
    );

    return _Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CardHeader(
            Icons.today_outlined,
            'DAILY',
            stackTrailing: scroll,
            trailing: scroll
                ? Column(
                    spacing: 4,
                    children: [
                      monthLabel,
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        spacing: 2,
                        runSpacing: 4,
                        children: [previousMonth, nextMonth],
                      ),
                    ],
                  )
                : Row(
                    spacing: 4,
                    children: [previousMonth, monthLabel, nextMonth],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: scroll
                ? Wrap(
                    spacing: 2,
                    runSpacing: 4,
                    children: [
                      for (var day = 1; day <= dayCount; day++)
                        SizedBox(
                          width: kMinInteractiveDimension,
                          child: dayTile(day),
                        ),
                    ],
                  )
                : Column(
                    spacing: 4,
                    children: [
                      Row(
                        spacing: 4,
                        children: [
                          for (final weekday in const [
                            'M',
                            'T',
                            'W',
                            'T',
                            'F',
                            'S',
                            'S',
                          ])
                            Expanded(
                              child: Text(
                                weekday,
                                textAlign: TextAlign.center,
                                style: _mono,
                              ),
                            ),
                        ],
                      ),
                      for (var week = 0; week * 7 < offset + dayCount; week++)
                        Row(
                          spacing: 4,
                          children: [
                            for (var column = 0; column < 7; column++)
                              Expanded(
                                child: dayTile(week * 7 + column - offset + 1),
                              ),
                          ],
                        ),
                    ],
                  ),
          ),
          Container(
            decoration: const BoxDecoration(
              border: Border(top: BorderSide(color: _line)),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: scroll
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 8,
                    children: [dateStatus, action],
                  )
                : Row(
                    spacing: 12,
                    children: [
                      Expanded(child: dateStatus),
                      SizedBox(width: 128, child: action),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _calendarDay(
    DateTime month,
    int day,
    int dayCount,
    DateTime today,
    Map<DateTime, String> completed,
    DateTime? activeDay, {
    required double height,
  }) {
    if (day < 1 || day > dayCount) return const SizedBox.shrink();
    final date = DateTime(month.year, month.month, day);
    final inProgress = date == activeDay;
    final solved = !inProgress && completed.containsKey(date);
    final isToday = date == today;
    final future = date.isAfter(today);
    final selected = date == _selectedDate;
    final status = _dailyStatus(isToday, inProgress, completed[date]);
    final fill = inProgress
        ? _raised
        : solved
        ? _mint
        : isToday
        ? _mintPanel
        : future
        ? _strip
        : _raised;
    final ink = inProgress
        ? _amber
        : solved
        ? _darkInk
        : isToday
        ? _mint
        : future
        ? _muted
        : _ink;
    final border = selected || isToday || inProgress
        ? Border.all(
            color: inProgress
                ? _amber
                : solved
                ? _ink
                : _mint,
            width: selected && (isToday || solved || inProgress) ? 2 : 1,
          )
        : null;

    return Semantics(
      button: true,
      selected: selected,
      enabled: !future,
      label: MaterialLocalizations.of(context).formatFullDate(date),
      value: status,
      child: Material(
        color: fill,
        child: InkWell(
          onTap: future ? null : () => setState(() => _selectedDate = date),
          child: SizedBox(
            height: height,
            child: Ink(
              decoration: BoxDecoration(border: border),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        '$day',
                        textAlign: TextAlign.center,
                        style: _mono.copyWith(color: ink),
                        semanticsLabel: '',
                      ),
                    ),
                  ),
                  if (inProgress)
                    const Positioned(
                      bottom: 2,
                      child: ColoredBox(
                        color: _amber,
                        child: SizedBox(width: 10, height: 2),
                      ),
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

class _Card extends StatelessWidget {
  const _Card({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: _panel,
      border: Border.all(color: _line),
    ),
    child: child,
  );
}

class _CardHeader extends StatelessWidget {
  const _CardHeader(
    this.icon,
    this.label, {
    this.trailing,
    this.stackTrailing = false,
  });

  final IconData icon;
  final String label;
  final Widget? trailing;
  final bool stackTrailing;

  @override
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(
      horizontal: 12,
      vertical: trailing == null ? 8 : 4,
    ),
    decoration: const BoxDecoration(
      color: _strip,
      border: Border(bottom: BorderSide(color: _line)),
    ),
    child: stackTrailing
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 4,
            children: [_CardLabel(icon, label), ?trailing],
          )
        : Row(
            children: [
              Expanded(child: _CardLabel(icon, label)),
              ?trailing,
            ],
          ),
  );
}

class _CardLabel extends StatelessWidget {
  const _CardLabel(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Row(
    spacing: 4,
    children: [
      Icon(icon, color: _mint, size: 14),
      Flexible(child: Text(label, style: _mono)),
    ],
  );
}

class _Action extends StatelessWidget {
  const _Action({
    super.key,
    required this.label,
    required this.onTap,
    this.playIcon = false,
    this.primary = true,
    this.minHeight = 0,
  });

  final String label;
  final VoidCallback onTap;
  final bool playIcon;
  final bool primary;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final color = primary ? _darkInk : _ink;
    return ConstrainedBox(
      constraints: BoxConstraints(minHeight: minHeight),
      child: SizedBox(
        child: Material(
          color: primary ? _mint : _strip,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(2),
            side: BorderSide(color: primary ? _mint : _line),
          ),
          clipBehavior: Clip.antiAlias,
          child: Semantics(
            button: true,
            child: InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 9,
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  spacing: 4,
                  children: [
                    if (playIcon)
                      Icon(Icons.play_arrow, color: color, size: 20),
                    Flexible(
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: _label.copyWith(color: color),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _IconAction extends StatelessWidget {
  const _IconAction(
    this.icon,
    this.label,
    this.onTap, {
    this.size = kMinInteractiveDimension,
    this.compactIcon = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final double size;
  final bool compactIcon;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: IconButton(
      onPressed: onTap,
      tooltip: label,
      padding: EdgeInsets.zero,
      color: compactIcon ? _muted : _ink,
      disabledColor: _muted.withValues(alpha: 0.45),
      iconSize: compactIcon ? 16 : 20,
      icon: Icon(icon),
    ),
  );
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

Widget _playButton(String label, VoidCallback onPressed, {Key? key}) =>
    FilledButton(
      key: key,
      onPressed: onPressed,
      style: FilledButton.styleFrom(minimumSize: const Size(88, 48)),
      child: Text(label, textAlign: TextAlign.center),
    );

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
