/// 自分で選んだ表紙の絵（フォークで追加）。
///
/// ふだんの表紙はアプリが描く（book_cover.dart）。ここには、本人が選んだ絵を
/// 入れておき、あればそちらを出す。
/// - 保存先は `<documents>/covers/`。名前は「本の鍵から計算した印＋入れた時刻」。
///   一覧のファイルを別に持たず、フォルダの中身がそのまま一覧になる。
/// - 本の鍵は読み方の辞書と同じ形（`local:<作品 id>`・`web:<サイト>:<作品 id>`）。
/// - 絵はネットからアプリが勝手に取ってくることはしない。ブラウザーで本人が
///   選び、共有や保存で渡したものだけを使う。
library;

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 表紙の絵を探しに行っている本。
@immutable
class CoverTarget {
  /// コンストラクタ。
  const CoverTarget({required this.coverKey, required this.title});

  /// 本の鍵。
  final String coverKey;

  /// 作品名。
  final String title;
}

/// 自分で選んだ表紙の絵。アプリ全体で1つ。
abstract final class CustomCovers {
  /// 絵のファイル（本の印 → ファイル）。変わると画面に反映される。
  static final ValueNotifier<Map<String, File>> files = ValueNotifier(const {});

  /// 保存先（テストでは差し替える）。
  @visibleForTesting
  static Future<Directory> Function() directoryOf = () async {
    final documents = await getApplicationDocumentsDirectory();
    return Directory(p.join(documents.path, folderName));
  };

  /// 保存先のフォルダの名前。
  static const folderName = 'covers';

  /// 保存するファイルの名前の形（バックアップから戻すときの確認にも使う）。
  static final RegExp fileNamePattern = RegExp(r'^([0-9a-f]{40})_(\d+)\.img$');

  // これより大きい絵は、縮めてから保存する
  static const int _maxBytes = 1500 * 1024;
  static const _maxWidth = 900;

  // 探しに行ってから、共有された絵を受け付ける長さ
  static const Duration _targetLife = Duration(hours: 1);
  static const _targetKey = 'cover.target.v1';

  /// ローカル作品の鍵。
  static String localKey(String workId) => 'local:$workId';

  static String _markOf(String coverKey) =>
      sha1.convert(utf8.encode(coverKey)).toString();

  /// [coverKey] の本に選んだ絵（無ければ null）。
  static File? of(String? coverKey) =>
      coverKey == null ? null : files.value[_markOf(coverKey)];

  /// 保存してある絵を調べる（起動時と、バックアップを戻したあと）。
  static Future<void> load() async {
    final dir = await directoryOf();
    if (!dir.existsSync()) {
      files.value = const {};
      return;
    }
    final newest = <String, (int, File)>{};
    for (final file in dir.listSync().whereType<File>()) {
      final match = fileNamePattern.firstMatch(p.basename(file.path));
      if (match == null) continue;
      final mark = match.group(1)!;
      final at = int.parse(match.group(2)!);
      if (at >= (newest[mark]?.$1 ?? 0)) newest[mark] = (at, file);
    }
    files.value = {
      for (final MapEntry(:key, :value) in newest.entries) key: value.$2,
    };
  }

  /// [coverKey] の本の表紙を [bytes] の絵にする。
  ///
  /// 絵として開けなければ [FormatException]。
  static Future<void> save(String coverKey, Uint8List bytes) async {
    final image = await _prepare(bytes);
    final dir = await directoryOf();
    if (!dir.existsSync()) dir.createSync(recursive: true);
    final mark = _markOf(coverKey);
    final old = files.value[mark];
    // 同じ名前で書き換えると、画面が前の絵を覚えていて変わらない
    final at = DateTime.now().millisecondsSinceEpoch;
    final file = File(p.join(dir.path, '${mark}_$at.img'));
    await file.writeAsBytes(image, flush: true);
    files.value = {...files.value, mark: file};
    if (old != null && old.path != file.path) _delete(old);
  }

  /// 選んだ絵をやめて、アプリが描く表紙に戻す。
  static Future<void> remove(String coverKey) async {
    final mark = _markOf(coverKey);
    final old = files.value[mark];
    if (old == null) return;
    files.value = {...files.value}..remove(mark);
    _delete(old);
  }

  static void _delete(File file) {
    try {
      if (file.existsSync()) file.deleteSync();
    } on FileSystemException catch (e) {
      debugPrint('前の表紙を消せませんでした: $e');
    }
  }

  // 絵として開けるか確かめ、大きすぎれば縮める
  static Future<Uint8List> _prepare(Uint8List bytes) async {
    ui.ImageDescriptor? descriptor;
    try {
      final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
      descriptor = await ui.ImageDescriptor.encoded(buffer);
      if (bytes.length <= _maxBytes) return bytes;
      final codec = await descriptor.instantiateCodec(
        targetWidth: math.min(descriptor.width, _maxWidth),
      );
      final frame = await codec.getNextFrame();
      final data = await frame.image.toByteData(
        format: ui.ImageByteFormat.png,
      );
      frame.image.dispose();
      codec.dispose();
      return data!.buffer.asUint8List();
    } on Object catch (e) {
      debugPrint('表紙の絵を開けませんでした: $e');
      throw const FormatException('絵として開けませんでした');
    } finally {
      descriptor?.dispose();
    }
  }

  /// ブラウザーへ探しに行く本を覚えておく。
  ///
  /// 探している間にアプリが片付けられても分かるよう、端末に残す。
  static Future<void> startSearch(CoverTarget target) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _targetKey,
      jsonEncode({
        'key': target.coverKey,
        'title': target.title,
        'at': DateTime.now().millisecondsSinceEpoch,
      }),
    );
  }

  /// 探しに行っている本（無い・1時間以上前なら null）。
  static Future<CoverTarget?> searching() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_targetKey);
    if (raw == null) return null;
    try {
      final json = jsonDecode(raw) as Map<String, dynamic>;
      final at = DateTime.fromMillisecondsSinceEpoch(json['at'] as int);
      if (DateTime.now().difference(at) > _targetLife) return null;
      return CoverTarget(
        coverKey: json['key'] as String,
        title: json['title'] as String,
      );
    } on Object {
      return null;
    }
  }

  /// 探し終えた。
  static Future<void> finishSearch() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_targetKey);
  }

  /// 絵を探すページ（ブラウザーの画像検索）。
  static Uri searchUri(String title, {String? author}) =>
      Uri.https('www.google.com', '/search', {
        'udm': '2',
        'q': [title, ?author, '表紙'].join(' '),
      });
}
