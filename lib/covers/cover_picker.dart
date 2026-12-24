/// アプリの中の画像検索で、表紙の絵を選んでもらう（フォークで追加）。
///
/// 画面は Android 側（CoverPickerActivity.kt）。押された絵の一時ファイルを
/// 受け取り、中身を読んだら片付ける。
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

const _channel = MethodChannel('novelty/share');
const _progress = MethodChannel('novelty/covers');

/// 表紙を探す本。
typedef CoverQuery = ({String title, String? author});

/// 1冊の結果。
@immutable
class CoverOutcome {
  /// コンストラクタ。
  const CoverOutcome({required this.index, this.file, this.code});

  /// 何番目に頼んだ本か。
  final int index;

  /// 選ばれた絵の一時ファイル（選ばれなければ null）。
  final File? file;

  /// 選ばれなかった理由（coverErrorMessage で日本語にする）。
  final String? code;
}

/// 本人が「とばす」を押したときの [CoverOutcome.code]。
const coverSkippedCode = 'skipped';

/// [queries] の本を順に画像検索で開き、結果を1冊ずつ [onOutcome] に渡す。
///
/// [auto] なら、検索の1枚目を、間をあけながら自動で受け取る。
/// 結果は1冊終わるごとに届くので、途中でアプリが落ちても済んだ分は残る。
/// 返すのは、途中でやめた理由（最後まで進んだ・本人が閉じたなら null）。
/// この端末で開けないときは [MissingPluginException]。
Future<String?> pickCoversFromWeb(
  List<CoverQuery> queries, {
  required Future<void> Function(CoverOutcome outcome) onOutcome,
  bool auto = false,
}) async {
  final seen = <int>{};
  var work = Future<void>.value();
  void handle(Object? raw) {
    if (raw is! Map<Object?, Object?>) return;
    final index = raw['index'];
    // 1冊ごとの知らせと最後のまとめの両方に載るので、先に来たほうだけ使う
    if (index is! int || index >= queries.length || !seen.add(index)) return;
    final path = raw['path'] as String?;
    final outcome = CoverOutcome(
      index: index,
      file: path == null ? null : File(path),
      code: raw['code'] as String?,
    );
    work = work.then((_) async {
      try {
        await onOutcome(outcome);
      } on Object catch (e) {
        // 1冊だめでも、残りは続ける
        debugPrint('表紙の結果を扱えませんでした: $e');
      }
    });
  }

  _progress.setMethodCallHandler((call) async => handle(call.arguments));
  try {
    final result = await _channel.invokeMapMethod<String, Object?>(
      'pickCovers',
      {
        'urls': [
          for (final q in queries)
            coverPickerUri(q.title, author: q.author).toString(),
        ],
        'titles': [for (final q in queries) q.title],
        'auto': auto,
      },
    );
    (result?['outcomes'] as List<Object?>? ?? const []).forEach(handle);
    return result?['stopped'] as String?;
  } finally {
    await work;
    _progress.setMethodCallHandler(null);
  }
}

/// 受け取った絵を読んで、一時ファイルを片付ける。
Future<Uint8List> takePicked(File file) async {
  try {
    return await file.readAsBytes();
  } finally {
    try {
      if (file.existsSync()) file.deleteSync();
    } on FileSystemException {
      // 一時ファイルなので、消せなくても困らない
    }
  }
}

/// アプリの中で開く画像検索のページ（本の表紙は縦長なので、縦長の絵だけ）。
Uri coverPickerUri(String title, {String? author}) =>
    Uri.https('www.bing.com', '/images/search', {
      'q': [title, ?author, '表紙'].join(' '),
      'qft': ' filterui:aspect-tall',
    });
