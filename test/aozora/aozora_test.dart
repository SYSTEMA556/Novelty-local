import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/aozora/aozora_catalog.dart';
import 'package:novelty/aozora/aozora_certificate.dart';
import 'package:novelty/aozora/aozora_page.dart';
import 'package:novelty/aozora/aozora_providers.dart';
import 'package:novelty/aozora/aozora_text.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:path_provider_platform_interface/path_provider_platform_interface.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

const _columns = [
  '作品ID',
  '作品名',
  '作品名読み',
  '副題',
  '文字遣い種別',
  '作品著作権フラグ',
  '公開日',
  '姓',
  '名',
  '姓読み',
  '名読み',
  '役割フラグ',
  'テキストファイルURL',
];

String _csv(List<List<String>> rows) => [
  for (final row in [_columns, ...rows])
    [for (final cell in row) '"${cell.replaceAll('"', '""')}"'].join(','),
].join('\r\n');

const _files = 'https://www.aozora.gr.jp/cards/000148/files';

final String _sample = _csv([
  [
    ...['000773', 'こころ', 'こころ', '', '新字新仮名', 'なし', '1999-07-31'],
    ...['夏目', '漱石', 'なつめ', 'そうせき', '著者', '$_files/773_ruby_5968.zip'],
  ],
  [
    ...['000789', '吾輩は猫である', 'わがはいはねこである', '', '新字新仮名', 'なし'],
    ...['1999-09-21', '夏目', '漱石', 'なつめ', 'そうせき', '著者'],
    'http://www.aozora.gr.jp/cards/000148/files/789_ruby_5639.zip',
  ],
  // 翻訳は、著者と翻訳者で2行に分かれる
  [
    ...['000009', '赤毛連盟', 'あかげれんめい', 'ホームズ, "冒険"', '新字新仮名'],
    ...['あり', '2020-01-01', 'ドイル', 'アーサー・コナン', 'ドイル', 'アーサー・コナン'],
    ...['著者', '$_files/9.zip'],
  ],
  [
    ...['000009', '赤毛連盟', 'あかげれんめい', 'ホームズ, "冒険"', '新字新仮名'],
    ...['あり', '2020-01-01', '三上', '於莵吉', 'みかみ', 'おときち'],
    ...['翻訳者', '$_files/9.zip'],
  ],
  [
    ...['000010', '心の花', 'こころのはな', '', '旧字旧仮名', 'なし', '2001-01-01'],
    ...['某', '', 'ぼう', '', '著者', '$_files/10.zip'],
  ],
  // 本文がよそのサイトにあるもの・無いものは扱わない
  [
    ...['000011', 'よそ', 'よそ', '', '新字新仮名', 'なし', '2001-01-01'],
    ...['某', '', 'ぼう', '', '著者', 'https://example.com/11.zip'],
  ],
]);

Uint8List _zip(String name, List<int> bytes) => Uint8List.fromList(
  ZipEncoder().encode(
    Archive()..addFile(ArchiveFile(name, bytes.length, bytes)),
  ),
);

class _FakeClient extends AozoraClient {
  final asked = <String>[];
  Object? failure;

  @override
  Future<Uint8List> download(String url) async {
    asked.add(url);
    if (failure case final failure?) {
      // ignore: only_throw_errors, 通信の失敗をそのまま真似る
      throw failure;
    }
    return url == aozoraCatalogUrl
        ? _zip('list.csv', utf8.encode('\uFEFF$_sample'))
        : _zip('kokoro.txt', utf8.encode('こころ\n夏目漱石\n\n私《わたくし》は\n'));
  }
}

class _FakePaths extends Fake
    with MockPlatformInterfaceMixin
    implements PathProviderPlatform {
  _FakePaths(this.path);

  final String path;

  @override
  Future<String?> getApplicationDocumentsPath() async => path;
}

void main() {
  test('つなぐための証明書を読める', () {
    expect(
      () => aozoraSecurityContext(withTrustedRoots: false),
      returnsNormally,
    );
    expect(isrgRootX1, contains('BEGIN CERTIFICATE'));
  });

  test('安全につながれなかったときは、理由が分かる', () {
    final error = DioException(
      requestOptions: RequestOptions(),
      error: const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
    );
    expect(aozoraErrorMessage(error), contains('安全につながれませんでした'));
  });

  final catalog = AozoraCatalog(
    parseAozoraCsv(_sample),
    fetchedAt: DateTime(2026),
  );
  List<String> titles(String query, {bool modernOnly = false}) => [
    for (final w in catalog.search(query, modernOnly: modernOnly)) w.title,
  ];

  group('一覧', () {
    test('著者と翻訳者の行を1作品にまとめ、新しい順に並べる', () {
      expect(titles(''), ['赤毛連盟', '心の花', '吾輩は猫である', 'こころ']);
      final red = catalog.works.first;
      expect(red.fullTitle, '赤毛連盟　ホームズ, "冒険"');
      expect(red.author, 'アーサー・コナン・ドイル');
      expect(red.translator, '三上於莵吉');
      expect(red.copyrighted, isTrue);
      expect(catalog.works.last.author, '夏目漱石');
      expect(
        catalog.works.every((w) => w.textUrl.startsWith('https://www.aozora')),
        isTrue,
      );
    });

    test('作品名・よみがな・作者・翻訳者で探せ、ぴったりの題名が先', () {
      expect(titles('こころ'), ['こころ', '心の花']);
      expect(titles('ワガハイ'), ['吾輩は猫である']);
      expect(titles('なつめ'), ['吾輩は猫である', 'こころ']);
      expect(titles('コナンドイル'), ['赤毛連盟']);
      expect(titles('三上'), ['赤毛連盟']);
      expect(titles('漱石　猫'), ['吾輩は猫である']);
      expect(titles('漱石 赤毛'), isEmpty);
      expect(titles('こころ', modernOnly: true), ['こころ']);
    });

    test('よみがな順に並べ、そのときだけ索引の見出しを持つ', () {
      List<String> sorted(AozoraSort sort) => [
        for (final w in sort.apply(catalog.works)) w.title,
      ];
      expect(sorted(AozoraSort.newest), titles(''));
      expect(
        sorted(AozoraSort.title),
        ['赤毛連盟', 'こころ', '心の花', '吾輩は猫である'],
      );
      expect(
        sorted(AozoraSort.author),
        ['赤毛連盟', 'こころ', '吾輩は猫である', '心の花'],
      );
      expect(AozoraSort.newest.indexOf(catalog.works.first), isEmpty);
      expect(AozoraSort.title.indexOf(catalog.works.first), 'あ');
    });

    test('一覧でないものは受け付けない', () {
      expect(() => parseAozoraCsv(''), throwsFormatException);
      expect(
        () => parseAozoraCsv('<html>メンテナンス中</html>'),
        throwsFormatException,
      );
    });
  });

  group('本文', () {
    test('番号で書かれた漢字を戻し、分からないものは残す', () {
      expect(restoreGaiji('※［＃「てへん＋劣」、第3水準1-84-77］る'), '挘る');
      expect(restoreGaiji('※［＃「りっしんべん＋刀」、U+5FC9、12-3］'), '忉');
      expect(restoreGaiji('※［＃「二の字点」、1-2-22］'), '〻');
      expect(restoreGaiji('※［＃「説明だけ」、12-3］'), '※［＃「説明だけ」、12-3］');
      expect(restoreGaiji('［＃改ページ］'), '［＃改ページ］');
    });

    test('zip の中の Shift_JIS の本文を読む', () {
      // 「猫《ねこ》」
      const sjis = [0x94, 0x4C, 0x81, 0x73, 0x82, 0xCB, 0x82, 0xB1, 0x81, 0x74];
      expect(readAozoraZip(_zip('neko.txt', sjis)), '猫《ねこ》');
      expect(
        () => readAozoraZip(_zip('neko.png', sjis)),
        throwsFormatException,
      );
    });
  });

  group('受け取り', () {
    late Directory dir;
    late _FakeClient client;

    setUp(() {
      dir = Directory.systemTemp.createTempSync('aozora');
      PathProviderPlatform.instance = _FakePaths(dir.path);
      client = _FakeClient();
      addTearDown(() => dir.deleteSync(recursive: true));
    });

    ProviderContainer container({bool offline = false}) {
      final container = ProviderContainer(
        overrides: [
          aozoraClientProvider.overrideWithValue(client),
          isOfflineModeProvider.overrideWithValue(offline),
        ],
      );
      addTearDown(container.dispose);
      return container;
    }

    test('一覧は1回だけ受け取り、次からは端末の写しを使う', () async {
      final first = await container().read(aozoraCatalogProvider.future);
      expect(first.works, hasLength(4));
      final again = await container(
        offline: true,
      ).read(aozoraCatalogProvider.future);
      expect(again.works.map((w) => w.title), first.works.map((w) => w.title));
      expect(client.asked, [aozoraCatalogUrl]);
    });

    test('題名・作者・読みを付けて本棚に入れ、二重には入れない', () async {
      final c = container();
      final work = catalog.search('こころ').first;
      final notifier = c.read(aozoraDownloadsProvider.notifier);
      final saved = await notifier.save(work);
      expect(saved.title, 'こころ');
      expect(saved.author, '夏目漱石');
      expect(saved.titleReading, 'こころ');
      expect((await notifier.save(work)).id, saved.id);
      expect(client.asked, [work.textUrl]);
      expect(c.read(aozoraDownloadsProvider), isEmpty);

      final works = await c.read(localWorksProvider.future);
      expect(works.map((w) => w.id), [saved.id]);
      final store = await c.read(localLibraryStoreProvider.future);
      expect(await store.readText(saved.id), contains('私《わたくし》は'));
    });

    test('続けて頼んでも、すべて本棚に入る', () async {
      final c = container();
      final notifier = c.read(aozoraDownloadsProvider.notifier);
      await Future.wait([for (final w in catalog.works) notifier.save(w)]);
      expect(await c.read(localWorksProvider.future), hasLength(4));
    });

    test('失敗しても次の受け取りは進み、理由を日本語で言える', () async {
      final c = container();
      final notifier = c.read(aozoraDownloadsProvider.notifier);
      final request = RequestOptions();
      client.failure = DioException(
        requestOptions: request,
        response: Response<void>(requestOptions: request, statusCode: 404),
      );
      Object? error;
      try {
        await notifier.save(catalog.works.first);
      } on Object catch (e) {
        error = e;
      }
      expect(aozoraErrorMessage(error!), contains('見つかりませんでした'));
      expect(c.read(aozoraDownloadsProvider), isEmpty);
      client.failure = null;
      expect((await notifier.save(catalog.works.first)).title, contains('赤毛'));
    });

    test('オフラインモードでは通信しない', () async {
      final c = container(offline: true);
      await expectLater(
        c.read(aozoraDownloadsProvider.notifier).save(catalog.works.first),
        throwsA(isA<AozoraOfflineException>()),
      );
      expect(client.asked, isEmpty);
    });

    testWidgets('探して、本棚に入れられる', (tester) async {
      // 本物のファイルの読み書きが終わって、画面に出るまで待つ
      Future<void> waitFor(Finder finder) async {
        for (var i = 0; i < 100 && finder.evaluate().isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 50)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        expect(finder, findsOneWidget);
      }

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            aozoraClientProvider.overrideWithValue(client),
            isOfflineModeProvider.overrideWithValue(false),
          ],
          child: const MaterialApp(home: AozoraPage()),
        ),
      );
      await waitFor(find.text('4作品'));

      await tester.enterText(find.byType(TextField), 'ねこ');
      // 手が止まるまで、少し待ってから探す
      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(find.byType(BookCover), findsOneWidget);
      await tester.tap(find.byTooltip('本棚に入れる'));
      await waitFor(find.byIcon(Icons.check_circle));
      await waitFor(find.textContaining('本棚に入れました'));
      expect(client.asked.last, endsWith('789_ruby_5639.zip'));
    });
  });
}
