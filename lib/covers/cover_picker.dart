/// アプリの中の画像検索で、表紙の絵を1枚選んでもらう（フォークで追加）。
///
/// 画面は Android 側（CoverPickerActivity.kt）。押された絵の一時ファイルを
/// 受け取り、中身を読んだら片付ける。
library;

import 'dart:io';

import 'package:flutter/services.dart';

const _channel = MethodChannel('novelty/share');

/// [title]（と [author]）で画像検索を開き、押された絵を返す（やめたら null）。
///
/// この端末で開けないときは [MissingPluginException]。
Future<Uint8List?> pickCoverFromWeb(String title, {String? author}) async {
  final path = await _channel.invokeMethod<String>('pickCover', {
    'url': coverPickerUri(title, author: author).toString(),
  });
  if (path == null) return null;
  final file = File(path);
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
