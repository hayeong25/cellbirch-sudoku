import 'dart:convert';

import '../game/game_snapshot.dart';
import '../game/puzzle_catalog.dart';
import 'game_store.dart';

extension on Map<String, dynamic> {
  T? read<T>(String key) => switch (this[key]) {
    null => null,
    T value => value,
    _ => throw const InvalidGameProfileException(),
  };

  Map<String, dynamic>? readMap(String key) => read(key);

  int? readTime(String key) {
    final time = read<int>(key);
    if (time != null && time < 0) throw const InvalidGameProfileException();
    return time;
  }

  DateTime? readDay(String key) {
    final value = read<String>(key);
    return value == null ? null : _readDay(value);
  }
}

DateTime _readDay(String value) {
  final date = DateTime.tryParse(value);
  if (date == null || date.year < 1 || date.year > 9999) {
    throw const InvalidGameProfileException();
  }
  final day = DateTime(date.year, date.month, date.day);
  if (!value.startsWith(day.toIso8601String().substring(0, 10))) {
    throw const InvalidGameProfileException();
  }
  return day;
}

final class PuzzleProgress {
  PuzzleProgress({
    this.puzzleId,
    this.fingerprint,
    this.elapsed = 0,
    this.mistakes = 0,
    this.hints = 2,
  });

  String? puzzleId;
  String? fingerprint;
  int elapsed;
  int mistakes;
  int hints;

  void _read(Map<String, dynamic> data, {bool legacy = false}) {
    puzzleId = data.read<String>(legacy ? 'activePuzzle' : 'puzzleId');
    fingerprint = data.read<String>(legacy ? 'activeSnapshot' : 'fingerprint');
    elapsed = data.readTime('elapsed') ?? 0;
    mistakes = (data.read<int>('mistakes') ?? 0).clamp(0, 3);
    hints = (data.read<int>('hints') ?? 2).clamp(0, 2);
  }

  static PuzzleProgress _copy(PuzzleProgress? progress) => progress == null
      ? PuzzleProgress()
      : (PuzzleProgress().._copyFrom(progress));

  void _copyFrom(PuzzleProgress progress) {
    puzzleId = progress.puzzleId;
    fingerprint = progress.fingerprint;
    elapsed = progress.elapsed;
    mistakes = progress.mistakes;
    hints = progress.hints;
  }

  Map<String, Object?> _toJson() => {
    'puzzleId': puzzleId,
    'fingerprint': fingerprint,
    'elapsed': elapsed,
    'mistakes': mistakes,
    'hints': hints,
  };
}

final class InvalidGameProfileException implements Exception {
  const InvalidGameProfileException();
}

typedef _DailySave = ({
  String? snapshot,
  DateTime? day,
  PuzzleProgress progress,
});

final class GameProfile {
  Set<String>? enabledSettings;
  final bestTimes = <SudokuDifficulty, int>{};
  final completedDays = <DateTime, int>{};
  final classic = PuzzleProgress();
  final daily = PuzzleProgress();
  DateTime? dailyDate;
  String? dailySnapshot;
  PuzzleProgress? _pendingClassic;
  DateTime? _legacyDay;
  String? _migrationFingerprint;
  Future<void> _writeTail = Future<void>.value();

  static Future<GameProfile> load(GameProfileStore? store) async {
    final profile = GameProfile();
    final Map<String, dynamic> data;
    try {
      final stored = await store?.readProfile();
      if (stored == null) return profile;
      data = switch (jsonDecode(stored)) {
        Map<String, dynamic> data => data,
        _ => throw const InvalidGameProfileException(),
      };
    } on UnreadableSaveException {
      throw const InvalidGameProfileException();
    } on FormatException {
      throw const InvalidGameProfileException();
    }
    final settings = data.read<List<dynamic>>('settings');
    if (settings != null) {
      if (settings.any((name) => name is! String)) {
        throw const InvalidGameProfileException();
      }
      profile.enabledSettings = settings.cast<String>().toSet();
    }
    final times = data.readMap('bestTimes');
    for (final difficulty in SudokuDifficulty.values) {
      if (times?.readTime(difficulty.name) case final int time) {
        profile.bestTimes[difficulty] = time;
      }
    }
    final days = data.readMap('completedDays') ?? const <String, dynamic>{};
    for (final key in days.keys) {
      final time =
          days.readTime(key) ?? (throw const InvalidGameProfileException());
      profile.completedDays[_readDay(key)] = time;
    }
    final classic = data.readMap('classic');
    profile.classic._read(classic ?? data, legacy: classic == null);
    final pendingClassic = data.readMap('pendingClassic');
    if (pendingClassic != null) {
      final pending = PuzzleProgress().._read(pendingClassic);
      if (pending.fingerprint == null) {
        throw const InvalidGameProfileException();
      }
      profile._pendingClassic = pending;
    }
    final daily = data.readMap('daily');
    if (daily != null) profile.daily._read(daily);
    profile.dailyDate = data.readDay('dailyDate');
    profile.dailySnapshot = data.read<String>('dailySnapshot');
    profile._legacyDay = data.readDay('activeDay');
    profile._migrationFingerprint = data.read<String>('migrationFingerprint');
    return profile;
  }

  Future<void> write(GameProfileStore? store) => _enqueueWrite(() async {
    await store?.writeProfile(encode());
  });

  bool resolveClassicProgress(String? fingerprint) {
    final pending = _pendingClassic;
    if (pending == null) return false;
    if (pending.fingerprint == fingerprint) {
      classic._copyFrom(pending.puzzleId == null ? PuzzleProgress() : pending);
    }
    _pendingClassic = null;
    return true;
  }

  Future<void> writeClassicSnapshot(
    GameStore boardStore,
    GameProfileStore? profileStore,
    String snapshot, {
    required PuzzleProgress? progress,
  }) {
    final pending = PuzzleProgress._copy(progress)
      ..fingerprint = gameSnapshotFingerprint(snapshot);
    return _enqueueWrite(() async {
      // Preserve both versions until the board write has finished.
      await profileStore?.writeProfile(_encode(pendingClassic: pending));
      _pendingClassic = pending;
      final writeBoard = progress == null
          ? boardStore.resetSnapshot
          : boardStore.writeSnapshot;
      await writeBoard(snapshot);
      resolveClassicProgress(pending.fingerprint);
    });
  }

  Future<void> _enqueueWrite(Future<void> Function() write) {
    final pending = _writeTail.then((_) => write());
    _writeTail = pending.then<void>(
      (_) {},
      onError: (Object _, StackTrace _) {},
    );
    return pending;
  }

  Future<void> migrateLegacyDaily(
    GameStore classicStore,
    GameProfileStore? profileStore,
    SudokuCatalog catalog,
  ) async {
    final legacyDay = _legacyDay;
    if (profileStore == null ||
        (legacyDay == null && _migrationFingerprint == null)) {
      return;
    }

    final String? snapshot;
    try {
      snapshot = await classicStore.readSnapshot();
    } on UnreadableSaveException {
      return;
    }
    final fingerprint = snapshot == null
        ? null
        : gameSnapshotFingerprint(snapshot);
    bool matchesDay(String snapshot, DateTime day) =>
        decodeGame(snapshot, catalog)?.puzzleId == catalog.dailyId(day);
    if (_migrationFingerprint == null &&
        snapshot != null &&
        legacyDay != null &&
        dailySnapshot == null &&
        dailyDate == null &&
        fingerprint == classic.fingerprint &&
        matchesDay(snapshot, legacyDay)) {
      dailyDate = legacyDay;
      dailySnapshot = snapshot;
      daily._copyFrom(classic);
      _migrationFingerprint = fingerprint;
    }

    final migrationFingerprint = _migrationFingerprint;
    if ((dailyDate, dailySnapshot, migrationFingerprint)
        case (DateTime day, String saved, String marker)
        when gameSnapshotFingerprint(saved) == marker &&
            matchesDay(saved, day)) {
      if (fingerprint == marker) {
        // Save the recovery marker and Daily board before replacing Classic.
        await write(profileStore);
        await classicStore.writeSnapshot(encodeGame(catalog.newGame()));
      }
      if (classic.fingerprint == marker) {
        classic._copyFrom(PuzzleProgress());
      }
    }

    _legacyDay = null;
    _migrationFingerprint = null;
    try {
      await write(profileStore);
    } catch (_) {
      _legacyDay = legacyDay;
      _migrationFingerprint = migrationFingerprint;
      rethrow;
    }
  }

  String encode() => _encode();

  String _encode({_DailySave? dailySave, PuzzleProgress? pendingClassic}) {
    final pending = pendingClassic ?? _pendingClassic;
    final save =
        dailySave ?? (snapshot: dailySnapshot, day: dailyDate, progress: daily);
    return jsonEncode({
      'settings': enabledSettings?.toList(),
      'bestTimes': {
        for (final entry in bestTimes.entries) entry.key.name: entry.value,
      },
      'completedDays': {
        for (final entry in completedDays.entries)
          entry.key.toIso8601String(): entry.value,
      },
      'classic': classic._toJson(),
      if (pending != null) 'pendingClassic': pending._toJson(),
      'daily': save.progress._toJson(),
      'dailyDate': save.day?.toIso8601String(),
      'dailySnapshot': save.snapshot,
      if (_legacyDay != null) 'activeDay': _legacyDay!.toIso8601String(),
      if (_migrationFingerprint != null)
        'migrationFingerprint': _migrationFingerprint,
    });
  }
}

final class DailyGameStore implements GameStore {
  DailyGameStore(this._profile, this._profileStore);

  final GameProfile _profile;
  final GameProfileStore? _profileStore;

  @override
  Future<String?> readSnapshot() async {
    final snapshot = _profile.dailySnapshot;
    if ((snapshot == null) != (_profile.dailyDate == null)) {
      throw const UnreadableSaveException();
    }
    return snapshot;
  }

  @override
  Future<void> writeSnapshot(String snapshot) => _save(snapshot);

  Future<void> writeForDay(
    String snapshot,
    DateTime day, {
    PuzzleProgress? progress,
  }) => _save(snapshot, day: day, progress: PuzzleProgress._copy(progress));

  @override
  Future<void> resetSnapshot(String _) =>
      _save(null, progress: PuzzleProgress());

  Future<void> _save(
    String? snapshot, {
    DateTime? day,
    PuzzleProgress? progress,
  }) => _profile._enqueueWrite(() async {
    final date = progress == null ? _profile.dailyDate : day;
    if (snapshot != null && date == null) {
      throw const UnreadableSaveException();
    }
    await _profileStore?.writeProfile(
      _profile._encode(
        dailySave: (
          snapshot: snapshot,
          day: date,
          progress: progress ?? _profile.daily,
        ),
      ),
    );
    _profile.dailySnapshot = snapshot;
    _profile.dailyDate = date;
    if (progress != null) _profile.daily._copyFrom(progress);
  });
}
