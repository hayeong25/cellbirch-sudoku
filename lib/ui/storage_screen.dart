import 'package:material_ui/material_ui.dart';

import '../game/game_controller.dart';

final class StorageScreen extends StatelessWidget {
  const StorageScreen({
    required this.state,
    required this.onRetry,
    required this.onReset,
    required this.onShowPrivacy,
    this.onHome,
    super.key,
  });

  final SudokuState state;
  final VoidCallback onRetry, onReset, onShowPrivacy;
  final VoidCallback? onHome;

  @override
  Widget build(BuildContext context) {
    final message = switch (state) {
      SudokuState(unreadableSave: true) =>
        'Saved progress could not be opened.',
      SudokuState(storageError: true) =>
        'Your game could not be read or saved.',
      SudokuState(replacingPuzzle: true) => 'Starting your new puzzle…',
      _ => 'Loading your puzzle…',
    };

    return storageMessage(
      message,
      liveRegion: true,
      maxWidth: 416,
      actions: [
        const SizedBox(height: 12),
        if (state.storageError)
          FilledButton(onPressed: onRetry, child: const Text('Try again')),
        if (state.unreadableSave) _action('Discard saved progress?', onReset),
        if (onHome case final home?) _action('Home', home),
        _action('Privacy Policy', onShowPrivacy),
      ],
    );
  }
}

Widget _action(String label, VoidCallback callback) =>
    TextButton(onPressed: callback, child: Text(label));

Widget storageMessage(
  String message, {
  required List<Widget> actions,
  bool liveRegion = false,
  double maxWidth = double.infinity,
}) {
  final label = Text(message, textAlign: TextAlign.center);
  return Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            liveRegion ? Semantics(liveRegion: true, child: label) : label,
            ...actions,
          ],
        ),
      ),
    ),
  );
}
