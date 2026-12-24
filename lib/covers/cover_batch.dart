/// 表紙をまとめて選ぶときの、本の並べ方と保存（フォークで追加）。
///
/// 検索のページはアプリが次々に開くが、絵を選ぶのは毎回本人。
/// 題名だけでは別の巻や同じ題名の別の本が混ざるので、勝手には貼らない。
library;

import 'package:flutter/foundation.dart';
import 'package:novelty/covers/cover_picker.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// どの本から選んでいくか。
enum CoverBatchOrder {
  /// 最近読んだ・聴いた・読了にした順。
  recentlyRead('最近読んだ本'),

  /// 評価の高い順（同じ評価なら最近読んだ順）。
  topRated('評価の高い本'),

  /// 最近追加した順。
  recentlyAdded('最近追加した本');

  const CoverBatchOrder(this.label);

  /// 画面に出す名前。
  final String label;
}

/// 表紙を探す候補の1冊。
@immutable
class CoverBook {
  /// コンストラクタ。
  const CoverBook({
    required this.coverKey,
    required this.title,
    this.author,
    this.readAt,
    this.rating,
    this.addedAt,
  });

  /// 本の鍵。
  final String coverKey;

  /// 題名。
  final String title;

  /// 作者。
  final String? author;

  /// 最後に読んだ時刻（読んでいなければ null）。
  final DateTime? readAt;

  /// 評価（付けていなければ null）。
  final int? rating;

  /// 本棚に入れた時刻（Web 小説など、分からなければ null）。
  final DateTime? addedAt;
}

/// 1回の検索でまとめて表紙を付ける本（同じ題名・作者の版違いは1つにまとめる）。
@immutable
class CoverJob {
  /// コンストラクタ。
  const CoverJob({required this.query, required this.coverKeys});

  /// 検索の言葉。
  final CoverQuery query;

  /// 表紙を付ける本の鍵。
  final List<String> coverKeys;
}

/// まとめて選ぶ処理。
abstract final class CoverBatch {
  /// 一度に選ぶ冊数の上限。
  static const maxBooks = 30;

  static const _skippedKey = 'cover.skipped.v1';

  /// [books] から、表紙をまだ選んでいない本を [order] の順に並べる。
  ///
  /// [skipped] は前にとばした本（合う絵が無かったので、また出さない）。
  static List<CoverJob> jobsOf(
    Iterable<CoverBook> books,
    CoverBatchOrder order, {
    Set<String> skipped = const {},
  }) {
    int latest(DateTime? a, DateTime? b) =>
        (b ?? _never).compareTo(a ?? _never);
    final sorted =
        [
          for (final book in books)
            if (switch (order) {
              CoverBatchOrder.recentlyRead => book.readAt != null,
              CoverBatchOrder.topRated => book.rating != null,
              CoverBatchOrder.recentlyAdded => book.addedAt != null,
            })
              book,
        ]..sort(
          (a, b) => switch (order) {
            CoverBatchOrder.recentlyRead => latest(a.readAt, b.readAt),
            CoverBatchOrder.topRated =>
              a.rating == b.rating
                  ? latest(a.readAt, b.readAt)
                  : b.rating!.compareTo(a.rating!),
            CoverBatchOrder.recentlyAdded => latest(a.addedAt, b.addedAt),
          },
        );
    final keys = <CoverQuery, List<String>>{};
    for (final book in sorted) {
      if (skipped.contains(book.coverKey)) continue;
      if (CustomCovers.of(book.coverKey) != null) continue;
      keys
          .putIfAbsent((title: book.title, author: book.author), () => [])
          .add(book.coverKey);
    }
    return [
      for (final MapEntry(:key, :value) in keys.entries)
        CoverJob(query: key, coverKeys: value),
    ];
  }

  static final DateTime _never = DateTime.fromMillisecondsSinceEpoch(0);

  /// [jobs] の検索を順に開き、選ばれた絵を表紙にする。表紙にした冊数を返す。
  static Future<int> run(List<CoverJob> jobs) async {
    final picks = await pickCoversFromWeb([for (final j in jobs) j.query]);
    var saved = 0;
    for (final MapEntry(:key, :value) in picks.files.entries) {
      try {
        final bytes = await takePicked(value);
        for (final coverKey in jobs[key].coverKeys) {
          await CustomCovers.save(coverKey, bytes);
        }
        saved++;
      } on Object catch (e) {
        // 1冊だめでも、残りの表紙は付ける
        debugPrint('表紙を保存できませんでした: $e');
      }
    }
    if (picks.skipped.isNotEmpty) {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_skippedKey, [
        ...{
          ...prefs.getStringList(_skippedKey) ?? const <String>[],
          for (final i in picks.skipped) ...jobs[i].coverKeys,
        },
      ]);
    }
    return saved;
  }

  /// 前にとばした本。
  static Future<Set<String>> skipped() async {
    final prefs = await SharedPreferences.getInstance();
    return {...?prefs.getStringList(_skippedKey)};
  }

  /// とばした本を、もう一度出すようにする。
  static Future<void> clearSkipped() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_skippedKey);
  }
}
