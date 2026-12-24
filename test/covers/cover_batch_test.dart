import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/covers/cover_batch.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 1×1 の PNG。
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
  '+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('novelty/share');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory dir;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('covers');
    final original = CustomCovers.directoryOf;
    CustomCovers.directoryOf = () async => dir;
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      CustomCovers.directoryOf = original;
      CustomCovers.files.value = const {};
      dir.deleteSync(recursive: true);
    });
  });

  DateTime day(int d) => DateTime(2026, 12, d);
  final books = [
    CoverBook(coverKey: 'a', title: '甲', readAt: day(1), addedAt: day(9)),
    CoverBook(coverKey: 'b', title: '乙', readAt: day(3), rating: 3),
    CoverBook(coverKey: 'c', title: '丙', readAt: day(2), rating: 5),
    CoverBook(coverKey: 'd', title: '丁', addedAt: day(8)),
    CoverBook(coverKey: 'a2', title: '甲', addedAt: day(7)),
  ];
  List<String> titles(
    CoverBatchOrder order, {
    Set<String> skipped = const {},
  }) => [
    for (final j in CoverBatch.jobsOf(books, order, skipped: skipped))
      j.query.title,
  ];

  test('読んだ順・評価の順・追加した順に並べる', () {
    expect(titles(CoverBatchOrder.recentlyRead), ['乙', '丙', '甲']);
    expect(titles(CoverBatchOrder.topRated), ['丙', '乙']);
    expect(titles(CoverBatchOrder.recentlyAdded), ['甲', '丁']);
  });

  test('同じ題名・作者の版違いは、1回の検索でまとめて付ける', () {
    final jobs = CoverBatch.jobsOf(books, CoverBatchOrder.recentlyAdded);
    expect(jobs.first.coverKeys, ['a', 'a2']);
  });

  test('とばした本と、もう表紙を選んだ本は出さない', () async {
    await CustomCovers.save('b', _png);
    expect(titles(CoverBatchOrder.recentlyRead, skipped: {'c'}), ['甲']);
  });

  test('選んだ本だけ表紙になり、とばした本を覚える', () async {
    final picked = File('${dir.path}/picked')..writeAsBytesSync(_png);
    messenger.setMockMethodCallHandler(channel, (call) async {
      final arguments = call.arguments as Map<Object?, Object?>;
      expect(call.method, 'pickCovers');
      expect(arguments['titles'], ['乙', '丙', '甲']);
      return {
        'files': {0: picked.path},
        'skipped': [1],
      };
    });

    final saved = await CoverBatch.run(
      CoverBatch.jobsOf(books, CoverBatchOrder.recentlyRead),
    );

    expect(saved, 1);
    expect(CustomCovers.of('b'), isNotNull);
    expect(CustomCovers.of('a'), isNull);
    expect(await CoverBatch.skipped(), {'c'});

    await CoverBatch.clearSkipped();
    expect(await CoverBatch.skipped(), isEmpty);
  });

  test('1冊の絵が壊れていても、残りは表紙にする', () async {
    final broken = File('${dir.path}/broken')..writeAsBytesSync([1, 2]);
    final good = File('${dir.path}/good')..writeAsBytesSync(_png);
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => {
        'files': {0: broken.path, 1: good.path},
        'skipped': <int>[],
      },
    );

    final saved = await CoverBatch.run(
      CoverBatch.jobsOf(books, CoverBatchOrder.recentlyRead),
    );

    expect(saved, 1);
    expect(CustomCovers.of('c'), isNotNull);
  });
}
