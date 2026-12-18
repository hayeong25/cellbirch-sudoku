import 'dart:async';
import 'dart:math' show min;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import 'game/game_controller.dart';
import 'game/puzzle_catalog.dart';
import 'storage/game_profile.dart';
import 'storage/game_store.dart';
import 'ui/stitch_home.dart';
import 'ui/stitch_secondary.dart';
import 'ui/storage_screen.dart';
import 'ui/sudoku_dialogs.dart';
import 'ui/sudoku_screen.dart';
import 'ui/sudoku_viewport.dart';

void main() {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  LicenseRegistry.addLicense(() async* {
    final licenses = {
      'Unbounded': 'fonts/Unbounded-OFL.txt',
      'Noto Sans KR': 'fonts/NotoSansKR-OFL.txt',
      'JetBrains Mono': 'fonts/JetBrainsMono-OFL.txt',
      'Material Icons': 'material_icons_notice.txt',
      if (defaultTargetPlatform == TargetPlatform.android)
        'Android runtime dependencies': 'android-third-party-licenses.txt',
    };
    for (final license in licenses.entries) {
      yield LicenseEntryWithLineBreaks([
        license.key,
      ], await rootBundle.loadString('assets/${license.value}'));
    }
  });
  runApp(
    SudokuApp(
      firstFrameRasterized: binding.waitUntilFirstFrameRasterized,
      appVersion: PlatformGameStore.readAppVersion(),
    ),
  );
}

class SudokuApp extends StatelessWidget {
  const SudokuApp({
    super.key,
    this.catalog,
    this.store = const PlatformGameStore(),
    this.firstFrameRasterized,
    this.appVersion,
  });

  final SudokuCatalog? catalog;
  final GameStore store;
  final Future<void>? firstFrameRasterized;
  final Future<String?>? appVersion;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Cellbirch',
    debugShowCheckedModeBanner: false,
    theme: _theme,
    scrollBehavior: const MaterialScrollBehavior().copyWith(overscroll: false),
    builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: Brightness.light,
      ),
      child: child!,
    ),
    home: _SudokuHome(this),
  );

  static final _theme = ThemeData(
    fontFamily: 'Noto Sans KR',
    scaffoldBackgroundColor: const Color(0xFF181B20),
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: const Color(0xFF6FD0A8),
          brightness: Brightness.dark,
        ).copyWith(
          primary: const Color(0xFF6FD0A8),
          onPrimary: const Color(0xFF111B16),
          primaryContainer: const Color(0xFF1F3B2F),
          onPrimaryContainer: const Color(0xFFA8E8CD),
          surface: const Color(0xFF181B20),
          onSurface: const Color(0xFFEAE7DF),
          surfaceContainerLow: const Color(0xFF1E2228),
          surfaceContainer: const Color(0xFF232830),
          surfaceContainerHigh: const Color(0xFF2B313B),
          surfaceContainerHighest: const Color(0xFF353C48),
          onSurfaceVariant: const Color(0xFFA6ABB4),
          outline: const Color(0xFF606772),
          outlineVariant: const Color(0xFF323844),
          error: const Color(0xFFE87C75),
          onError: const Color(0xFF2B0D0B),
          errorContainer: const Color(0xFF4A1C1A),
          onErrorContainer: const Color(0xFFFAD2CF),
        ),
  );
}

class _SudokuHome extends StatefulWidget {
  const _SudokuHome(this.app);

  final SudokuApp app;

  @override
  State<_SudokuHome> createState() => _SudokuHomeState();
}

class _PuzzleSession {
  _PuzzleSession(this.controller, this.progress);

  final GameController controller;
  final PuzzleProgress progress;
  final clock = Stopwatch();
  SudokuState previous = const SudokuState();
  PuzzleReplacement? scheduledReplacement;
  String? snapshotFingerprint;
  bool reconcileClassicProgress = false;
  int elapsedBase = 0;
  int lastSavedSecond = 0;

  int get elapsed => elapsedBase + clock.elapsed.inSeconds;
  bool get hasMatchingProgress =>
      snapshotFingerprint != null &&
      snapshotFingerprint == progress.fingerprint;
}

class _SudokuHomeState extends State<_SudokuHome> with WidgetsBindingObserver {
  late final _PuzzleSession _classic;
  late final _PuzzleSession _daily;
  late final SudokuCatalog _catalog;
  late final GameProfile _profile;
  late _PuzzleSession _active;
  late final Set<StitchSetting> _enabled;
  Timer? _entryTimer;
  Timer? _ticker;
  Object? _startupError;
  String? _appVersion;
  bool _loaded = false;
  bool _showEntry = true;
  bool _foreground = true;
  bool _showResult = false;
  bool _choosing = false;
  bool _showStorage = true;

  GameStore get _store => widget.app.store;
  GameProfileStore? get _profileStore => switch (_store) {
    GameProfileStore store => store,
    _ => null,
  };
  GameController get _controller => _active.controller;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
    widget.app.appVersion?.then((version) {
      if (mounted && version != null && version.isNotEmpty) {
        setState(() => _appVersion = 'v$version');
      }
    });
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      await widget.app.firstFrameRasterized;
      if (!mounted) return;
      _entryTimer = Timer(const Duration(seconds: 2), () {
        setState(() => _showEntry = false);
      });
    });
  }

  Future<void> _load({bool resetProfile = false}) async {
    final profileStore = _profileStore;
    final store = _store;
    final SudokuCatalog catalog;
    final GameProfile profile;
    try {
      catalog = widget.app.catalog ?? await SudokuCatalog.load();
      if (resetProfile) await profileStore?.writeProfile('{}');
      profile = await GameProfile.load(profileStore);
      await profile.migrateLegacyDaily(store, profileStore, catalog);
    } catch (error) {
      debugPrint('Could not load Sudoku data: ${error.runtimeType}');
      if (mounted) setState(() => _startupError = error);
      return;
    }
    if (!mounted) return;
    _catalog = catalog;
    _profile = profile;
    WidgetsBinding.instance.addObserver(this);
    final savedSettings = _profile.enabledSettings;
    _enabled = savedSettings == null
        ? {
            StitchSetting.autoCheck,
            StitchSetting.highlightSame,
            StitchSetting.autoClearNotes,
            StitchSetting.haptics,
          }
        : StitchSetting.values
              .where((setting) => savedSettings.contains(setting.name))
              .toSet();
    _classic = _createSlot(store, _profile.classic);
    final dailyStore = DailyGameStore(_profile, _profileStore);
    _daily = _createSlot(dailyStore, _profile.daily, dailyStore: dailyStore);
    _active = _classic;
    _applySettings();
    setState(() => _loaded = true);
  }

  void _reload({bool resetProfile = false}) {
    if (_startupError == null) return;
    setState(() => _startupError = null);
    unawaited(_load(resetProfile: resetProfile));
  }

  Future<void> _confirmProfileReset() async {
    final confirmed = await showSudokuConfirmation(
      context,
      title: 'Reset settings and records?',
      message:
          'This clears settings, records, and Daily progress. '
          'Your Classic board is kept. Its timer, mistakes, and hints reset.',
      confirmLabel: 'Reset',
      anchorPoint: sudokuDialogAnchor(context),
    );
    if (confirmed == true && mounted) _reload(resetProfile: true);
  }

  _PuzzleSession _createSlot(
    GameStore store,
    PuzzleProgress progress, {
    DailyGameStore? dailyStore,
  }) {
    late final _PuzzleSession slot;
    slot = _PuzzleSession(
      GameController(
        catalog: _catalog,
        store: store,
        restoreProgress: (snapshot) {
          final fingerprint = snapshot == null
              ? null
              : gameSnapshotFingerprint(snapshot);
          slot.snapshotFingerprint = fingerprint;
          if (dailyStore == null) {
            slot.reconcileClassicProgress = _profile.resolveClassicProgress(
              fingerprint,
            );
          }
          if (!slot.hasMatchingProgress) return null;
          slot.elapsedBase = progress.elapsed;
          slot.lastSavedSecond = progress.elapsed;
          return (mistakes: progress.mistakes, hints: progress.hints);
        },
        restoredDay: dailyStore == null ? null : _profile.dailyDate,
        persistSnapshot: (snapshot, next) async {
          final nextProgress = PuzzleProgress(
            puzzleId: next.game!.puzzleId,
            fingerprint: gameSnapshotFingerprint(snapshot),
            elapsed: next.session == slot.controller.state.session
                ? slot.elapsed
                : 0,
            mistakes: next.mistakes,
            hints: next.hints,
          );
          if (dailyStore == null) {
            await _profile.writeClassicSnapshot(
              store,
              _profileStore,
              snapshot,
              progress: nextProgress,
            );
          } else {
            await dailyStore.writeForDay(
              snapshot,
              next.day!,
              progress: nextProgress,
            );
          }
          slot.snapshotFingerprint = nextProgress.fingerprint;
        },
        resetSnapshot: dailyStore == null
            ? (snapshot) async {
                await _profile.writeClassicSnapshot(
                  store,
                  _profileStore,
                  snapshot,
                  progress: null,
                );
                slot.snapshotFingerprint = gameSnapshotFingerprint(snapshot);
              }
            : null,
      ),
      progress,
    );
    slot.controller.addListener(() => _gameChanged(slot));
    return slot;
  }

  @override
  void dispose() {
    _entryTimer?.cancel();
    _ticker?.cancel();
    if (_loaded) {
      WidgetsBinding.instance.removeObserver(this);
      _classic.controller.dispose();
      _daily.controller.dispose();
    }
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (!_foreground && _controller.state.showingGame)
      _controller.paused = true;
    _syncClock();
    if (!_foreground) _saveProgress(_active);
    setState(() {});
  }

  void _applySettings() {
    for (final slot in [_classic, _daily]) {
      slot.controller.autoCheck = _enabled.contains(StitchSetting.autoCheck);
      slot.controller.autoClearNotes = _enabled.contains(
        StitchSetting.autoClearNotes,
      );
    }
  }

  void _syncClock() {
    final state = _controller.state;
    final shouldRun =
        _foreground &&
        _isPlaying(state) &&
        state.game?.isComplete == false &&
        state.mistakes < 3 &&
        !_controller.paused;
    final slot = _active;
    if (shouldRun && !slot.clock.isRunning) {
      slot.clock.start();
      _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
        if (slot.elapsed - slot.lastSavedSecond >= 5) _saveProgress(slot);
        if (_enabled.contains(StitchSetting.timer)) setState(() {});
      });
    } else if (!shouldRun) {
      slot.clock.stop();
      _ticker?.cancel();
    }
  }

  void _gameChanged(_PuzzleSession slot) {
    final state = slot.controller.state;
    final previous = slot.previous;
    final active = identical(slot, _active);
    final newSession = state.session != previous.session;
    final changedBoard = state.game != previous.game;
    slot.previous = state;
    final game = state.game;
    if (game != null && !_storageBlocked(state)) {
      if (newSession) {
        slot.clock
          ..stop()
          ..reset();
        slot.elapsedBase = 0;
        slot.lastSavedSecond = 0;
        if (active) _showResult = false;
        slot.controller.paused = false;
      }
      final recordCompletion =
          game.isComplete &&
          previous.game?.isComplete != true &&
          (state.showingGame ||
              (slot.hasMatchingProgress &&
                  slot.progress.puzzleId == game.puzzleId));
      if (recordCompletion) {
        slot.clock.stop();
        final elapsed = slot.elapsed;
        if (state.day case final day?) {
          _recordBest(_profile.completedDays, day, elapsed);
        } else {
          _recordBest(
            _profile.bestTimes,
            _catalog.difficultyFor(game.puzzleId),
            elapsed,
          );
        }
      }
      if (active &&
          state.showingGame &&
          previous.showingGame &&
          !previous.replacingPuzzle &&
          (state.selectedCell != previous.selectedCell || changedBoard)) {
        if (_enabled.contains(StitchSetting.haptics))
          unawaited(HapticFeedback.selectionClick());
        if (_enabled.contains(StitchSetting.sound))
          unawaited(SystemSound.play(SystemSoundType.click));
      }
      final gameplayChanged =
          newSession ||
          (previous.game != null &&
              (changedBoard || state.showingGame != previous.showingGame));
      if (recordCompletion ||
          slot.reconcileClassicProgress ||
          gameplayChanged) {
        slot.reconcileClassicProgress = false;
        _saveProgress(slot);
      }
    }
    if (active) {
      _syncClock();
      _scheduleReplacement(slot);
    }
    setState(() {});
  }

  void _saveProgress(_PuzzleSession slot) {
    final state = slot.controller.state;
    final game = state.game;
    if (game == null || state.storageError || state.replacingPuzzle) return;
    final active = state.canContinue;
    slot.progress
      ..puzzleId = active ? game.puzzleId : null
      ..fingerprint = active ? slot.snapshotFingerprint : null
      ..elapsed = active ? slot.elapsed : 0
      ..mistakes = active ? state.mistakes : 0
      ..hints = active ? state.hints : 2;
    slot.lastSavedSecond = slot.elapsed;
    unawaited(_saveProfile());
  }

  Future<void> _saveProfile({bool settings = false}) async {
    try {
      await _profile.write(_profileStore);
    } catch (error) {
      if (!settings) {
        debugPrint('Could not save the game profile: $error');
        return;
      }
      if (error is! Exception) rethrow;
      debugPrint('Could not save settings and records: $error');
      if (!mounted) return;
      final messenger = ScaffoldMessenger.of(context);
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: const Text('Settings and records could not be saved.'),
            action: SnackBarAction(
              label: 'Retry',
              onPressed: () => unawaited(_saveProfile(settings: true)),
            ),
          ),
        );
    }
  }

  Future<void> _choosePuzzle(
    _PuzzleSession slot, {
    SudokuDifficulty difficulty = SudokuDifficulty.hard,
    DateTime? day,
    bool retry = false,
  }) async {
    if (_choosing) return;
    _choosing = true;
    try {
      final controller = slot.controller;
      await controller.ready;
      if (!mounted) return;
      final shown = controller.state;
      final game = shown.game;
      if (shown.storageError) {
        _activate(slot);
        return;
      }
      if (game == null || shown.replacingPuzzle) return;
      if (!retry && day != null && day == shown.day && shown.canContinue) {
        await _resume(slot, shown.session);
        return;
      }
      final nextId = retry
          ? game.puzzleId
          : day == null
          ? _catalog.nextId(difficulty, game.puzzleId)
          : _catalog.dailyId(day);
      if (shown.canContinue && !retry) {
        final accepted = await _confirmDiscard(game.puzzleId, shown.day);
        if (!mounted || accepted != true) return;
      }
      _activate(slot);
      await controller.newGame(
        game,
        session: shown.session,
        nextPuzzleId: nextId,
        day: day,
      );
    } finally {
      _choosing = false;
    }
  }

  Future<void> _resume(_PuzzleSession slot, int session) {
    _activate(slot);
    return slot.controller.continueGame(session);
  }

  void _activate(_PuzzleSession slot) {
    _active.clock.stop();
    _ticker?.cancel();
    setState(() {
      _active = slot;
      _showResult = false;
      _showStorage = true;
    });
  }

  void _scheduleReplacement(_PuzzleSession slot) {
    final controller = slot.controller;
    final state = controller.state;
    final replacement = state.puzzleReplacement;
    if (replacement == null ||
        identical(replacement, slot.scheduledReplacement)) {
      return;
    }
    slot.scheduledReplacement = replacement;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted ||
          !identical(controller.state.puzzleReplacement, replacement)) {
        return;
      }
      final accepted = await _confirmDiscard(
        replacement.expected.puzzleId,
        state.day,
        updated: true,
      );
      if (!mounted) return;
      if (accepted == true) {
        await controller.confirmPuzzleReplacement(replacement, state.session);
      } else {
        await controller.dismissPuzzleReplacement(replacement, state.session);
      }
    });
  }

  Future<bool?> _confirmDiscard(
    String id,
    DateTime? day, {
    bool updated = false,
  }) => showStitchDiscardDialog(
    context,
    currentLevel: _puzzleTitle(id, day),
    updated: updated,
    anchorPoint: sudokuDialogAnchor(context),
  );

  Future<void> _showReset() async {
    final accepted = await showResetDialog(
      context,
      anchorPoint: sudokuDialogAnchor(context),
    );
    if (mounted && accepted == true) {
      await _controller.resetUnreadable();
    }
  }

  Future<void> _showPrivacy() =>
      showPrivacyDialog(context, anchorPoint: sudokuDialogAnchor(context));

  void _openStats() => _openPage(
    (onBack) => StitchStatsScreen(
      bestTimes: _profile.bestTimes.map(
        (difficulty, seconds) => MapEntry(difficulty, _timeLabel(seconds)),
      ),
      onBack: onBack,
    ),
  );

  void _openSettings() => _openPage(
    (onBack) => StatefulBuilder(
      builder: (context, setPageState) => StitchSettingsScreen(
        version: _appVersion,
        enabled: _enabled,
        onToggle: (setting) {
          setPageState(() {
            if (!_enabled.remove(setting)) _enabled.add(setting);
            _profile.enabledSettings = _enabled
                .map((item) => item.name)
                .toSet();
            _applySettings();
          });
          unawaited(_saveProfile(settings: true));
        },
        onResetStats: () {
          setState(() {
            _profile.bestTimes.clear();
            _profile.completedDays.clear();
          });
          unawaited(_saveProfile(settings: true));
        },
        onBack: onBack,
        onPrivacy: () => showPrivacyDialog(
          context,
          anchorPoint: sudokuDialogAnchor(context),
        ),
      ),
    ),
  );

  void _openPage(Widget Function(VoidCallback) page) {
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (context) => Scaffold(
          body: SudokuViewport(child: page(() => Navigator.of(context).pop())),
        ),
      ),
    );
  }

  void _goHome(int session) {
    _controller.paused = false;
    setState(() => _showResult = false);
    unawaited(_controller.showEntry(session));
  }

  void _togglePause(bool paused) {
    setState(() => _controller.paused = paused);
    _syncClock();
    if (paused) _saveProgress(_active);
  }

  String _levelLabel(String id, DateTime? day) =>
      day == null ? difficultyLabel(_catalog.difficultyFor(id)) : 'Daily';

  String _puzzleNumber(String id, DateTime? day) {
    return day == null
        ? '#${id.split('-').last}'
        : MaterialLocalizations.of(context)
              .formatShortMonthDay(day)
              .toUpperCase();
  }

  String _puzzleTitle(String id, DateTime? day) =>
      '${_levelLabel(id, day)} · ${_puzzleNumber(id, day)}';

  bool _isPlaying(SudokuState state) =>
      _showStorage &&
      state.showingGame &&
      !_storageBlocked(state) &&
      state.game != null;

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      if (_showEntry || _startupError == null) {
        return _viewport(StitchEntryScreen(version: _appVersion));
      }
      final damagedProfile = _startupError is InvalidGameProfileException;
      return _viewport(
        storageMessage(
          damagedProfile
              ? 'Your settings and records could not be loaded.'
              : 'Your puzzle or settings could not be loaded.',
          actions: [
            TextButton(onPressed: _reload, child: const Text('Try again')),
            if (damagedProfile && _profileStore != null)
              TextButton(
                onPressed: _confirmProfileReset,
                child: const Text('Reset settings and records'),
              ),
          ],
        ),
      );
    }
    final state = _controller.state;
    final game = state.game;
    final play = _isPlaying(state);
    final Widget screen;
    if (_showEntry || (game == null && !state.storageError)) {
      screen = StitchEntryScreen(version: _appVersion);
    } else if (_showStorage && (game == null || _storageBlocked(state))) {
      screen = StorageScreen(
        state: state,
        onRetry: _controller.retry,
        onReset: _showReset,
        onShowPrivacy: _showPrivacy,
        onHome: state.storageError
            ? () => setState(() => _showStorage = false)
            : null,
      );
    } else if (play && game != null) {
      final level = _levelLabel(game.puzzleId, state.day);
      final puzzle = _puzzleNumber(game.puzzleId, state.day);
      final elapsed = _timeLabel(_active.elapsed);
      void goHome() => _goHome(state.session);
      screen = _showResult
          ? StitchCompleteScreen(
              level: level,
              puzzle: puzzle,
              time: elapsed,
              onNext: () => _choosePuzzle(
                _classic,
                difficulty: _catalog.difficultyFor(game.puzzleId),
              ),
              onHome: goHome,
            )
          : SudokuScreen(
              state: state,
              controller: _controller,
              onBack: goHome,
              levelLabel: level,
              puzzleLabel: puzzle,
              elapsed: elapsed,
              mistakes: state.mistakes,
              hints: state.hints,
              paused: _controller.paused,
              showTimer: _enabled.contains(StitchSetting.timer),
              highlightSame: _enabled.contains(StitchSetting.highlightSame),
              autoCheck: _controller.autoCheck,
              wrongCells: _controller.wrongCells,
              onPause: () => _togglePause(true),
              onResume: () => _togglePause(false),
              onHint: () => _controller.hint(state.session),
              onRetry: () =>
                  _choosePuzzle(_active, day: state.day, retry: true),
              onViewResult: () => setState(() => _showResult = true),
            );
    } else {
      final classic = _classic.controller.state;
      final daily = _daily.controller.state;
      final classicGame = classic.game;
      screen = StitchHomeScreen(
        canContinue: classic.canContinue && !classic.storageError,
        currentLevel: classicGame == null
            ? ''
            : _puzzleTitle(classicGame.puzzleId, null),
        currentTime: _timeLabel(_classic.elapsed),
        currentFill:
            classicGame?.values.where((value) => value != 0).length ?? 0,
        completedDays: _timeLabels(_profile.completedDays),
        currentDaily: daily.canContinue && !daily.storageError
            ? daily.day
            : null,
        onContinue: () => _resume(_classic, classic.session),
        onPlay: (difficulty) => _choosePuzzle(_classic, difficulty: difficulty),
        onDaily: (day) => _choosePuzzle(_daily, day: day),
        onStats: _openStats,
        onSettings: _openSettings,
      );
    }

    return PopScope<void>(
      canPop: !play,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && play) _goHome(state.session);
      },
      child: _viewport(screen),
    );
  }
}

Widget _viewport(Widget child) => Scaffold(body: SudokuViewport(child: child));

bool _storageBlocked(SudokuState state) =>
    state.storageError || state.replacingPuzzle;

void _recordBest<T>(Map<T, int> times, T key, int seconds) {
  times[key] = min(times[key] ?? seconds, seconds);
}

String _timeLabel(int seconds) {
  final minutes = (seconds ~/ 60).toString().padLeft(2, '0');
  final remainder = (seconds % 60).toString().padLeft(2, '0');
  return '$minutes:$remainder';
}

Map<T, String> _timeLabels<T>(Map<T, int> times) =>
    times.map((key, seconds) => MapEntry(key, _timeLabel(seconds)));
