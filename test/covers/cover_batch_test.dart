import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/covers/cover_batch.dart';
import 'package:novelty/covers/cover_errors.dart';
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

  final jobs = CoverBatch.jobsOf(books, CoverBatchOrder.recentlyRead);
  File image(String name) =>
      File('${dir.path}/$name')..writeAsBytesSync(_png);

  test('選んだ本だけ表紙になり、とばした本を覚える', () async {
    final picked = image('picked');
    messenger.setMockMethodCallHandler(channel, (call) async {
      final arguments = call.arguments as Map<Object?, Object?>;
      expect(call.method, 'pickCovers');
      expect(arguments['titles'], ['乙', '丙', '甲']);
      expect(arguments['auto'], isFalse);
      return {
        'outcomes': [
          {'index': 0, 'path': picked.path},
          {'index': 1, 'code': 'skipped'},
        ],
      };
    });

    final run = await CoverBatch.run(jobs);

    expect(run.saved.map((j) => j.query.title), ['乙']);
    expect(run.skipped, 1);
    expect(run.left, 1);
    expect(CustomCovers.of('b'), isNotNull);
    expect(CustomCovers.of('a'), isNull);
    expect(await CoverBatch.skipped(), {'c'});

    await CoverBatch.clearSkipped();
    expect(await CoverBatch.skipped(), isEmpty);
  });

  test('失敗した本があっても残りは表紙にし、理由を残す', () async {
    final broken = File('${dir.path}/broken')..writeAsBytesSync([1, 2]);
    final good = image('good');
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => {
        'outcomes': [
          {'index': 0, 'path': broken.path},
          {'index': 1, 'code': 'image_http_404'},
          {'index': 2, 'path': good.path},
        ],
      },
    );

    final run = await CoverBatch.run(jobs, auto: true);

    expect(run.saved.map((j) => j.query.title), ['甲']);
    expect(run.failed, {
      'image_type': ['乙'],
      'image_http_404': ['丙'],
    });
    expect(run.left, 0);
  });

  test('1冊ごとの知らせで保存し、最後のまとめと二重に数えない', () async {
    final picked = image('picked');
    final outcome = {'index': 0, 'path': picked.path};
    messenger.setMockMethodCallHandler(channel, (_) async {
      await messenger.handlePlatformMessage(
        'novelty/covers',
        const StandardMethodCodec().encodeMethodCall(
          MethodCall('outcome', outcome),
        ),
        (_) {},
      );
      return {
        'outcomes': [outcome],
        'stopped': 'http_429',
      };
    });

    final run = await CoverBatch.run(jobs, auto: true);

    expect(run.saved, hasLength(1));
    expect(run.failed, isEmpty);
    expect(run.stopped, 'http_429');
    expect(run.left, 2);
  });

  test('エラーは日本語の説明と番号で知らせる', () {
    expect(coverErrorMessage('http_429'), contains('検索が多すぎて'));
    expect(coverErrorMessage('http_429'), endsWith('（http_429）'));
    expect(coverErrorMessage('http_503'), contains('検索サイトの調子'));
    expect(coverErrorMessage('image_http_404'), contains('消えて'));
    expect(coverErrorMessage('net_-2'), contains('インターネット'));
    expect(coverErrorMessage('なぞ'), contains('思わぬエラー'));
  });

  test('冊数とおまかせを覚える。初めは30冊で、最大は500冊', () async {
    expect(await CoverBatch.options(), (limit: 30, auto: false));
    expect(CoverBatch.limits.last, 500);
    await CoverBatch.saveOptions(limit: 500, auto: true);
    expect(await CoverBatch.options(), (limit: 500, auto: true));
  });
}
