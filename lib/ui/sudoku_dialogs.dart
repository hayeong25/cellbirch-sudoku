import 'package:material_ui/material_ui.dart';

import '../game/puzzle_catalog.dart';

String difficultyLabel(SudokuDifficulty difficulty) => switch (difficulty) {
  SudokuDifficulty.easy => 'Easy',
  SudokuDifficulty.medium => 'Normal',
  SudokuDifficulty.hard => 'Hard',
};

final sudokuChoiceButtonStyle = TextButton.styleFrom(
  minimumSize: const Size.square(kMinInteractiveDimension),
  visualDensity: VisualDensity.standard,
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  alignment: AlignmentDirectional.centerStart,
  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
);

class SudokuChoiceDialog extends StatelessWidget {
  const SudokuChoiceDialog({
    required this.title,
    required this.child,
    this.extraAction,
    super.key,
  });

  final String title;
  final Widget child;
  final Widget? extraAction;

  @override
  Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(8),
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 384),
      child: SingleChildScrollView(
        key: ValueKey(title),
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 4,
          children: [
            Semantics(
              header: true,
              child: Text(title, style: Theme.of(context).textTheme.titleLarge),
            ),
            Wrap(
              spacing: 4,
              children: [
                TextButton(
                  style: sudokuChoiceButtonStyle,
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Cancel'),
                ),
                if (extraAction case final action?) action,
              ],
            ),
            child,
          ],
        ),
      ),
    ),
  );
}

Future<bool?> showResetDialog(BuildContext context, {Offset? anchorPoint}) =>
    _showNewPuzzleConfirmation(
      context,
      title: 'Discard saved progress?',
      message: 'Your current puzzle progress will be lost.',
      anchorPoint: anchorPoint,
    );

Future<bool?> _showNewPuzzleConfirmation(
  BuildContext context, {
  required String title,
  required String message,
  Offset? anchorPoint,
}) => showDialog<bool>(
  context: context,
  anchorPoint: anchorPoint,
  builder: (dialogContext) => AlertDialog(
    scrollable: true,
    title: Text(title),
    content: Text(message),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(dialogContext).pop(false),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.of(dialogContext).pop(true),
        child: const Text('Start new puzzle'),
      ),
    ],
  ),
);

Future<void> showPrivacyDialog(
  BuildContext context, {
  Offset? anchorPoint,
}) async {
  final isIos = Theme.of(context).platform == TargetPlatform.iOS;
  final removal = isIos
      ? 'You can remove them by uninstalling the app.'
      : 'You can remove them by clearing the app’s storage in Settings or uninstalling it.';
  final storeName = isIos ? 'The App Store' : 'Google Play';
  final showLicenses = await showDialog<bool>(
    context: context,
    anchorPoint: anchorPoint,
    builder: (dialogContext) => AlertDialog(
      scrollable: true,
      title: const Text('Privacy Policy'),
      content: Text(
        'This app works offline without an account, ads, or analytics. '
        'It does not collect or send personal data.\n\n'
        'Your puzzle progress, notes, and undo history are stored on this device. '
        '$removal\n\n'
        '$storeName handles purchases separately.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(true),
          child: const Text('Open source licenses'),
        ),
        TextButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );

  if (showLicenses == true && context.mounted) {
    await showDialog<void>(
      context: context,
      anchorPoint: anchorPoint,
      builder: (dialogContext) => const Dialog.fullscreen(
        child: LicensePage(applicationName: 'Sudoku'),
      ),
    );
  }
}

Future<bool?> _showAlert(
  BuildContext context,
  Offset? anchorPoint,
  String title,
  String message,
  List<(String, bool?)> actions, {
  String? confirmLabel,
}) => showDialog<bool>(
  context: context,
  anchorPoint: anchorPoint,
  builder: (context) => AlertDialog(
    scrollable: true,
    insetPadding: confirmLabel == null ? null : const EdgeInsets.all(12),
    title: Text(title),
    content: Text(message),
    actions: [
      for (final (label, result) in actions)
        TextButton(
          onPressed: () => Navigator.pop(context, result),
          child: Text(label),
        ),
      if (confirmLabel != null)
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: Text(confirmLabel),
        ),
    ],
  ),
);

Future<bool?> showSudokuConfirmation(
  BuildContext context, {
  required String title,
  required String message,
  required String confirmLabel,
  Offset? anchorPoint,
  bool? cancelResult = false,
}) => _showAlert(context, anchorPoint, title, message, [
  ('Cancel', cancelResult),
], confirmLabel: confirmLabel);
