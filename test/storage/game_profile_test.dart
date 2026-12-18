import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku_offline/game/game_snapshot.dart';
import 'package:sudoku_offline/game/puzzle_catalog.dart';
import 'package:sudoku_offline/storage/game_profile.dart';
import 'package:sudoku_offline/storage/game_store.dart';

final class _MemoryStore implements GameProfileStore, GameStore {
  String? profile;
  String? snapshot;
  Completer<void>? profileWriteGate;
  bool failNextSnapshotWrite = false;
  int profileWrites = 0;

  @override
  Future<String?> readProfile() async => profile;

  @override
  Future<void> writeProfile(String value) async {
    profileWrites++;
    await profileWriteGate?.future;
    profile = value;
  }

  @override
  Future<String?> readSnapshot() async => snapshot;

  @override
  Future<void> writeSnapshot(String value) async {
    if (failNextSnapshotWrite) {
      failNextSnapshotWrite = false;
      throw const FormatException('Classic write interrupted');
    }
    snapshot = value;
  }

  @override
  Future<void> resetSnapshot(String value) => writeSnapshot(value);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final day = DateTime(2026, 12, 11);
  late SudokuCatalog catalog;
  late String classicBoard;
  late String dailyId;
  late String dailyBoard;
  late String dailyFingerprint;

  setUpAll(() async {
    catalog = await SudokuCatalog.load();
    classicBoard = encodeGame(catalog.newGame('easy-002'));
    dailyId = catalog.dailyId(day);
    dailyBoard = encodeGame(catalog.newGame(dailyId));
    dailyFingerprint = gameSnapshotFingerprint(dailyBoard);
  });

  String oldProfile({DateTime? activeDay}) => jsonEncode({
    'settings': ['timer'],
    'bestTimes': {'easy': 67},
    'completedDays': {DateTime(2026, 12, 10).toIso8601String(): 59},
    'activePuzzle': dailyId,
    'activeSnapshot': dailyFingerprint,
    'activeDay': activeDay?.toIso8601String(),
    'elapsed': 120,
    'mistakes': 2,
    'hints': 1,
  });

  test('rejects malformed profiles without writing', () async {
    for (final invalid in [
      '{invalid',
      '[]',
      'null',
      '{"dailyDate":42,"dailySnapshot":false}',
      '{"dailyDate":"2026-02-31","dailySnapshot":"board"}',
      '{"classic":{"elapsed":"42"}}',
      '{"completedDays":{"2026-01-01":"42"}}',
      '{"pendingClassic":{"elapsed":42}}',
      '{"settings":[true]}',
    ]) {
      final store = _MemoryStore()..profile = invalid;
      await expectLater(
        GameProfile.load(store),
        throwsA(isA<InvalidGameProfileException>()),
      );
      expect(store.profile, invalid);
      expect(store.profileWrites, 0);
    }
  });

  test('resumes migration after the Classic write was interrupted', () async {
    final store = _MemoryStore()
      ..profile = oldProfile(activeDay: day)
      ..snapshot = dailyBoard
      ..failNextSnapshotWrite = true;
    final initial = await GameProfile.load(store);

    await expectLater(
      initial.migrateLegacyDaily(store, store, catalog),
      throwsFormatException,
    );
    expect(store.snapshot, dailyBoard);

    final restarted = await GameProfile.load(store);
    expect(restarted.dailyDate, day);
    expect(restarted.dailySnapshot, dailyBoard);
    expect(restarted.daily.elapsed, 120);
    expect(restarted.daily.mistakes, 2);
    expect(restarted.daily.hints, 1);
    await restarted.migrateLegacyDaily(store, store, catalog);

    expect(store.snapshot, encodeGame(catalog.newGame()));
    final migrated = await GameProfile.load(store);
    expect(migrated.dailySnapshot, dailyBoard);
    expect(migrated.classic.fingerprint, isNull);
    final writes = store.profileWrites;
    await migrated.migrateLegacyDaily(store, store, catalog);
    expect(store.profileWrites, writes);
  });

  test('preserves a different Classic board on migration retry', () async {
    final store = _MemoryStore()
      ..profile = oldProfile(activeDay: day)
      ..snapshot = dailyBoard
      ..failNextSnapshotWrite = true;
    final initial = await GameProfile.load(store);
    await expectLater(
      initial.migrateLegacyDaily(store, store, catalog),
      throwsFormatException,
    );

    store.snapshot = classicBoard;
    final restarted = await GameProfile.load(store);
    await restarted.migrateLegacyDaily(store, store, catalog);
    expect(store.snapshot, classicBoard);
    expect(restarted.dailySnapshot, dailyBoard);
  });

  test('keeps both boards if a staged migration has the wrong date', () async {
    final wrongDay = DateTime(day.year, day.month, day.day + 1);
    final store = _MemoryStore()
      ..profile = jsonEncode({
        ...jsonDecode(oldProfile(activeDay: wrongDay)) as Map<String, dynamic>,
        'dailyDate': wrongDay.toIso8601String(),
        'dailySnapshot': dailyBoard,
        'migrationFingerprint': dailyFingerprint,
      })
      ..snapshot = dailyBoard;
    final profile = await GameProfile.load(store);
    await profile.migrateLegacyDaily(store, store, catalog);

    expect(store.snapshot, dailyBoard);
    expect(profile.classic.fingerprint, dailyFingerprint);
    expect(profile.dailySnapshot, dailyBoard);
    expect(profile.dailyDate, wrongDay);
  });

  test(
    'retains committed Classic metadata when preparation or board write fails',
    () async {
      final original = oldProfile();
      final store = _MemoryStore()
        ..profile = original
        ..snapshot = dailyBoard;
      final profile = await GameProfile.load(store);
      final progress = PuzzleProgress(puzzleId: 'easy-002', elapsed: 150);

      final gate = Completer<void>();
      store.profileWriteGate = gate;
      final preparation = profile.writeClassicSnapshot(
        store,
        store,
        classicBoard,
        progress: progress,
      );
      final preparationFailure = expectLater(
        preparation,
        throwsFormatException,
      );
      await Future<void>.delayed(Duration.zero);
      gate.completeError(const FormatException('Profile write interrupted'));
      await preparationFailure;

      expect(store.profile, original);
      expect(store.snapshot, dailyBoard);
      expect(profile.classic.elapsed, 120);
      store.profileWriteGate = null;
      store.failNextSnapshotWrite = true;
      await expectLater(
        profile.writeClassicSnapshot(
          store,
          store,
          classicBoard,
          progress: progress,
        ),
        throwsFormatException,
      );
      profile.classic.elapsed = 124;
      await profile.write(store);
      final dailyStore = DailyGameStore(profile, store);
      await dailyStore.writeForDay(dailyBoard, day);

      expect(store.snapshot, dailyBoard);
      expect(jsonDecode(store.profile!) as Map, contains('pendingClassic'));
      final restarted = await GameProfile.load(store);
      restarted.resolveClassicProgress(
        gameSnapshotFingerprint(store.snapshot!),
      );
      expect(restarted.classic.elapsed, 124);
      expect(restarted.classic.hints, 1);
      expect(restarted.dailySnapshot, dailyBoard);
      await restarted.write(store);
      expect(
        jsonDecode(store.profile!) as Map,
        isNot(contains('pendingClassic')),
      );

      await profile.writeClassicSnapshot(
        store,
        store,
        classicBoard,
        progress: progress,
      );
      await profile.writeClassicSnapshot(
        store,
        store,
        dailyBoard,
        progress: PuzzleProgress(puzzleId: dailyId, elapsed: 170),
      );
      final retried = await GameProfile.load(store);
      retried.resolveClassicProgress(gameSnapshotFingerprint(store.snapshot!));
      expect(retried.classic.elapsed, 170);
      expect(retried.classic.fingerprint, dailyFingerprint);
      expect(retried.dailyDate, day);
    },
  );

  test('recovers a Classic reset without reopening the cleared game', () async {
    final store = _MemoryStore()
      ..profile = oldProfile()
      ..snapshot = dailyBoard;
    final profile = await GameProfile.load(store);
    await profile.writeClassicSnapshot(
      store,
      store,
      classicBoard,
      progress: null,
    );
    final restarted = await GameProfile.load(store);
    restarted.resolveClassicProgress(gameSnapshotFingerprint(store.snapshot!));

    expect(store.snapshot, classicBoard);
    expect(restarted.classic.puzzleId, isNull);
    expect(restarted.classic.fingerprint, isNull);
    expect(restarted.classic.elapsed, 0);
    expect(restarted.classic.hints, 2);
  });

  test('commits Daily board, date, and metadata together', () async {
    final store = _MemoryStore();
    final profile = await GameProfile.load(store);
    final dailyStore = DailyGameStore(profile, store);
    final liveProgress = profile.daily;
    final progress = PuzzleProgress(
      puzzleId: dailyId,
      fingerprint: dailyFingerprint,
      elapsed: 39,
      mistakes: 1,
      hints: 0,
    );
    await dailyStore.writeForDay(dailyBoard, day, progress: progress);

    final restored = await GameProfile.load(store);
    expect(restored.dailyDate, day);
    expect(restored.dailySnapshot, dailyBoard);
    expect(restored.daily.puzzleId, dailyId);
    expect(restored.daily.fingerprint, dailyFingerprint);
    expect(restored.daily.elapsed, 39);
    expect(restored.daily.mistakes, 1);
    expect(restored.daily.hints, 0);

    final gate = Completer<void>();
    store.profileWriteGate = gate;
    final failed = dailyStore.writeForDay(
      classicBoard,
      day.add(const Duration(days: 1)),
      progress: PuzzleProgress(elapsed: 63),
    );
    final failure = expectLater(failed, throwsFormatException);
    await Future<void>.delayed(Duration.zero);
    gate.completeError(const FormatException('Profile write interrupted'));
    await failure;

    expect(profile.dailyDate, day);
    expect(profile.dailySnapshot, dailyBoard);
    expect(profile.daily, same(liveProgress));
    expect(profile.daily.elapsed, 39);
  });

  test(
    'queues profile writes in order and recovers after a failed write',
    () async {
      final store = _MemoryStore();
      final profile = await GameProfile.load(store);
      final dailyStore = DailyGameStore(profile, store);
      final gate = Completer<void>();
      store.profileWriteGate = gate;
      final failed = dailyStore.writeForDay(dailyBoard, day);
      final failure = expectLater(failed, throwsFormatException);
      await Future<void>.delayed(Duration.zero);
      expect(store.profileWrites, 1);

      final updatedDay = day.add(const Duration(days: 1));
      final dailySaved = dailyStore.writeForDay(dailyBoard, updatedDay);
      profile.classic.elapsed = 86;
      final classicSaved = profile.write(store);
      expect(store.profileWrites, 1);
      store.profileWriteGate = null;
      gate.completeError(const FormatException('Profile write interrupted'));
      await failure;
      await dailySaved;
      await classicSaved;

      final restarted = await GameProfile.load(store);
      expect(restarted.dailyDate, updatedDay);
      expect(restarted.dailySnapshot, dailyBoard);
      expect(restarted.classic.elapsed, 86);
    },
  );
}
