/// 表紙をまとめて選ぶときの、本の並べ方と保存（フォークで追加）。
///
/// 検索のページはアプリが次々に開くが、絵を選ぶのは毎回本人。
/// 題名だけでは別の巻や同じ題名の別の本が混ざるうえ、検索サイトは
/// 機械だけで使うことを認めていないので、勝手には貼らない。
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

  void _failed(CoverJob job, String code) =>
      failed.putIfAbsent(code, () => []).add(job.query.title);
}

/// まとめて選ぶ処理。
abstract final class CoverBatch {
  /// 一度に選ぶ冊数の選択肢（最大500冊）。
  static const limits = [30, 100, 300, 500];

  static const _skippedKey = 'cover.skipped.v1';
  static const _limitKey = 'cover.batch.limit.v1';

  /// 前に選んだ、一度に選ぶ冊数。
  static Future<int> limit() async {
    final prefs = await SharedPreferences.getInstance();
    final limit = prefs.getInt(_limitKey);
    return limits.contains(limit) ? limit! : limits.first;
  }

  /// 一度に選ぶ冊数を覚えておく。
  static Future<void> saveLimit(int limit) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_limitKey, limit);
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

  /// [jobs] の検索をアプリの中で順に開き、押された絵を表紙にする。
  ///
  /// 1冊終わるごとに保存する。
  static Future<CoverRun> run(List<CoverJob> jobs) async {
    final run = CoverRun();
    var done = 0;
    await pickCoversFromWeb(
      [for (final j in jobs) j.query],
      onOutcome: (outcome) async {
        done++;
        final job = jobs[outcome.index];
        final file = outcome.file;
        if (file != null) {
          await apply(run, job, () => takePicked(file));
        } else if (outcome.code == coverSkippedCode) {
          await skip(run, job);
        } else {
          run._failed(job, outcome.code ?? 'internal');
        }
      },
    );
    return run..left = jobs.length - done;
  }

  /// [read] の絵を [job] の表紙にして、結果を [run] に書く。できたら true。
  static Future<bool> apply(
    CoverRun run,
    CoverJob job,
    Future<Uint8List> Function() read,
  ) async {
    try {
      final bytes = await read();
      for (final coverKey in job.coverKeys) {
        await CustomCovers.save(coverKey, bytes);
      }
      run.saved.add(job);
      return true;
    } on FormatException {
      run._failed(job, 'image_type');
    } on FileSystemException {
      run._failed(job, 'storage');
    } on Object catch (e) {
      debugPrint('表紙を保存できませんでした: $e');
      run._failed(job, 'internal_${e.runtimeType}');
    }
    return false;
  }

  /// [job] をとばす。合う絵の無い本を、次も先頭から探し直さないよう覚える。
  static Future<void> skip(CoverRun run, CoverJob job) async {
    run.skipped++;
    await _remember(job.coverKeys);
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
