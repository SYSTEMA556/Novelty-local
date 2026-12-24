/// 表紙をまとめて選ぶときの、本の並べ方と保存（フォークで追加）。
///
/// 検索のページはアプリが次々に開き、本人が絵を押す。「おまかせ」なら
/// 検索の1枚目を使うが、別の本の絵が混ざるので、あとで直せるようにする。
library;

import 'dart:io';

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

/// まとめて選んだ結果。
class CoverRun {
  /// 表紙を付けた本。
  final List<CoverJob> saved = [];

  /// 付けられなかった本（理由の印 → 題名）。
  final Map<String, List<String>> failed = {};

  /// 本人がとばした冊数。
  int skipped = 0;

  /// 手を付けずに残った冊数。
  int left = 0;

  /// 途中でやめた理由（最後まで進んだなら null）。
  String? stopped;
}

/// まとめて選ぶ処理。
abstract final class CoverBatch {
  /// 一度に選ぶ冊数の選択肢（最大500冊）。
  static const limits = [30, 100, 300, 500];

  /// おまかせで、1冊ごとにあける間（Android 側の INTERVAL_MS と同じ）。
  static const Duration autoInterval = Duration(seconds: 10);

  static const _skippedKey = 'cover.skipped.v1';
  static const _limitKey = 'cover.batch.limit.v1';
  static const _autoKey = 'cover.batch.auto.v1';

  /// 前に選んだ冊数と、おまかせにするか。
  static Future<({int limit, bool auto})> options() async {
    final prefs = await SharedPreferences.getInstance();
    final limit = prefs.getInt(_limitKey);
    return (
      limit: limits.contains(limit) ? limit! : limits.first,
      auto: prefs.getBool(_autoKey) ?? false,
    );
  }

  /// 冊数と、おまかせにするかを覚えておく。
  static Future<void> saveOptions({
    required int limit,
    required bool auto,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_limitKey, limit);
    await prefs.setBool(_autoKey, auto);
  }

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

  /// [jobs] の検索を順に開き、選ばれた絵を表紙にする。
  ///
  /// [auto] なら検索の1枚目を使う。1冊終わるごとに保存する。
  static Future<CoverRun> run(List<CoverJob> jobs, {bool auto = false}) async {
    final run = CoverRun();
    void failed(CoverJob job, String code) =>
        run.failed.putIfAbsent(code, () => []).add(job.query.title);
    var done = 0;
    final stopped = await pickCoversFromWeb(
      [for (final j in jobs) j.query],
      auto: auto,
      onOutcome: (outcome) async {
        done++;
        final job = jobs[outcome.index];
        final file = outcome.file;
        if (file == null) {
          final code = outcome.code ?? 'internal';
          if (code == coverSkippedCode) {
            run.skipped++;
          } else {
            failed(job, code);
          }
          // 絵の無い本を、次も先頭から探し直さないようにする
          if (code == coverSkippedCode || code == 'no_image') {
            await _remember(job.coverKeys);
          }
          return;
        }
        try {
          final bytes = await takePicked(file);
          for (final coverKey in job.coverKeys) {
            await CustomCovers.save(coverKey, bytes);
          }
          run.saved.add(job);
        } on FormatException {
          failed(job, 'image_type');
        } on FileSystemException {
          failed(job, 'storage');
        } on Object catch (e) {
          debugPrint('表紙を保存できませんでした: $e');
          failed(job, 'internal_${e.runtimeType}');
        }
      },
    );
    return run
      ..stopped = stopped
      ..left = jobs.length - done;
  }

  static Future<void> _remember(List<String> coverKeys) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_skippedKey, [
      ...{...?prefs.getStringList(_skippedKey), ...coverKeys},
    ]);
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
