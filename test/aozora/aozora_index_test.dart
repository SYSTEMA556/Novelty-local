import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/aozora/aozora_catalog.dart';
import 'package:novelty/aozora/aozora_index.dart';
import 'package:novelty/aozora/aozora_page.dart';
import 'package:novelty/aozora/aozora_view.dart';
import 'package:shared_preferences/shared_preferences.dart';

AozoraWork _work(String id, String title, {String author = '作者'}) =>
    AozoraWork(
      id: id,
      title: title,
      titleReading: title,
      author: author,
      authorReading: author,
      textUrl: '',
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final index = AozoraIndex.fromTsv(
    '1\t300\t2\n2\t90000\t\n3\t300\t1\n4\t\t3\nこわれた行\n5\t0\t0',
  );
  final works = [
    _work('000005', 'あ'),
    _work('000004', 'い'),
    _work('000003', 'う'),
    _work('000002', 'え'),
    _work('000001', 'う', author: '別の作者'),
  ];
  List<String> sorted(AozoraSort sort) => [
    for (final w in sort.apply(works, index)) w.id.substring(5),
  ];

  group('並び替え', () {
    test('新しい順は、一覧の順のまま', () {
      expect(sorted(AozoraSort.newest), ['5', '4', '3', '2', '1']);
    });

    test('人気順は順位の順。順位の無い作品も後ろに残る', () {
      expect(sorted(AozoraSort.popular), ['3', '1', '4', '5', '2']);
    });

    test('短い順・長い順とも、文字数の分からない作品は最後', () {
      // 同じ文字数・同じ題名（1と3）は、作品IDの順
      expect(sorted(AozoraSort.shortest), ['1', '3', '2', '5', '4']);
      expect(sorted(AozoraSort.longest), ['2', '1', '3', '5', '4']);
    });

    test('作品名順・作者順でも、同じ題名の別の作品を混同しない', () {
      expect(sorted(AozoraSort.title), ['5', '4', '1', '3', '2']);
      expect(sorted(AozoraSort.author), ['5', '4', '3', '2', '1']);
    });

    test('文字の索引は、よみがな順だけ', () {
      expect(
        [
          for (final sort in AozoraSort.values)
            if (sort.hasIndex) sort,
        ],
        [AozoraSort.title, AozoraSort.author],
      );
    });
  });

  test('文章量の境目', () {
    AozoraLength of(int length) => AozoraLength.values
        .skip(1)
        .singleWhere((range) => range.contains(length));
    expect(of(1), AozoraLength.tiny);
    expect(of(4999), AozoraLength.tiny);
    expect(of(5000), AozoraLength.short);
    expect(of(19999), AozoraLength.short);
    expect(of(20000), AozoraLength.medium);
    expect(of(79999), AozoraLength.medium);
    expect(of(80000), AozoraLength.long);
    expect(AozoraLength.all.contains(null), isTrue);
    expect(AozoraLength.tiny.contains(null), isFalse);
  });

  test('文字数と、黙読の目安', () {
    expect(aozoraLengthLabel(3500), '3,500字・約7分');
    expect(aozoraLengthLabel(12000), '12,000字・約24分');
    expect(aozoraLengthLabel(80000), '80,000字・約2時間40分');
    expect(aozoraShortTime(9806), '20分');
    expect(aozoraShortTime(30000), '1時間');
    expect(aozoraShortTime(38284), '1.3時間');
    expect(aozoraShortTime(318354), '11時間');
    expect(groupDigits(17626), '17,626');
    expect(groupDigits(999), '999');
  });

  test('同梱の索引を読める', () async {
    final data = await rootBundle.load(aozoraIndexAsset);
    final bundled = parseAozoraIndex(data.buffer.asUint8List());
    // こころ・走れメロス・〔雨ニモマケズ〕
    expect(bundled.lengthOf('000773'), inInclusiveRange(150000, 170000));
    expect(bundled.rankOf('001567'), 2);
    expect(bundled.rankOf('045630'), 1);
    expect(bundled.lengthOf('999999'), isNull);
  });

  test('索引が壊れていても、空として扱える', () {
    expect(
      () => parseAozoraIndex(Uint8List.fromList(utf8.encode('壊れた'))),
      throwsA(anything),
    );
    expect(
      parseAozoraIndex(Uint8List.fromList(gzip.encode(const []))).isEmpty,
      isTrue,
    );
    expect(AozoraSort.popular.apply(works), hasLength(works.length));
  });

  test('列数は、幅と文字の大きさから決まる', () {
    expect(aozoraColumns(320, 1), 2);
    expect(aozoraColumns(393, 1), 3);
    expect(aozoraColumns(393, 2), 2);
    expect(aozoraColumns(852, 1), 5);
    for (final width in [600.0, 900.0, 1280.0, 1920.0, 2560.0]) {
      final card = (width - 36) / aozoraColumns(width, 1);
      expect(card, inInclusiveRange(120, 180));
    }
  });

  test('並び順と文章量は、次に開いたときも残る', () async {
    SharedPreferences.setMockInitialValues({});
    final first = ProviderContainer();
    addTearDown(first.dispose);
    first.read(aozoraViewProvider.notifier)
      ..setSort(AozoraSort.popular)
      ..setLength(AozoraLength.short)
      ..setLook(AozoraLook.plain)
      ..setQuery('太宰');
    await pumpEventQueue();

    final second = ProviderContainer();
    addTearDown(second.dispose);
    second.read(aozoraViewProvider);
    await pumpEventQueue();
    expect(second.read(aozoraViewProvider).sort, AozoraSort.popular);
    expect(second.read(aozoraViewProvider).length, AozoraLength.short);
    expect(second.read(aozoraViewProvider).look, AozoraLook.plain);
    // 探していた言葉は、起動し直したら空から
    expect(second.read(aozoraViewProvider).query, isEmpty);
  });
}
