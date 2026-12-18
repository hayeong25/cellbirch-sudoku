import 'package:material_ui/material_ui.dart';

import '../game/puzzle_catalog.dart';
import 'sudoku_viewport.dart';

class StitchCompleteScreen extends StatelessWidget {
  const StitchCompleteScreen({
    required this.level,
    required this.time,
    required this.onNext,
    required this.onHome,
    this.puzzle,
    super.key,
  });

  final String level;
  final String time;
  final String? puzzle;
  final VoidCallback onNext;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    return _secondaryPage(
      header: Icon(
        Icons.emoji_events,
        color: Theme.of(context).colorScheme.primary,
      ),
      children: [
        _panel(label: 'TIME', [
          Semantics(
            header: true,
            child: Text(
              time,
              textAlign: TextAlign.center,
              style: _recordStyle(
                context,
                Theme.of(context).textTheme.displaySmall,
              ),
            ),
          ),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            children: [
              Text(level, style: Theme.of(context).textTheme.titleMedium),
              if (puzzle case final label?) Text(label),
            ],
          ),
        ]),
        FilledButton(onPressed: onNext, child: const Text('Next Puzzle')),
        OutlinedButton(onPressed: onHome, child: const Text('Home')),
      ],
    );
  }
}

class StitchStatsScreen extends StatelessWidget {
  const StitchStatsScreen({
    required this.bestTimes,
    required this.onBack,
    super.key,
  });

  final Map<SudokuDifficulty, String> bestTimes;
  final VoidCallback onBack;

  static const _difficulties = [
    (SudokuDifficulty.easy, 'Easy', Icons.signal_cellular_alt_1_bar),
    (SudokuDifficulty.medium, 'Normal', Icons.signal_cellular_alt_2_bar),
    (SudokuDifficulty.hard, 'Hard', Icons.signal_cellular_alt),
  ];

  @override
  Widget build(BuildContext context) {
    return _secondaryPage(
      header: _header('Stats', onBack),
      children: [
        _panel(label: 'BEST TIME', [
          for (final (difficulty, label, icon) in _difficulties)
            ListTile(
              leading: Icon(icon),
              title: Text(label),
              subtitle: Text(
                bestTimes[difficulty] ?? '—',
                style: _recordStyle(
                  context,
                  Theme.of(context).textTheme.titleLarge,
                ),
              ),
            ),
        ]),
      ],
    );
  }
}

enum StitchSetting {
  autoCheck('Auto-Check', Icons.error_outline, 'Highlight incorrect numbers'),
  highlightSame(
    'Highlight Matches',
    Icons.filter_center_focus_outlined,
    'Same as the selected digit',
  ),
  autoClearNotes(
    'Auto-Clear Notes',
    Icons.edit_off_outlined,
    'Remove matching notes',
  ),
  timer('Timer', Icons.timer_outlined, 'Show the timer'),
  haptics('Haptics', Icons.vibration_outlined),
  sound('Sound', Icons.volume_up_outlined);

  const StitchSetting(this._title, this._icon, [this._description]);

  final String _title;
  final IconData _icon;
  final String? _description;
}

enum _ResetState {
  ready('Reset Stats'),
  confirm('Tap again to confirm'),
  reset('Stats Reset');

  const _ResetState(this.label);

  final String label;
}

class StitchSettingsScreen extends StatefulWidget {
  const StitchSettingsScreen({
    required this.version,
    required this.enabled,
    required this.onToggle,
    required this.onResetStats,
    required this.onBack,
    this.onPrivacy,
    super.key,
  });

  final String? version;
  final Set<StitchSetting> enabled;
  final ValueChanged<StitchSetting> onToggle;
  final VoidCallback onResetStats;
  final VoidCallback onBack;
  final VoidCallback? onPrivacy;

  @override
  State<StitchSettingsScreen> createState() => _StitchSettingsScreenState();
}

class _StitchSettingsScreenState extends State<StitchSettingsScreen> {
  _ResetState _resetState = _ResetState.ready;

  void _resetStats() {
    final confirmed = _resetState == _ResetState.confirm;
    setState(() {
      _resetState = confirmed ? _ResetState.reset : _ResetState.confirm;
    });
    if (confirmed) widget.onResetStats();
  }

  @override
  Widget build(BuildContext context) {
    const feedback = [StitchSetting.sound, StitchSetting.haptics];
    Widget toggle(StitchSetting setting) => _settingsRow(
      setting._icon,
      setting._title,
      description: setting._description,
      enabled: widget.enabled.contains(setting),
      onTap: () => setState(() => widget.onToggle(setting)),
    );
    return _secondaryPage(
      header: _header('Settings', widget.onBack, version: widget.version),
      children: [
        _panel(
          [
            for (final setting in StitchSetting.values)
              if (!feedback.contains(setting)) toggle(setting),
          ],
          label: 'GAMEPLAY',
          icon: Icons.tune_outlined,
        ),
        _panel(
          feedback.map(toggle).toList(),
          label: 'SOUND & HAPTICS',
          icon: Icons.vibration_outlined,
        ),
        _panel([
          if (widget.onPrivacy case final onPrivacy?)
            _settingsRow(
              Icons.privacy_tip_outlined,
              'Privacy Policy',
              onTap: onPrivacy,
            ),
          Semantics(
            liveRegion: true,
            child: _settingsRow(
              Icons.delete_outline,
              _resetState.label,
              color: Theme.of(context).colorScheme.error,
              onTap: _resetStats,
            ),
          ),
        ]),
      ],
    );
  }
}

Widget _secondaryPage({
  required Widget header,
  required List<Widget> children,
}) => Scaffold(
  body: SudokuViewport(
    child: Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 448),
        child: LayoutBuilder(
          builder: (context, size) {
            final short = size.maxHeight < 250;
            const padding = EdgeInsets.all(12);
            final body = SingleChildScrollView(
              padding: padding,
              child: _column([if (short) header, ...children], spacing: 12),
            );
            return short
                ? body
                : _column([
                    Padding(
                      padding: padding.copyWith(top: 0, bottom: 0),
                      child: header,
                    ),
                    Expanded(child: body),
                  ]);
          },
        ),
      ),
    ),
  ),
);

TextStyle? _recordStyle(BuildContext context, TextStyle? style) =>
    style?.copyWith(
      color: Theme.of(context).colorScheme.primary,
      fontFeatures: const [FontFeature.tabularFigures()],
    );

Widget _column(List<Widget> children, {double spacing = 0}) => Column(
  crossAxisAlignment: CrossAxisAlignment.stretch,
  spacing: spacing,
  children: children,
);

Widget _header(String title, VoidCallback onBack, {String? version}) =>
    _column([
      Row(
        spacing: 8,
        children: [
          IconButton(
            tooltip: 'Back to Home',
            onPressed: onBack,
            icon: const Icon(Icons.arrow_back),
          ),
          if (version != null)
            Expanded(child: _fitLabel(Text(version), Alignment.centerRight)),
        ],
      ),
      Semantics(
        header: true,
        child: _fitLabel(
          Text(title, style: const TextStyle(fontSize: 18, height: 24 / 18)),
          Alignment.centerLeft,
        ),
      ),
    ]);

Widget _fitLabel(Text label, Alignment alignment) =>
    FittedBox(fit: BoxFit.scaleDown, alignment: alignment, child: label);

Widget _panel(List<Widget> children, {String? label, IconData? icon}) => Card(
  shape: Border.all(color: const Color(0xFF323844)),
  margin: EdgeInsets.zero,
  child: _column([
    if (label != null)
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Wrap(
          spacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (icon != null)
              Icon(icon, size: 16, color: const Color(0xFF6FD0A8)),
            Semantics(header: true, child: Text(label)),
          ],
        ),
      ),
    ...children,
  ]),
);

Widget _settingsRow(
  IconData icon,
  String title, {
  String? description,
  bool? enabled,
  Color? color,
  required VoidCallback onTap,
}) {
  final label = Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: TextStyle(fontSize: 13, color: color)),
      if (description != null)
        Text(description, style: const TextStyle(fontSize: 12)),
    ],
  );
  final indicator = enabled == null
      ? Icon(Icons.chevron_right, color: color)
      : ExcludeSemantics(
          child: IgnorePointer(
            child: SizedBox(
              height: 30,
              child: Switch(value: enabled, onChanged: (_) => onTap()),
            ),
          ),
        );
  return Semantics(
    button: enabled == null,
    toggled: enabled,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        child: ExcludeFocus(
          child: LayoutBuilder(
            builder: (_, size) => size.maxWidth < 128
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [indicator, label],
                  )
                : Row(
                    spacing: 8,
                    children: [
                      Icon(icon, size: 20, color: color),
                      Expanded(child: label),
                      indicator,
                    ],
                  ),
          ),
        ),
      ),
    ),
  );
}
