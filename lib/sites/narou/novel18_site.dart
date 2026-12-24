import 'package:novelty/models/episode.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/models/novel_search_query.dart';
import 'package:novelty/models/novel_search_result.dart';
import 'package:novelty/services/api_service.dart';
import 'package:novelty/sites/narou/narou_site.dart';
import 'package:novelty/sites/novel_site.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/ncode_utils.dart';
import 'package:novelty/utils/value_wrapper.dart';

/// なろうグループの成人向けサイト（ノクターン・ムーンライト・ミッドナイト）。
/// フォークで追加。
///
/// 作りはなろうと同じなので、取得は [ApiService] に向き先だけ替えて任せる。
/// ジャンルが無い代わりに、どのサイトの作品かをジャンルとして扱う。
class Novel18Site extends NarouSite {
  /// コンストラクタ。[api] はテスト時に差し替える。
  Novel18Site({ApiService? api})
    : _api = api ?? ApiService(host: NarouHost.adult);

  final ApiService _api;

  @override
  NovelSource get source => NovelSource.novel18;

  /// 掲載サイト（API の nocgenre）。
  @override
  List<GenreMaster> get genres => const <GenreMaster>[
    GenreMaster(id: '1', name: 'ノクターン（男性向け）'),
    GenreMaster(id: '2', name: 'ムーンライト（女性向け）'),
    GenreMaster(id: '3', name: 'ムーンライト（BL）'),
    GenreMaster(id: '4', name: 'ミッドナイト（大人向け）'),
  ];

  @override
  Future<NovelInfo> fetchNovelInfo(String workId) async =>
      _tagInfo(await _api.fetchNovelInfo(workId));

  /// 目次を1ページ（100話）だけ取得する。
  Future<List<Episode>> fetchTocPage(String workId, int page) async => [
    for (final e in await _api.fetchEpisodeList(workId, page)) _tagEpisode(e),
  ];

  @override
  Future<List<Episode>> fetchToc(String workId) async {
    final all = <Episode>[];
    for (var page = 1; ; page++) {
      final episodes = await fetchTocPage(workId, page);
      all.addAll(episodes);
      if (episodes.length < 100) return all;
    }
  }

  @override
  Future<Episode> fetchEpisode(
    String workId,
    int index, {
    String? url,
  }) async => _tagEpisode(await _api.fetchEpisode(workId, index));

  @override
  Future<NovelSearchResult> searchNovels(NovelSearchQuery query) async {
    final result = await _api.searchNovels(query);
    return NovelSearchResult(
      novels: [for (final n in result.novels) _tagInfo(n)],
      allCount: result.allCount,
    );
  }

  // ApiService はなろうの作品として返すので、サイトの札を付け替える
  NovelInfo _tagInfo(NovelInfo info) => info.copyWith(
    source: source,
    workId: (info.workId ?? info.ncode)?.toNormalizedNcode(),
    ncode: null,
    episodes: info.episodes?.map(_tagEpisode).toList(),
  );

  Episode _tagEpisode(Episode episode) =>
      episode.copyWith(source: source, ncode: const Value(null));
}
