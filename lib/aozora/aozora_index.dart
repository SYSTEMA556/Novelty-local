/// 青空文庫の作品の、文字数と人気順位の索引（フォークで追加）。
///
/// アプリに同梱した小さな表を読むだけで、本文は受け取らない。
/// 作り方と出典は tool/build_aozora_index.py を参照。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/reading_records/reading_journal.dart';

/// 索引（アプリに同梱）。1行に「作品ID・タブ・文字数・タブ・順位」。
const aozoraIndexAsset = 'assets/aozora/index.tsv.gz';

/// 人気順位の出典。
const aozoraRankingSource = '2022年公式アクセスランキング（XHTML版）';

/// 文字数と人気順位の索引。鍵は青空文庫の作品ID。
@immutable
class AozoraIndex {
  /// コンストラクタ。
  const AozoraIndex(this._entries);

  /// 表（TSV）から作る。読めない行は飛ばす。
  factory AozoraIndex.fromTsv(String data) {
    final entries = <int, (int?, int?)>{};
    for (final line in const LineSplitter().convert(data)) {
      final cells = line.split('\t');
      if (cells.length < 3) continue;
      final id = int.tryParse(cells[0]);
      if (id == null) continue;
      final length = int.tryParse(cells[1]);
      final rank = int.tryParse(cells[2]);
      entries[id] = (
        length != null && length > 0 ? length : null,
        rank != null && rank > 0 ? rank : null,
      );
    }
    return AozoraIndex(entries);
  }

  /// 空の索引（読めなかったとき）。
  static const empty = AozoraIndex({});

  final Map<int, (int?, int?)> _entries;

  /// 何も入っていないか。
  bool get isEmpty => _entries.isEmpty;

  /// 本文の文字数（分からなければ null）。
  int? lengthOf(String workId) => _entries[int.tryParse(workId)]?.$1;

  /// 人気順位（500位までに入っていなければ null）。
  int? rankOf(String workId) => _entries[int.tryParse(workId)]?.$2;
}

/// 圧縮した索引を読む。
AozoraIndex parseAozoraIndex(Uint8List bytes) =>
    AozoraIndex.fromTsv(utf8.decode(gzip.decode(bytes)));

/// 青空文庫の索引。読めなくても検索と読書はできるよう、空で返す。
final aozoraIndexProvider = FutureProvider<AozoraIndex>((ref) async {
  try {
    final data = await rootBundle.load(aozoraIndexAsset);
    return await compute(
      parseAozoraIndex,
      data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
    );
  } on Object catch (e) {
    debugPrint('青空文庫の索引を読めませんでした: $e');
    return AozoraIndex.empty;
  }
});

/// 文章量の区分。
enum AozoraLength {
  /// 制限なし。
  all('すべての長さ', '文章量で絞り込まない', 0, null),

  /// 掌編。
  tiny('掌編', '5,000字未満・10分まで', 0, 5000),

  /// 短編。
  short('短編', '5,000〜19,999字・40分まで', 5000, 20000),

  /// 中編。
  medium('中編', '20,000〜79,999字・2時間40分まで', 20000, 80000),

  /// 長編。
  long('長編', '80,000字以上・じっくり読む', 80000, null);

  const AozoraLength(this.label, this.description, this.from, this.until);

  /// 表示名。
  final String label;

  /// 説明。
  final String description;

  /// この文字数以上。
  final int from;

  /// この文字数未満（null なら上限なし）。
  final int? until;

  /// 文字数が [length] の作品を含むか。分からないものは「すべて」だけに含む。
  bool contains(int? length) {
    if (this == AozoraLength.all) return true;
    final limit = until;
    return length != null &&
        length >= from &&
        (limit == null || length < limit);
  }
}

/// 文字数から決める、表紙に描く本の厚み（0〜3）。
int bookThickness(int? length) => length == null
    ? 0
    : length >= AozoraLength.long.from
    ? 3
    : length >= AozoraLength.medium.from
    ? 2
    : length >= AozoraLength.short.from
    ? 1
    : 0;

/// 文字数と、黙読の目安の時間（例: 12,000字・約24分）。
String aozoraLengthLabel(int length) =>
    '${groupDigits(length)}字・${readingTimeLabel(length)}';

/// 表紙に入れる、短い黙読の目安（例: 20分・1.3時間・5時間）。
///
/// 狭い帯で作者の名前が切れないよう、「約」を省き、3時間からは丸める。
String aozoraShortTime(int length) {
  final minutes = readingMinutes(length);
  if (minutes < 60) return '$minutes分';
  final hours = minutes / 60;
  final text = hours < 3
      ? hours.toStringAsFixed(1).replaceFirst('.0', '')
      : '${hours.round()}';
  return '$text時間';
}

/// 3桁ごとに区切った数。
String groupDigits(int value) => value.toString().replaceAllMapped(
  RegExp(r'(\d)(?=(\d{3})+$)'),
  (m) => '${m[1]},',
);
