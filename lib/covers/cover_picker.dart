/// アプリの中の画像検索で、表紙の絵を選んでもらう（フォークで追加）。
///
/// 画面は Android 側（CoverPickerActivity.kt）。押された絵の一時ファイルを
/// 受け取り、中身を読んだら片付ける。
library;

import 'dart:io';

import 'package:flutter/services.dart';

const _channel = MethodChannel('novelty/share');

/// 表紙を探す本。
typedef CoverQuery = ({String title, String? author});

/// 選んでもらった結果（番号は頼んだ順）。
typedef CoverPicks = ({Map<int, File> files, List<int> skipped});

/// [queries] の本を順に画像検索で開き、押された絵を集める。
///
/// 途中でやめても、そこまでに選んだ分は返る。
/// この端末で開けないときは [MissingPluginException]。
Future<CoverPicks> pickCoversFromWeb(List<CoverQuery> queries) async {
  final result = await _channel.invokeMapMethod<String, Object?>('pickCovers', {
    'urls': [
      for (final q in queries)
        coverPickerUri(q.title, author: q.author).toString(),
    ],
    'titles': [for (final q in queries) q.title],
  });
  final files = result?['files'] as Map<Object?, Object?>? ?? const {};
  final skipped = result?['skipped'] as List<Object?>? ?? const [];
  return (
    files: {
      for (final MapEntry(:key, :value) in files.entries)
        key! as int: File(value! as String),
    },
    skipped: skipped.cast<int>(),
  );
}

/// [title]（と [author]）で画像検索を開き、押された絵を返す（やめたら null）。
Future<Uint8List?> pickCoverFromWeb(String title, {String? author}) async {
  final picks = await pickCoversFromWeb([(title: title, author: author)]);
  final file = picks.files[0];
  return file == null ? null : takePicked(file);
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
