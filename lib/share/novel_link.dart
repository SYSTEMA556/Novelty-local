/// 共有された文字の中から、作品の URL を見つける（フォークで追加）。
library;

import 'package:flutter/foundation.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/ncode_utils.dart';

/// 共有された作品（と、分かれば話の番号）。
@immutable
class NovelLink {
  /// コンストラクタ。
  const NovelLink(this.source, this.workId, {this.episode});

  /// サイト。
  final NovelSource source;

  /// 作品 ID。
  final String workId;

  /// 話の番号。作品ページのときと、カクヨムのときは null
  /// （カクヨムの URL には話の番号ではなく、話ごとの ID が入っている）。
  final int? episode;

  /// 文字の中の、最初に見つかった作品。無ければ null。
  static NovelLink? find(String text) {
    for (final match in _url.allMatches(text)) {
      final uri = Uri.tryParse(match.group(0)!);
      final link = uri == null ? null : _of(uri);
      if (link != null) return link;
    }
    return null;
  }

  static final _url = RegExp(r"https?://[\w.\-/%?=&#:~+,;@!$'()*]+");
  static final _ncode = RegExp(r'^n\d+[a-z]+$');
  static final _digits = RegExp(r'^\d+$');

  static NovelLink? _of(Uri uri) {
    final path = uri.pathSegments.where((s) => s.isNotEmpty).toList();
    switch (uri.host.toLowerCase()) {
      case 'kakuyomu.jp':
        if (path.length < 2 || path[0] != 'works') return null;
        if (!_digits.hasMatch(path[1])) return null;
        return NovelLink(NovelSource.kakuyomu, path[1]);
      case 'ncode.syosetu.com':
        return _narou(NovelSource.narou, path);
      case 'novel18.syosetu.com':
        return _narou(NovelSource.novel18, path);
      default:
        return null;
    }
  }

  // /n1234ab/ ・ /n1234ab/12/ ・ /novelview/infotop/ncode/n1234ab/
  static NovelLink? _narou(NovelSource source, List<String> path) {
    final at = path.indexWhere(
      (s) => _ncode.hasMatch(s.toNormalizedNcode()),
    );
    if (at < 0) return null;
    return NovelLink(
      source,
      path[at].toNormalizedNcode(),
      episode: at == 0 && path.length > 1 ? int.tryParse(path[1]) : null,
    );
  }

  @override
  bool operator ==(Object other) =>
      other is NovelLink &&
      source == other.source &&
      workId == other.workId &&
      episode == other.episode;

  @override
  int get hashCode => Object.hash(source, workId, episode);

  @override
  String toString() => 'NovelLink(${source.name}, $workId, $episode)';
}
