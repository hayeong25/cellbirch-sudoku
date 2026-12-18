import 'package:material_ui/material_ui.dart';

import '../game/puzzle_catalog.dart';
import 'sudoku_viewport.dart';

const _surface = Color(0xFF181B20);
const _panelColor = Color(0xFF1E2228);
const _raised = Color(0xFF232830);
const _switchOff = Color(0xFF2B313B);
const _rule = Color(0xFF323844);
const _ink = Color(0xFFEAE7DF);
const _muted = Color(0xFFA6ABB4);
const _mint = Color(0xFF6FD0A8);
const _onMint = Color(0xFF111B16);
const _error = Color(0xFFE87C75);
const _ruleSide = BorderSide(color: _rule);
const _buttonRadius = BorderRadius.all(Radius.circular(2));

const _headline = TextStyle(
  fontFamily: 'Noto Sans KR',
  fontSize: 18,
  height: 24 / 18,
  letterSpacing: -0.2,
  fontWeight: FontWeight.w700,
  color: _ink,
);
const _title = TextStyle(
  fontFamily: 'Noto Sans KR',
  fontSize: 13,
  height: 16 / 13,
  fontWeight: FontWeight.w600,
  color: _ink,
);
const _body = TextStyle(
  fontFamily: 'Noto Sans KR',
  fontSize: 14,
  height: 20 / 14,
  fontWeight: FontWeight.w400,
  color: _muted,
);
const _meta = TextStyle(
  fontFamily: 'JetBrains Mono',
  fontSize: 12,
  height: 16 / 12,
  letterSpacing: 0.2,
  fontWeight: FontWeight.w500,
  color: _muted,
);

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
  autoCheck,
  highlightSame,
  autoClearNotes,
  timer,
  haptics,
  sound,
}

enum _ResetState { ready, confirm, reset }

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

  Widget _toggle(
    StitchSetting setting,
    String label,
    IconData icon, [
    String? description,
  ]) {
    final enabled = widget.enabled.contains(setting);
    final iconColor = enabled ? _mint : _muted;
    return Semantics(
      toggled: enabled,
      child: InkWell(
        onTap: () => widget.onToggle(setting),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: _SettingsRow(
            leading: Icon(icon, size: 20, color: iconColor),
            label: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: _title),
                if (description != null)
                  Text(
                    description,
                    style: _body.copyWith(fontSize: 12, height: 14 / 12),
                  ),
              ],
            ),
            trailing: AnimatedContainer(
              duration: const Duration(milliseconds: 80),
              width: 48,
              height: 24,
              padding: const EdgeInsets.all(3),
              alignment: enabled ? Alignment.centerRight : Alignment.centerLeft,
              decoration: BoxDecoration(
                color: enabled ? _mint : _switchOff,
                border: Border.all(color: enabled ? _mint : _rule),
              ),
              child: SizedBox.square(
                dimension: 16,
                child: ColoredBox(color: enabled ? _onMint : _muted),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _resetStats() {
    final confirmed = _resetState == _ResetState.confirm;
    setState(() {
      _resetState = confirmed ? _ResetState.reset : _ResetState.confirm;
    });
    if (confirmed) widget.onResetStats();
  }

  @override
  Widget build(BuildContext context) {
    final resetLabel = switch (_resetState) {
      _ResetState.ready => 'Reset Stats',
      _ResetState.confirm => 'Tap again to confirm',
      _ResetState.reset => 'Stats Reset',
    };
    return _SecondaryPage(
      header: _ConsoleBar(
        leading: _BackButton(onBack: widget.onBack),
        title: 'Settings',
        trailing: widget.version,
      ),
      content: Column(
        spacing: 12,
        children: [
          _Panel(
            children: [
              const _PanelHeader('GAMEPLAY', trailing: Icons.tune_outlined),
              _toggle(
                StitchSetting.autoCheck,
                'Auto-Check',
                Icons.error_outline,
                'Highlight incorrect numbers',
              ),
              const _Divider(),
              _toggle(
                StitchSetting.highlightSame,
                'Highlight Matches',
                Icons.filter_center_focus_outlined,
                'Same as the selected digit',
              ),
              const _Divider(),
              _toggle(
                StitchSetting.autoClearNotes,
                'Auto-Clear Notes',
                Icons.edit_off_outlined,
                'Remove matching notes',
              ),
              const _Divider(),
              _toggle(
                StitchSetting.timer,
                'Timer',
                Icons.timer_outlined,
                'Show the timer',
              ),
            ],
          ),
          _Panel(
            children: [
              const _PanelHeader(
                'SOUND & HAPTICS',
                trailing: Icons.vibration_outlined,
              ),
              _toggle(StitchSetting.sound, 'Sound', Icons.volume_up_outlined),
              const _Divider(),
              _toggle(
                StitchSetting.haptics,
                'Haptics',
                Icons.vibration_outlined,
              ),
            ],
          ),
          _Panel(
            children: [
              if (widget.onPrivacy != null) ...[
                _SettingsAction(
                  label: 'Privacy Policy',
                  leading: Icons.privacy_tip_outlined,
                  onPressed: widget.onPrivacy!,
                ),
                const _Divider(),
              ],
              _SettingsAction(
                label: resetLabel,
                leading: Icons.delete_outline,
                onPressed: _resetStats,
                destructive: true,
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SecondaryPage extends StatelessWidget {
  const _SecondaryPage({required this.header, required this.content});

  final Widget header;
  final Widget content;

  @override
  Widget build(BuildContext context) {
    final pageContent = Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        spacing: 24,
        children: [content],
      ),
    );
    return Scaffold(
      backgroundColor: _surface,
      body: SudokuViewport(
        child: Center(
          child: Container(
            constraints: const BoxConstraints(maxWidth: 448),
            decoration: const BoxDecoration(
              border: Border(left: _ruleSide, right: _ruleSide),
            ),
            child: LayoutBuilder(
              builder: (context, viewport) {
                if (viewport.maxHeight < 250) {
                  return SingleChildScrollView(
                    primary: false,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [header, pageContent],
                    ),
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: pageContent,
                              ),
                            ),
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

class _ConsoleBar extends StatelessWidget {
  const _ConsoleBar({required this.leading, this.title, this.trailing});

  final Widget leading;
  final String? title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final title = this.title;
    final trailing = this.trailing;
    final leadingBox = ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 36),
      child: Center(widthFactor: 1, child: leading),
    );
    final heading = title == null
        ? null
        : Semantics(header: true, child: Text(title, style: _headline));
    final version = trailing == null
        ? null
        : Text(trailing, textAlign: TextAlign.end, style: _meta);
    double textWidth(String text, TextStyle style) => TextPainter.computeWidth(
      text: TextSpan(text: text, style: style),
      textDirection: Directionality.of(context),
      textScaler: MediaQuery.textScalerOf(context),
    );
    const gap = 8.0;
    final inlineWidth =
        kMinInteractiveDimension +
        (title == null ? 0 : gap + textWidth(title, _headline)) +
        (trailing == null ? 0 : gap + textWidth(trailing, _meta));
    return Container(
      decoration: const BoxDecoration(border: Border(bottom: _ruleSide)),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < inlineWidth && heading != null) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: [
                Row(
                  spacing: gap,
                  children: [
                    leadingBox,
                    if (version != null)
                      Expanded(
                        child: FittedBox(
                          alignment: Alignment.centerRight,
                          fit: BoxFit.scaleDown,
                          child: version,
                        ),
                      ),
                  ],
                ),
                FittedBox(
                  alignment: Alignment.centerLeft,
                  fit: BoxFit.scaleDown,
                  child: heading,
                ),
              ],
            );
          }
          return Row(
            spacing: gap,
            children: [
              leadingBox,
              if (heading != null) Expanded(child: heading),
              if (version != null) version,
            ],
          );
        },
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  const _BackButton({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: 'Back to Home',
      child: Material(
        color: _raised,
        shape: const RoundedRectangleBorder(
          side: _ruleSide,
          borderRadius: _buttonRadius,
        ),
        child: InkWell(
          borderRadius: _buttonRadius,
          onTap: onBack,
          child: const SizedBox.square(
            dimension: kMinInteractiveDimension,
            child: Icon(Icons.arrow_back, size: 20, color: _ink),
          ),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: _panelColor,
      shape: const Border.fromBorderSide(_ruleSide),
      child: Padding(
        padding: const EdgeInsets.all(1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      ),
    );
  }
}

class _PanelHeader extends StatelessWidget {
  const _PanelHeader(this.label, {this.trailing});

  final String label;
  final IconData? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: _raised,
        border: Border(bottom: _ruleSide),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      child: Row(
        spacing: 4,
        children: [
          Expanded(child: Text(label, style: _meta)),
          if (trailing != null) Icon(trailing, size: 16, color: _mint),
        ],
      ),
    );
  }
}

class _Divider extends StatelessWidget {
  const _Divider();

  @override
  Widget build(BuildContext context) {
    return const SizedBox(height: 1, child: ColoredBox(color: _rule));
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.leading,
    required this.label,
    required this.trailing,
  });

  final Widget leading;
  final Widget label;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      if (constraints.maxWidth < 130) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [leading, trailing],
            ),
            label,
          ],
        );
      }
      return Row(
        spacing: 12,
        children: [
          leading,
          Expanded(child: label),
          trailing,
        ],
      );
    },
  );
}

class _SettingsAction extends StatelessWidget {
  const _SettingsAction({
    required this.label,
    required this.leading,
    required this.onPressed,
    this.destructive = false,
  });

  final String label;
  final IconData leading;
  final VoidCallback onPressed;
  final bool destructive;

  @override
  Widget build(BuildContext context) {
    final iconColor = destructive ? _error : _muted;
    return Semantics(
      button: true,
      liveRegion: destructive,
      child: InkWell(
        onTap: onPressed,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: _SettingsRow(
            leading: Icon(leading, size: 20, color: iconColor),
            label: Text(
              label,
              style: destructive ? _title.copyWith(color: _error) : _title,
            ),
            trailing: Icon(Icons.chevron_right, size: 18, color: iconColor),
          ),
        ),
      ),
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
