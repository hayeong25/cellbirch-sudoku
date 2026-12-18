import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sudoku_offline/storage/game_store.dart';

const channel = MethodChannel('dev.sudoku.offline/game_store');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('uses the exact native snapshot method names and arguments', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return call.method == 'readSnapshot' ? 'valid snapshot' : null;
    });

    const store = PlatformGameStore();
    expect(await store.readSnapshot(), 'valid snapshot');
    await store.writeSnapshot('changed');
    await store.resetSnapshot('fresh');

    expect(calls.map((call) => call.method), [
      'readSnapshot',
      'writeSnapshot',
      'resetSnapshot',
    ]);
    expect(calls.map((call) => call.arguments), [null, 'changed', 'fresh']);
  });

  test(
    'distinguishes missing data, unreadable data, and I/O failure',
    () async {
      const store = PlatformGameStore();
      messenger.setMockMethodCallHandler(channel, (call) async => null);
      expect(await store.readSnapshot(), isNull);
      expect(await store.readProfile(), isNull);

      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'unreadable_save');
      });
      await expectLater(
        store.readSnapshot(),
        throwsA(isA<UnreadableSaveException>()),
      );

      await expectLater(
        store.readProfile(),
        throwsA(isA<UnreadableSaveException>()),
      );

      messenger.setMockMethodCallHandler(channel, (call) async {
        throw PlatformException(code: 'storage_io');
      });
      final ioFailure = throwsA(
        isA<PlatformException>().having(
          (error) => error.code,
          'code',
          'storage_io',
        ),
      );
      await expectLater(store.readSnapshot(), ioFailure);
      await expectLater(store.readProfile(), ioFailure);
      await expectLater(store.writeSnapshot('changed'), ioFailure);
      await expectLater(store.resetSnapshot('fresh'), ioFailure);
    },
  );
}
