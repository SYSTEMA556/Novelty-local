/// 読書の記録（読了・評価・メモ・タグ）と、読了のスタンプ（フォークで追加）。
///
/// `<documents>/reader/reading_journal.json` に、作品ごとの
/// 「読み終えた」印・5段階の評価・メモ・タグを保存する。
/// 鍵はローカル作品なら作品の id、Web 小説なら `web:<サイト>:<id>`。
///
/// 読み終えたかどうかは、自分で印を付けたものだけを数える。
/// （最後まで読み進めても、印を付けるまでは読了にしない）
///
/// タグは2種類ある。
/// - 自分で付けたタグ（[JournalEntry.tags]）
/// - 自動で付いたタグ（[JournalEntry.autoTags]）。文字数・作者名・ファイル名・
///   本文から推測したもの（book_tags.dart）。外したものは [JournalEntry.hiddenTags]
///   に残し、次の推測で付け直さない。
///
/// たとえるなら、読書ノートと、読んだ冊数でもらえるスタンプカード。
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 読む速さ（1分あたりの文字数）。読み終えるまでの目安の時間に使う。
const charsPerMinute = 500;

/// 読み終えるまでの目安の時間（分）。
int readingMinutes(int chars) => (chars / charsPerMinute).ceil();

/// 目安の時間の表示（例: 約25分・約4時間40分）。[compact] なら 約4.7時間。
String readingTimeLabel(int chars, {bool compact = false}) {
  final minutes = readingMinutes(chars);
  if (minutes < 60) return '約$minutes分';
  if (compact) return '約${(minutes / 60).toStringAsFixed(1)}時間';
  final h = minutes ~/ 60;
  final m = (minutes % 60) ~/ 10 * 10;
  return m == 0 ? '約$h時間' : '約$h時間$m分';
}

/// Web 小説の記録の鍵。
String webJournalKey(NovelSource source, String workId) =>
    'web:${source.name}:$workId';

/// 作品ごとの記録。
@immutable
class JournalEntry {
  /// コンストラクタ。
  const JournalEntry({
    required this.updatedAt,
    this.rating,
    this.memo = '',
    this.finishedAt,
    this.tags = const [],
    this.autoTags = const [],
    this.hiddenTags = const [],
    this.contentGuessed = false,
    this.title,
  });

  /// JSONから生成する。
  factory JournalEntry.fromJson(Map<String, dynamic> json) {
    List<String> strings(String key) =>
        (json[key] as List? ?? const []).whereType<String>().toList();
    return JournalEntry(
      rating: json['rating'] as int?,
      memo: json['memo'] as String? ?? '',
      finishedAt: switch (json['finishedAt']) {
        final int ms => DateTime.fromMillisecondsSinceEpoch(ms),
        _ => null,
      },
      tags: strings('tags'),
      autoTags: strings('autoTags'),
      hiddenTags: strings('hiddenTags'),
      contentGuessed: json['contentGuessed'] as bool? ?? false,
      title: json['title'] as String?,
      updatedAt: DateTime.fromMillisecondsSinceEpoch(
        json['updatedAt'] as int? ?? 0,
      ),
    );
  }

  /// 評価（1〜5。付けていなければ null）。
  final int? rating;

  /// メモ（感想・覚えておきたいこと）。
  final String memo;

  /// 「読み終えた」印を付けた日（付けていなければ null）。
  final DateTime? finishedAt;

  /// 自分で付けたタグ。
  final List<String> tags;

  /// 自動で付いたタグ。
  final List<String> autoTags;

  /// 自動で付いたが、外したタグ（次の推測で付け直さない）。
  final List<String> hiddenTags;

  /// 本文からの推測を済ませたか。
  final bool contentGuessed;

  /// 作品名（Web 小説の一覧に出すため。ローカルは本棚から引く）。
  final String? title;

  /// 最後に書き換えた日時。
  final DateTime updatedAt;

  /// 本に付いているタグ（自動のうち外していないもの＋自分で付けたもの）。
  List<String> get allTags => [
    for (final t in autoTags)
      if (!hiddenTags.contains(t) && !tags.contains(t)) t,
    ...tags,
  ];

  /// 読み終えたか。
  bool get finished => finishedAt != null;

  /// 何も書いていないか。
  bool get isEmpty =>
      rating == null &&
      memo.trim().isEmpty &&
      finishedAt == null &&
      tags.isEmpty &&
      autoTags.isEmpty &&
      hiddenTags.isEmpty &&
      !contentGuessed;

  /// 一部を変えた写し。
  JournalEntry copyWith({
    int? Function()? rating,
    String? memo,
    DateTime? Function()? finishedAt,
    List<String>? tags,
    List<String>? autoTags,
    List<String>? hiddenTags,
    bool? contentGuessed,
    String? title,
  }) => JournalEntry(
    rating: rating != null ? rating() : this.rating,
    memo: memo ?? this.memo,
    finishedAt: finishedAt != null ? finishedAt() : this.finishedAt,
    tags: tags ?? this.tags,
    autoTags: autoTags ?? this.autoTags,
    hiddenTags: hiddenTags ?? this.hiddenTags,
    contentGuessed: contentGuessed ?? this.contentGuessed,
    title: title ?? this.title,
    updatedAt: DateTime.now(),
  );

  /// JSONにする。
  Map<String, dynamic> toJson() => {
    'rating': ?rating,
    if (memo.isNotEmpty) 'memo': memo,
    'finishedAt': ?finishedAt?.millisecondsSinceEpoch,
    if (tags.isNotEmpty) 'tags': tags,
    if (autoTags.isNotEmpty) 'autoTags': autoTags,
    if (hiddenTags.isNotEmpty) 'hiddenTags': hiddenTags,
    if (contentGuessed) 'contentGuessed': true,
    'title': ?title,
    'updatedAt': updatedAt.millisecondsSinceEpoch,
  };
}

/// 読了のスタンプ（この冊数を読み終えるともらえる）。
const readingStamps = [1, 3, 5, 10, 20, 30, 50, 75, 100, 150, 200, 300, 500];

/// 読み終えた冊数から、もらったスタンプの数と、次のスタンプまでの冊数。
({int earned, int? next, int remaining}) stampProgress(int finished) {
  final earned = readingStamps.where((s) => s <= finished).length;
  final next = earned < readingStamps.length ? readingStamps[earned] : null;
  return (
    earned: earned,
    next: next,
    remaining: next == null ? 0 : next - finished,
  );
}

/// 記録を読み書きする。
class ReadingJournalNotifier extends AsyncNotifier<Map<String, JournalEntry>> {
  /// 保存先（テストでは差し替える）。
  @visibleForTesting
  static Future<File> Function() fileOf = () async {
    final docs = await getApplicationDocumentsDirectory();
    return File(p.join(docs.path, 'reader', 'reading_journal.json'));
  };

  @override
  Future<Map<String, JournalEntry>> build() async {
    try {
      final file = await fileOf();
      if (!file.existsSync()) return const {};
      final json = jsonDecode(await file.readAsString()) as Map;
      return {
        for (final e in json.entries)
          e.key as String: JournalEntry.fromJson(
            e.value as Map<String, dynamic>,
          ),
      };
    } on Object catch (e) {
      debugPrint('読書の記録を読めませんでした: $e');
      return const {};
    }
  }

  /// [key] の作品の記録を [change] で書き換える。
  Future<void> edit(
    String key,
    JournalEntry Function(JournalEntry old) change,
  ) async {
    final all = {...await future};
    final old = all[key] ?? JournalEntry(updatedAt: DateTime.now());
    final next = change(old);
    if (next.isEmpty) {
      all.remove(key);
    } else {
      all[key] = next;
    }
    await _save(all);
  }

  /// 評価を付ける（0 で消す）。
  Future<void> rate(String key, int rating) => edit(
    key,
    (e) => e.copyWith(rating: () => rating == 0 ? null : rating.clamp(1, 5)),
  );

  /// 読み終えた印を付け外しする。
  Future<void> setFinished(String key, {required bool finished}) => edit(
    key,
    (e) => e.copyWith(
      finishedAt: () => finished ? (e.finishedAt ?? DateTime.now()) : null,
    ),
  );

  /// メモを書く。
  Future<void> setMemo(String key, String memo) =>
      edit(key, (e) => e.copyWith(memo: memo));

  /// タグを付ける（自動で付いて外したものなら、外したのを取り消す）。
  Future<void> addTag(String key, String tag) {
    final t = tag.trim().replaceFirst(RegExp('^[#＃]'), '');
    if (t.isEmpty) return Future.value();
    return edit(key, (e) {
      if (e.autoTags.contains(t)) {
        return e.copyWith(hiddenTags: [...e.hiddenTags]..remove(t));
      }
      if (e.tags.contains(t)) return e;
      return e.copyWith(tags: [...e.tags, t]);
    });
  }

  /// タグを外す（自動のタグなら「外した」として覚える）。
  Future<void> removeTag(String key, String tag) => edit(key, (e) {
    return e.copyWith(
      tags: [...e.tags]..remove(tag),
      hiddenTags: e.autoTags.contains(tag) && !e.hiddenTags.contains(tag)
          ? [...e.hiddenTags, tag]
          : null,
    );
  });

  /// 自動のタグをまとめて付け直す（[updates] は 鍵 → 自動のタグ）。
  ///
  /// [contentGuessed] なら、本文からの推測も済んだ印を付ける。
  Future<void> setAutoTags(
    Map<String, List<String>> updates, {
    bool contentGuessed = false,
  }) async {
    if (updates.isEmpty) return;
    final all = {...await future};
    for (final MapEntry(:key, :value) in updates.entries) {
      final old = all[key] ?? JournalEntry(updatedAt: DateTime.now());
      if (listEquals(old.autoTags, value) &&
          (!contentGuessed || old.contentGuessed)) {
        continue;
      }
      final next = old.copyWith(
        autoTags: value,
        contentGuessed: contentGuessed || old.contentGuessed,
      );
      if (next.isEmpty) {
        all.remove(key);
      } else {
        all[key] = next;
      }
    }
    await _save(all);
  }

  /// Web 小説の題名を覚えておく（記録の一覧に出すため）。
  Future<void> rememberTitle(String key, String title) async {
    final old = (await future)[key];
    if (old == null || old.title == title) return;
    await edit(key, (e) => e.copyWith(title: title));
  }

  /// 作品を消したときなどに、記録も消す。
  Future<void> remove(String key) async {
    final all = {...await future};
    if (all.remove(key) != null) await _save(all);
  }

  Future<void> _save(Map<String, JournalEntry> all) async {
    state = AsyncData(Map.unmodifiable(all));
    try {
      final file = await fileOf();
      await file.parent.create(recursive: true);
      final tmp = File('${file.path}.tmp');
      await tmp.writeAsString(
        jsonEncode({for (final e in all.entries) e.key: e.value.toJson()}),
      );
      await tmp.rename(file.path);
    } on Object catch (e) {
      debugPrint('読書の記録を保存できませんでした: $e');
    }
  }
}

/// 読書の記録。
final readingJournalProvider =
    AsyncNotifierProvider<ReadingJournalNotifier, Map<String, JournalEntry>>(
      ReadingJournalNotifier.new,
    );
