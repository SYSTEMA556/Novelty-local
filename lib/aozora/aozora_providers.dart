/// 青空文庫の一覧と、作品の受け取り（フォークで追加）。
library;

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novelty/aozora/aozora_catalog.dart';
import 'package:novelty/aozora/aozora_certificate.dart';
import 'package:novelty/aozora/aozora_text.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// 作品の一覧の場所（青空文庫が配っている、作品の情報をまとめた CSV）。
const aozoraCatalogUrl =
    'https://www.aozora.gr.jp/index_pages/list_person_all_extended_utf8.zip';

/// 青空文庫からファイルを受け取る係（テストでは差し替える）。
final Provider<AozoraClient> aozoraClientProvider = Provider(
  (ref) => AozoraClient(),
);

/// 青空文庫からファイルを受け取る係。
class AozoraClient {
  /// コンストラクタ。
  AozoraClient({Dio? dio, SecurityContext? context})
    : _dio =
          dio ??
          (Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 60),
            ),
          )..httpClientAdapter = IOHttpClientAdapter(
            createHttpClient: () =>
                HttpClient(context: context ?? aozoraSecurityContext()),
          ));

  final Dio _dio;

  /// [url] のファイル。
  Future<Uint8List> download(String url) async {
    final response = await _dio.get<List<int>>(
      url,
      options: Options(responseType: ResponseType.bytes),
    );
    return Uint8List.fromList(response.data!);
  }
}

/// オフラインモードの間に、通信が要ることを頼まれた。
class AozoraOfflineException implements Exception {
  /// コンストラクタ。
  const AozoraOfflineException();
}

/// 失敗の理由を、読んで分かる日本語にする。
String aozoraErrorMessage(Object error) => switch (error) {
  AozoraOfflineException() => 'オフラインモードなので、青空文庫につなげません',
  DioException(:final response?) when response.statusCode == 404 =>
    '青空文庫に、このファイルが見つかりませんでした（404）',
  DioException(:final response?) =>
    '青空文庫がエラーを返しました。時間をあけて試してください（${response.statusCode}）',
  DioException(error: TlsException()) =>
    '青空文庫と安全につながれませんでした。パソコンやスマホの日付と、'
        'セキュリティソフトの設定を確かめてください',
  DioException(:final type) => switch (type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.receiveTimeout ||
    DioExceptionType.sendTimeout => '青空文庫の返事が遅すぎました。時間をあけて試してください',
    _ => '青空文庫につながりませんでした。通信を確かめてください',
  },
  FormatException() || UnsupportedError() => '受け取ったファイルを読めませんでした',
  FileSystemException() => '端末に保存できませんでした。空き容量を確かめてください',
  _ => 'うまくいきませんでした',
};

/// 青空文庫の作品一覧。端末の写しを使い、無ければ受け取る。
final aozoraCatalogProvider =
    AsyncNotifierProvider<AozoraCatalogNotifier, AozoraCatalog>(
      AozoraCatalogNotifier.new,
      // 失敗したら、画面のボタンで本人がやり直す
      retry: (_, _) => null,
    );

/// [aozoraCatalogProvider] の中身。
class AozoraCatalogNotifier extends AsyncNotifier<AozoraCatalog> {
  /// これより古い写しは、開いたときに裏で新しくする。
  static const Duration freshFor = Duration(days: 30);

  @override
  Future<AozoraCatalog> build() async {
    final path = await _path();
    final saved = await _readInBackground(path);
    if (saved == null) return _fetch(path);
    if (DateTime.now().difference(saved.fetchedAt).abs() > freshFor) {
      unawaited(_refreshQuietly(path));
    }
    return saved;
  }

  /// 一覧を新しくする。失敗したら、前の一覧を残して例外を投げる。
  Future<void> refresh() async {
    final catalog = await _fetch(await _path());
    if (ref.mounted) state = AsyncData(catalog);
  }

  Future<void> _refreshQuietly(String path) async {
    try {
      // 先に前の一覧を見せてから
      await Future<void>.delayed(Duration.zero);
      final catalog = await _fetch(path);
      if (ref.mounted) state = AsyncData(catalog);
    } on Object catch (e) {
      debugPrint('青空文庫の一覧を新しくできませんでした: $e');
    }
  }

  Future<AozoraCatalog> _fetch(String path) async {
    if (ref.read(isOfflineModeProvider)) throw const AozoraOfflineException();
    final zip = await ref.read(aozoraClientProvider).download(aozoraCatalogUrl);
    return _saveInBackground(path, zip);
  }

  static Future<String> _path() async => p.join(
    (await getApplicationDocumentsDirectory()).path,
    'aozora',
    'catalog.json',
  );
}

/// 受け取っている最中の作品（作品ID）。
final aozoraDownloadsProvider =
    NotifierProvider<AozoraDownloadsNotifier, Set<String>>(
      AozoraDownloadsNotifier.new,
    );

/// 作品を受け取って、本棚に入れる係。
class AozoraDownloadsNotifier extends Notifier<Set<String>> {
  // 続けて頼まれても、1つずつ順に受け取る
  Future<void> _last = Future.value();

  @override
  Set<String> build() => const {};

  /// [work] を本棚に入れて返す。もう入っていれば、それを返す。
  Future<LocalWork> save(AozoraWork work) async {
    final works = await ref.read(localWorksProvider.future);
    final id = LocalLibraryStore.idForFileName(work.fileName);
    final owned = works.where((w) => w.id == id).firstOrNull;
    if (owned != null) return owned;
    if (ref.read(isOfflineModeProvider)) throw const AozoraOfflineException();
    state = {...state, work.id};
    final turn = Completer<void>();
    final before = _last;
    _last = turn.future;
    try {
      await before;
      final zip = await ref.read(aozoraClientProvider).download(work.textUrl);
      final text = await _readZipInBackground(zip);
      return await ref
          .read(localWorksProvider.notifier)
          .addText(
            fileName: work.fileName,
            text: text,
            title: work.fullTitle,
            author: work.author,
            titleReading: work.titleReading,
          );
    } finally {
      turn.complete();
      if (ref.mounted) state = {...state}..remove(work.id);
    }
  }
}

// Isolate に余計なものを渡さないよう、トップレベルの関数から呼ぶ
Future<AozoraCatalog?> _readInBackground(String path) =>
    Isolate.run(() => readAozoraCatalog(path));

Future<AozoraCatalog> _saveInBackground(String path, Uint8List zip) =>
    Isolate.run(() {
      final catalog = AozoraCatalog(
        parseAozoraCatalogZip(zip),
        fetchedAt: DateTime.now(),
      );
      // 保存できなくても、受け取った一覧は見せる
      try {
        writeAozoraCatalog(path, catalog);
      } on FileSystemException catch (e) {
        debugPrint('青空文庫の一覧を保存できませんでした: $e');
      }
      return catalog;
    });

Future<String> _readZipInBackground(Uint8List zip) =>
    Isolate.run(() => readAozoraZip(zip));
