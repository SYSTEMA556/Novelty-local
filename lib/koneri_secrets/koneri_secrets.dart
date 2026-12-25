/// 「コネリちゃんのヒミツ」の文と表情（フォークで追加）。
///
/// 文は端末の中にあるものだけを使い、出すときに通信は待たない。
/// 新しい文は `koneri_sync.dart` が裏で取ってきて、ここへ渡す。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 表情。文の中身とは関係なく選ぶ。
enum KoneriExpression {
  /// 通常。
  normal('01_normal'),

  /// 笑顔。
  happy('02_happy'),

  /// ドヤ顔。
  smug('03_smug'),

  /// ジト目。
  skeptical('04_skeptical'),

  /// 驚き。
  surprised('05_surprised'),

  /// 困り顔。
  worried('06_worried'),

  /// 照れ顔。
  shy('07_shy'),

  /// 不機嫌。
  annoyed('08_annoyed'),

  /// 眠そう。
  sleepy('09_sleepy'),

  /// 無表情。
  deadpan('10_deadpan');

  const KoneriExpression(this._file);

  final String _file;

  /// 絵の場所。
  String get asset => 'assets/koneri_secrets/$_file.webp';
}

/// 1回に出す、ヒミツと表情。
@immutable
class KoneriPick {
  /// コンストラクタ。
  const KoneriPick({
    required this.number,
    required this.text,
    required this.expression,
    this.isRare = false,
  });

  /// 何番目のヒミツか（1から）。
  final int number;

  /// ヒミツ。
  final String text;

  /// 表情。
  final KoneriExpression expression;

  /// レア衣装で表示するか。通常の表情とは別枠。
  final bool isRare;

  /// レア衣装の同梱画像。
  static const rareAsset = 'assets/koneri_secrets/11_rare.webp';

  /// 見出しに出す番号（①〜㊿。それより後は普通の数字）。
  String get numberLabel => switch (number) {
    >= 1 && <= 20 => String.fromCharCode(0x2460 + number - 1),
    >= 21 && <= 35 => String.fromCharCode(0x3251 + number - 21),
    >= 36 && <= 50 => String.fromCharCode(0x32B1 + number - 36),
    _ => '$number',
  };
}

/// ヒミツの一覧。アプリ全体で1つ。
abstract final class KoneriSecrets {
  /// 最初から入っている分（docs/collab/koneri-secrets/secrets.tsv と同じ）。
  static const builtIn = [
    'サプリは全部エビオスらしい',
    '積読を建築物として認識しているらしい',
    '広辞苑を途中まで読んでネタバレされたらしい',
    '六法全書をラブコメだと思っているらしい',
    'ISBNを電話番号だと思っているらしい',
    '本の厚さで文学性を判断しているらしい',
    'あとがきの続編を待っているらしい',
    '図書館の返却期限を思想の自由で乗り切ろうとしたらしい',
    '文庫本を単行本の幼体だと思っているらしい',
    '初版の対義語は絶版だと思っているらしい',
    '読書感想文の感想文を書いたことがあるらしい',
    '著者近影を遺影だと思っていたらしい',
    '伏線を回収する業者がいると思っているらしい',
    '青空文庫の天気を心配しているらしい',
    '栞に労働基準法が適用されると思っているらしい',
    '速読を極めた結果、何も覚えていないらしい',
    'ページをめくる音で近所から苦情が来たらしい',
    '本の帯だけ読んで読了とすることがあるらしい',
    '辞書を引きすぎて肩を痛めたらしい',
    'Kindleを焚き火の一種だと思っているらしい',
    '積んである本は「積ん読」ではなく「将来の自分への仕入れ」らしい',
  ];

  static List<String> _texts = builtIn;
  static String? _last;

  /// いま使う一覧。
  static List<String> get texts => _texts;

  /// 抽選に使う乱数（テストでは差し替える）。
  @visibleForTesting
  static math.Random random = math.Random();

  /// 保存先（テストでは差し替える）。
  @visibleForTesting
  static Future<File> Function() fileOf = () async {
    final documents = await getApplicationDocumentsDirectory();
    return File(p.join(documents.path, 'koneri', 'secrets.json'));
  };

  /// ヒミツと表情を、別々に選ぶ。すぐ前と同じ文は続けて出さない。
  static KoneriPick pick() {
    final candidates = [
      for (final (i, text) in _texts.indexed)
        if (text != _last) i,
    ];
    final index = candidates.isEmpty
        ? 0
        : candidates[random.nextInt(candidates.length)];
    _last = _texts[index];
    const expressions = KoneriExpression.values;
    return KoneriPick(
      number: index + 1,
      text: _texts[index],
      expression: expressions[random.nextInt(expressions.length)],
    );
  }

  /// 手動の札だけ、200回に1回の衣装変更を抽選する。
  ///
  /// [draw] は抽選境界をテストするときだけ差し替える。
  static KoneriPick pickForDialog({int Function(int)? draw}) {
    if ((draw ?? random.nextInt)(200) == 0) {
      return const KoneriPick(
        number: 0,
        text: '何ですか、その顔は。私だって着替えくらいしますよ。',
        expression: KoneriExpression.normal,
        isRare: true,
      );
    }
    return pick();
  }

  static List<dynamic> _decodeCache(String data) =>
      jsonDecode(data) as List<dynamic>;

  /// 前に取ってきた一覧を読む。無い・壊れているときは、最初の分のまま。
  static Future<void> load() async {
    try {
      final file = await fileOf();
      final json = await compute(_decodeCache, await file.readAsString());
      final texts = [for (final text in json) text as String];
      if (texts.isNotEmpty) _texts = List.unmodifiable(texts);
    } on PathNotFoundException {
      // 初回は保存済みの一覧がないので内蔵版を使う。
      return;
    } on Object catch (e) {
      debugPrint('コネリちゃんのヒミツを読めませんでした: $e');
    }
  }

  /// 新しい一覧に替える。書いている途中で落ちても、前の一覧が残る。
  static Future<void> replace(List<String> texts) async {
    if (texts.isEmpty) throw ArgumentError.value(texts, 'texts', '空です');
    final file = await fileOf();
    await file.parent.create(recursive: true);
    final next = File('${file.path}.new');
    await next.writeAsString(jsonEncode(texts), flush: true);
    await next.rename(file.path);
    _texts = List.unmodifiable(texts);
  }

  /// 最初の状態に戻す。
  @visibleForTesting
  static void reset() {
    _texts = builtIn;
    _last = null;
  }
}
