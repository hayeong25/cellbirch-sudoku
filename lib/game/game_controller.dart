import 'dart:collection';

import 'package:flutter/foundation.dart';

import '../storage/game_store.dart';
import 'game_snapshot.dart';
import 'puzzle_catalog.dart';
import 'sudoku_game.dart';

typedef _Transition = SudokuState Function(SudokuState, SudokuGame);

final class PuzzleReplacement {
  const PuzzleReplacement(this.puzzleId, this.expected, this.day);

  final String puzzleId;
  final SudokuGame expected;
  final DateTime? day;
}

@immutable
final class SudokuState {
  const SudokuState({
    this.game,
    this.selectedCell,
    this.noteMode = false,
    this.storageError = false,
    this.unreadableSave = false,
    this.session = 0,
    this.puzzleReplacement,
    this.replacingPuzzle = false,
    this.showingGame = false,
    this.started = false,
    this.day,
    this.mistakes = 0,
    this.hints = 2,
  });

  final SudokuGame? game;
  final int? selectedCell;
  final bool noteMode;
  final bool storageError;
  final bool unreadableSave;
  final int session;
  final PuzzleReplacement? puzzleReplacement;
  final bool replacingPuzzle;
  final bool showingGame;
  final bool started;
  final DateTime? day;
  final int mistakes;
  final int hints;

  bool get canContinue {
    final current = game;
    return current != null &&
        (started || current.hasProgress) &&
        !current.isComplete;
  }

  SudokuState _copyWith({
    SudokuGame? game,
    int? selectedCell,
    bool? noteMode,
    bool? storageError,
    PuzzleReplacement? puzzleReplacement,
    bool clearPuzzleReplacement = false,
    bool? replacingPuzzle,
    bool? showingGame,
    int? mistakes,
    int? hints,
  }) => SudokuState(
    game: game ?? this.game,
    selectedCell: selectedCell ?? this.selectedCell,
    noteMode: noteMode ?? this.noteMode,
    storageError: storageError ?? this.storageError,
    unreadableSave: unreadableSave,
    session: session,
    puzzleReplacement: clearPuzzleReplacement
        ? null
        : puzzleReplacement ?? this.puzzleReplacement,
    replacingPuzzle: replacingPuzzle ?? this.replacingPuzzle,
    showingGame: showingGame ?? this.showingGame,
    started: started,
    day: day,
    mistakes: mistakes ?? this.mistakes,
    hints: hints ?? this.hints,
  );
}

final class GameController extends ChangeNotifier {
  GameController({
    required SudokuCatalog catalog,
    required GameStore store,
    this.restoreProgress,
    this.restoredDay,
    this.persistSnapshot,
    this.resetSnapshot,
  }) : _catalog = catalog,
       _store = store {
    ready = _enqueue(_loadGame);
  }

  final SudokuCatalog _catalog;
  final GameStore _store;
  final ({int mistakes, int hints})? Function(String? snapshot)?
  restoreProgress;
  final DateTime? restoredDay;
  final Future<void> Function(String, SudokuState)? persistSnapshot;
  final Future<void> Function(String snapshot)? resetSnapshot;
  final _waitingEdits = Queue<Future<void> Function()>();
  Future<void> _tail = Future<void>.value();
  SudokuState? _pendingSave;
  SudokuState _state = const SudokuState();
  bool _disposed = false;
  bool autoCheck = false;
  bool autoClearNotes = false;
  bool paused = false;
  String? _solutionPuzzle;
  List<int>? _solution;

  SudokuState get state => _state;
  late final Future<void> ready;

  List<int>? _solutionFor(SudokuGame game) {
    if (_solutionPuzzle != game.puzzleId) {
      _solutionPuzzle = game.puzzleId;
      _solution = game.solve();
    }
    return _solution;
  }

  Set<int> get wrongCells {
    final game = state.game;
    if (game == null || !autoCheck || game.isComplete) return const {};
    final solution = _solutionFor(game);
    if (solution == null) return game.conflicts;
    return {
      for (var cell = 0; cell < game.values.length; cell++)
        if (game.values[cell] != 0 && game.values[cell] != solution[cell]) cell,
    };
  }

  Future<void> continueGame(int session) => _showGame(session, true);
  Future<void> showEntry(int session) => _showGame(session, false);

  Future<void> _showGame(int session, bool show) => _change(
    session,
    (state, _) => show != state.showingGame && (!show || state.canContinue)
        ? state._copyWith(showingGame: show)
        : state,
  );

  Future<void> select(int cell, [int? session]) => _play(
    session,
    (state, game) =>
        cell >= 0 && cell < game.values.length && cell != state.selectedCell
        ? state._copyWith(selectedCell: cell)
        : state,
  );

  Future<void> digit(int digit, [int? session]) => _play(session, (
    state,
    game,
  ) {
    final cell = state.selectedCell;
    if (cell == null) return state;
    final solution = autoCheck && !state.noteMode ? _solutionFor(game) : null;
    final wrong = solution != null && solution[cell] != digit;
    final edited = game.input(
      cell,
      digit,
      noteMode: state.noteMode,
      clearPeerNotes: autoClearNotes && !wrong,
    );
    if (identical(game, edited)) return state;
    return state._copyWith(
      game: edited,
      mistakes: state.mistakes + (wrong ? 1 : 0),
    );
  });

  Future<void> hint([int? session]) => _play(session, (state, game) {
    if (state.hints == 0 || game.isComplete) return state;
    final solution = _solutionFor(game);
    if (solution == null) return state;
    final selected = state.selectedCell;
    final cell = selected != null && game.values[selected] != solution[selected]
        ? selected
        : Iterable<int>.generate(game.values.length).firstWhere(
            (index) => game.values[index] != solution[index],
            orElse: () => -1,
          );
    if (cell == -1) return state;
    return state._copyWith(
      game: game.input(
        cell,
        solution[cell],
        noteMode: false,
        clearPeerNotes: autoClearNotes,
      ),
      selectedCell: cell,
      hints: state.hints - 1,
    );
  });

  Future<void> toggleNotes([int? session]) =>
      _play(session, (state, _) => state._copyWith(noteMode: !state.noteMode));

  Future<void> erase([int? session]) =>
      _edit(session, (state, game) => game.erase(state.selectedCell ?? -1));

  Future<void> undo([int? session]) =>
      _edit(session, (_, game) => game.isComplete ? game : game.undo());

  Future<void> _edit(
    int? session,
    SudokuGame Function(SudokuState, SudokuGame) apply,
  ) => _play(session, (state, game) {
    final edited = apply(state, game);
    return identical(game, edited) ? state : state._copyWith(game: edited);
  });

  Future<void> newGame(
    SudokuGame expected, {
    int? session,
    String? nextPuzzleId,
    DateTime? day,
  }) => _change(session, (state, game) {
    final ids = _catalog.ids;
    final nextId =
        nextPuzzleId ?? ids[(ids.indexOf(game.puzzleId) + 1) % ids.length];
    if (!ids.contains(nextId)) return state;
    return _replacePuzzle(
      state,
      game,
      PuzzleReplacement(nextId, expected, day),
    );
  });

  Future<void> confirmPuzzleReplacement(
    PuzzleReplacement replacement,
    int session,
  ) => _change(
    session,
    (state, game) => identical(state.puzzleReplacement, replacement)
        ? _replacePuzzle(state, game, replacement)
        : state,
  );

  Future<void> dismissPuzzleReplacement(
    PuzzleReplacement replacement,
    int session,
  ) => _change(
    session,
    (state, _) => identical(state.puzzleReplacement, replacement)
        ? state._copyWith(clearPuzzleReplacement: true)
        : state,
  );

  SudokuState _replacePuzzle(
    SudokuState state,
    SudokuGame game,
    PuzzleReplacement replacement,
  ) {
    final PuzzleReplacement(:puzzleId, :expected, :day) = replacement;
    if (game != expected) {
      return state._copyWith(
        puzzleReplacement: PuzzleReplacement(puzzleId, game, day),
      );
    }
    return SudokuState(
      game: _catalog.newGame(puzzleId),
      session: state.session + 1,
      showingGame: true,
      started: true,
      day: day,
    );
  }

  Future<void> retry() => _enqueue(() async {
    if (!_state.storageError) return;
    final pending = _pendingSave;
    if (pending == null) {
      await _loadGame();
      return;
    }
    await _saveGame(pending);
    while (!_disposed && _pendingSave == null && _waitingEdits.isNotEmpty) {
      await _waitingEdits.removeFirst()();
    }
  });

  Future<void> _play(int? session, _Transition update) => _change(
    session,
    (state, game) =>
        paused || state.mistakes >= 3 ? state : update(state, game),
  );

  Future<void> resetUnreadable() => _enqueue(() async {
    final current = _state;
    if (!current.unreadableSave) return;

    final game = _catalog.newGame();
    try {
      await (resetSnapshot ?? _store.resetSnapshot)(encodeGame(game));
      _publish(SudokuState(game: game, session: current.session + 1));
    } on Exception {
      await _loadGame();
    }
  });

  Future<void> _change(int? session, _Transition update) {
    final expectedSession = session ?? _state.session;

    Future<void> edit() async {
      final current = _state;
      final game = current.game;
      if (game == null ||
          current.storageError ||
          current.session != expectedSession) {
        return;
      }

      final next = update(current, game);
      if (next.game == game && next.day == current.day) {
        _publish(next);
      } else {
        await _saveGame(next);
      }
    }

    return _enqueue(() async {
      if (_pendingSave == null) {
        await edit();
      } else {
        _waitingEdits.addLast(edit);
      }
    });
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final future = _tail.then((_) async {
      if (!_disposed) await action();
    });
    _tail = future.then<void>((_) {}, onError: (Object _, StackTrace _) {});
    return future;
  }

  Future<void> _loadGame() async {
    if (_disposed) return;
    final session = _state.session;
    try {
      final snapshot = await _store.readSnapshot();
      final game = snapshot == null
          ? _catalog.newGame()
          : decodeGame(snapshot, _catalog);
      final day = snapshot == null ? null : restoredDay;
      if (game == null ||
          (day != null && game.puzzleId != _catalog.dailyId(day))) {
        throw const UnreadableSaveException();
      }
      final progress = restoreProgress?.call(snapshot);
      _publish(
        SudokuState(
          game: game,
          session: session,
          started: progress != null || day != null,
          day: day,
          mistakes: progress?.mistakes ?? 0,
          hints: progress?.hints ?? 2,
        ),
      );
    } on Exception catch (error) {
      _publish(
        SudokuState(
          storageError: true,
          unreadableSave: error is UnreadableSaveException,
          session: session,
        ),
      );
    }
  }

  Future<void> _saveGame(SudokuState next) async {
    final current = _state;
    if (current.session != next.session) {
      _publish(
        current._copyWith(clearPuzzleReplacement: true, replacingPuzzle: true),
      );
    }

    try {
      final snapshot = encodeGame(next.game!);
      await (persistSnapshot?.call(snapshot, next) ??
          _store.writeSnapshot(snapshot));
      _pendingSave = null;
      _publish(next);
    } on Exception {
      _pendingSave = next;
      _publish(_state._copyWith(storageError: true));
    }
  }

  void _publish(SudokuState next) {
    if (_disposed || identical(_state, next)) return;
    _state = next;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _waitingEdits.clear();
    super.dispose();
  }
}
