import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/models/novel_search_query.dart';
import 'package:novelty/services/api_service.dart';
import 'package:novelty/sites/narou/novel18_site.dart';
import 'package:novelty/sites/novel_source.dart';

/// 決めた返事をして、来た要求を控えておく通信の代わり。
class _FakeAdapter implements HttpClientAdapter {
  _FakeAdapter({required this.api, this.pages = const {}});

  final List<Object> api;
  final Map<String, String> pages;
  final requests = <RequestOptions>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (options.uri.host == 'api.syosetu.com') {
      return ResponseBody.fromBytes(
        gzip.encode(utf8.encode(jsonEncode(api))),
        200,
      );
    }
    final page = pages[options.uri.toString()];
    if (page == null) return ResponseBody.fromString('not found', 404);
    return ResponseBody.fromString(
      page,
      200,
      headers: {
        Headers.contentTypeHeader: ['text/html; charset=utf-8'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Novel18Site _site(_FakeAdapter adapter) => Novel18Site(
  api: ApiService(
    dio: Dio()..httpClientAdapter = adapter,
    host: NarouHost.adult,
  ),
);

Map<String, Object> _work({int episodes = 3, int type = 1}) => {
  'title': '見本の作品',
  'ncode': 'N1234AB',
  'writer': '見本の作者',
  'nocgenre': 2,
  'noveltype': type,
  'end': 1,
  'general_all_no': episodes,
};

String _tocRow(int i) => '''
<div class="p-eplist__sublist">
  <a class="p-eplist__subtitle" href="/n1234ab/$i/">第$i話</a>
  <div class="p-eplist__update">2026/12/01 00:00</div>
</div>
''';

String _toc(int count) => [
  for (var i = 1; i <= count; i++) _tocRow(i),
].join();

const _serialEpisode = '''
<h1 class="p-novel__title p-novel__title--rensai">はじまり</h1>
<div class="p-novel__number">1/1</div>
<div class="p-novel__text"><p>本文</p></div>
''';

void main() {
  test('検索は成人向けの API に、掲載サイトで絞り込んで尋ねる', () async {
    final adapter = _FakeAdapter(
      api: [
        {'allcount': 1},
        _work(),
      ],
    );
    final result = await _site(adapter).searchNovels(
      const NovelSearchQuery(
        source: NovelSource.novel18,
        genreId: ['2'],
        order: 'dailypoint',
      ),
    );

    final uri = adapter.requests.single.uri;
    expect(uri.path, '/novel18api/api/');
    expect(uri.queryParameters['nocgenre'], '2');
    expect(uri.queryParameters.containsKey('genre'), isFalse);
    expect(uri.queryParameters['order'], 'dailypoint');

    final novel = result.novels.single;
    expect(novel.source, NovelSource.novel18);
    expect(novel.workId, 'n1234ab');
    expect(novel.ncode, isNull);
    expect(novel.genreId, '2');
  });

  test('作品のページは年齢確認の印を付けて novel18 から取る', () async {
    final adapter = _FakeAdapter(
      api: [
        {'allcount': 1},
        _work(),
      ],
      pages: {'https://novel18.syosetu.com/n1234ab/': _toc(3)},
    );
    final info = await _site(adapter).fetchNovelInfo('n1234ab');

    expect(info.source, NovelSource.novel18);
    expect(info.episodes, hasLength(3));
    expect(info.episodes!.first.source, NovelSource.novel18);
    expect(info.episodes!.first.ncode, isNull);
    expect(info.episodes!.last.index, 3);
    final page = adapter.requests.last;
    expect(page.uri.host, 'novel18.syosetu.com');
    expect(page.headers['Cookie'], 'over18=yes');
  });

  test('1話だけの連載を短編と取り違えず、話のページを開く', () async {
    final adapter = _FakeAdapter(
      api: [
        {'allcount': 1},
        _work(episodes: 1),
      ],
      pages: {
        'https://novel18.syosetu.com/n1234ab/1/': _serialEpisode,
      },
    );
    final episode = await _site(adapter).fetchEpisode('n1234ab', 1);

    expect(episode.source, NovelSource.novel18);
    expect(episode.subtitle, 'はじまり');
    expect(episode.body, contains('本文'));
  });

  test('なろうの通信には、年齢確認の印を付けない', () async {
    final adapter = _FakeAdapter(
      api: const [],
      pages: {'https://ncode.syosetu.com/n1234ab/': _toc(1)},
    );
    await ApiService(
      dio: Dio()..httpClientAdapter = adapter,
    ).fetchEpisodeList('n1234ab', 1);

    expect(adapter.requests.single.headers.containsKey('Cookie'), isFalse);
  });
}
