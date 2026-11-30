/// フォルダの再スキャンと、元ファイルの読み込み（フォークで追加）。
///
/// このファイルの関数はすべて同期・純粋に近く、`Isolate.run` の中で呼ぶ前提。
/// - 変更の判定は「大きさ:更新日時(ms)」の署名（[fileSignature]）だけで行い、
///   中身のハッシュは取らない（数千ファイルでも速くするため）。
/// - [planScan] は I/O を持たない純粋関数で、追加・更新・変化なし・消失に仕分ける。
/// - [readSourceText] は文字コードを判別し、指定があれば元ファイルを UTF-8 に
///   書き直す。読めないバイトが1つでもあれば書き直さない（不可逆な損失を防ぐ）。
library;

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/local_library/import/epub_text.dart';
import 'package:novelty/local_library/meta/meta_rules.dart';
import 'package:novelty/local_library/meta/work_meta_detector.dart';
import 'package:novelty/text/plain_text_novel_parser.dart';
import 'package:path/path.dart' as p;

/// 取り込んだフォルダ（再スキャンのために覚えておく）。
///
/// [files] は「作品ID → ファイルの目印（大きさと更新日時）」。
/// 目印が変わったファイルは、中身が書き換わったものとして取り込み直す。
@immutable
class FolderSource {
  /// コンストラクタ。
  const FolderSource({
    required this.path,
    this.files = const {},
    this.scannedAt,
  });

  /// JSON から復元する。
  factory FolderSource.fromJson(Map<String, dynamic> json) => FolderSource(
    path: json['path'] as String,
    files: {
      for (final e in (json['files'] as Map<String, dynamic>? ?? {}).entries)
        e.key: e.value as String,
    },
    scannedAt: DateTime.tryParse(json['scannedAt'] as String? ?? ''),
  );

  /// フォルダの場所。
  final String path;

  /// 作品ID → ファイルの目印。
  final Map<String, String> files;

  /// 最後にスキャンした日時。
  final DateTime? scannedAt;

  /// JSON に変換する。
  Map<String, dynamic> toJson() => {
    'path': path,
    'files': files,
    if (scannedAt != null) 'scannedAt': scannedAt!.toIso8601String(),
  };
}

/// フォルダの中で見つかった .txt ファイル。
@immutable
class ScannedFile {
  /// コンストラクタ。
  const ScannedFile({
    required this.path,
    required this.id,
    required this.signature,
  });

  /// ファイルの場所。
  final String path;

  /// 作品ID（ファイル名から決まる）。
  final String id;

  /// 目印（大きさ:更新日時）。
  final String signature;
}

/// ファイルの目印（大きさと更新日時）。中身が変わると、ふつうはどちらかが変わる。
String fileSignature(FileStat stat) =>
    '${stat.size}:${stat.modified.millisecondsSinceEpoch}';

/// フォルダ（サブフォルダ含む）の .txt を名前順に列挙する（Isolate から呼ぶ）。
///
/// 同じファイル名が複数あるときは、先に見つかった方だけを使う
/// （作品IDがファイル名から決まるため）。
List<ScannedFile> listFolder(String dirPath) {
  final entries = <(String, FileStat)>[];
  for (final entity in Directory(dirPath).listSync(
    recursive: true,
    followLinks: false,
  )) {
    if (entity is File && isImportableBook(entity.path)) {
      entries.add((entity.path, entity.statSync()));
    }
  }
  entries.sort((a, b) => a.$1.compareTo(b.$1));
  final seen = <String>{};
  return [
    for (final (path, stat) in entries)
      if (seen.add(LocalLibraryStore.idForFileName(p.basename(path))))
        ScannedFile(
          path: path,
          id: LocalLibraryStore.idForFileName(p.basename(path)),
          signature: fileSignature(stat),
        ),
  ];
}

/// スキャンの段取り（何を追加し、何を取り込み直すか）。
@immutable
class ScanPlan {
  /// コンストラクタ。
  const ScanPlan({
    required this.toAdd,
    required this.toUpdate,
    required this.unchanged,
    required this.missingIds,
  });

  /// 本棚に無い新しいファイル。
  final List<ScannedFile> toAdd;

  /// 前回から中身が変わったファイル。
  final List<ScannedFile> toUpdate;

  /// 変わっていない（または目印を初めて記録する）ファイルの数。
  final int unchanged;

  /// 前回はこのフォルダにあったのに、見つからなくなった作品のID。
  final List<String> missingIds;
}

/// 見つかったファイルと前回の記録・本棚の中身を見比べて段取りを決める。
///
/// 本棚にあっても目印の記録が無いもの（再スキャン機能より前に取り込んだもの）は、
/// 取り込み直さずに目印だけを記録する（何千件も一度に取り込み直さないため）。
ScanPlan planScan(
  List<ScannedFile> files,
  Map<String, String> previous,
  Set<String> knownIds,
) {
  final toAdd = <ScannedFile>[];
  final toUpdate = <ScannedFile>[];
  var unchanged = 0;
  final present = <String>{};
  for (final file in files) {
    present.add(file.id);
    if (!knownIds.contains(file.id)) {
      toAdd.add(file);
    } else {
      final before = previous[file.id];
      if (before != null && before != file.signature) {
        toUpdate.add(file);
      } else {
        unchanged++;
      }
    }
  }
  return ScanPlan(
    toAdd: toAdd,
    toUpdate: toUpdate,
    unchanged: unchanged,
    missingIds: [
      for (final id in previous.keys)
        if (!present.contains(id) && knownIds.contains(id)) id,
    ],
  );
}

/// 取り込み直した1ファイルの結果。
@immutable
class UpdatedText {
  /// コンストラクタ。
  const UpdatedText({
    required this.id,
    required this.charCount,
    required this.meta,
  });

  /// 作品ID。
  final String id;

  /// 文字数。
  final int charCount;

  /// 読み取り直した作品名・作者。
  final WorkMeta meta;
}

/// 本棚に取り込めるファイルか（.txt と .epub。フォークで EPUB を追加）。
bool isImportableBook(String path) {
  final lower = path.toLowerCase();
  return lower.endsWith('.txt') || lower.endsWith('.epub');
}

/// 元のファイルを読んだ結果。
///
/// title・author は EPUB の目録に書かれていたもの（テキストなら null）。
typedef SourceText = ({
  String text,
  bool nonUtf8,
  bool converted,
  String? title,
  String? author,
});

/// 元のファイルを読む（UTF-8 以外の文字コードも読む）。
///
/// [convertSource] なら、UTF-8 以外のファイルを UTF-8 で書き直す
/// （読めない文字が1つでもあるときは、元の中身を失わないよう書き直さない。
/// 書き込めない場所のファイルもそのまま）。
SourceText readSourceText(String path, {bool convertSource = false}) {
  // EPUB は中の本文を取り出す（元のファイルは書き直さない）
  if (path.toLowerCase().endsWith('.epub')) {
    final epub = readEpub(File(path).readAsBytesSync());
    return (
      text: epub.text,
      nonUtf8: false,
      converted: false,
      title: epub.title,
      author: epub.author,
    );
  }
  final decoded = PlainTextNovelParser.decodeDetailed(
    File(path).readAsBytesSync(),
  );
  final nonUtf8 = decoded.encoding != 'UTF-8';
  var converted = false;
  if (nonUtf8 && convertSource && decoded.errors == 0) {
    final tmp = File('$path.utf8tmp');
    try {
      tmp
        ..writeAsStringSync(decoded.text, flush: true)
        ..renameSync(path);
      converted = true;
    } on Object {
      if (tmp.existsSync()) tmp.deleteSync();
    }
  }
  return (
    text: decoded.text,
    nonUtf8: nonUtf8,
    converted: converted,
    title: null,
    author: null,
  );
}

/// [updateTexts] の結果。
typedef UpdateTextsResult = ({
  List<UpdatedText> updated,
  List<String> failed,
  int nonUtf8,
  int converted,
});

/// 中身が変わったファイルを読み直して本文を書き換える（Isolate から呼ぶ）。
///
/// 読めなかったファイルは failed にファイル名を入れて返す。
UpdateTextsResult updateTexts(
  List<ScannedFile> files,
  String textsDirPath,
  MetaRuleSet rules, {
  bool convertSource = false,
}) {
  final results = <UpdatedText>[];
  final failed = <String>[];
  var nonUtf8 = 0;
  var converted = 0;
  for (final file in files) {
    final fileName = p.basename(file.path);
    try {
      final source = readSourceText(file.path, convertSource: convertSource);
      final text = source.text;
      if (source.nonUtf8) nonUtf8++;
      if (source.converted) converted++;
      File(p.join(textsDirPath, '${file.id}.txt')).writeAsStringSync(text);
      results.add(
        UpdatedText(
          id: file.id,
          charCount: text.length,
          meta: metaOfSource(source, fileName, text, rules),
        ),
      );
    } on Object {
      failed.add(fileName);
    }
  }
  return (
    updated: results,
    failed: failed,
    nonUtf8: nonUtf8,
    converted: converted,
  );
}

/// [convertFolderToUtf8] の結果。
typedef ConvertFolderResult = ({
  int converted,
  int nonUtf8,
  Map<String, String> signatures,
});

/// フォルダの中の UTF-8 以外の .txt を UTF-8 で書き直す（Isolate から呼ぶ）。
///
/// 結果の signatures には、書き直したファイルの新しい目印（大きさ・日時）を入れる。
/// 読めない文字があるファイルは書き直さない（[readSourceText]）。
ConvertFolderResult convertFolderToUtf8(String dirPath) {
  var converted = 0;
  var nonUtf8 = 0;
  final signatures = <String, String>{};
  for (final file in listFolder(dirPath)) {
    try {
      final result = readSourceText(file.path, convertSource: true);
      if (result.nonUtf8) nonUtf8++;
      if (!result.converted) continue;
      converted++;
      signatures[file.id] = fileSignature(File(file.path).statSync());
    } on Object {
      // 読めないファイルはそのまま
    }
  }
  return (converted: converted, nonUtf8: nonUtf8, signatures: signatures);
}

/// 作品名・作者を決める。EPUB の目録に書かれていればそれを使う。
WorkMeta metaOfSource(
  SourceText source,
  String fileName,
  String text,
  MetaRuleSet rules,
) {
  final detected = WorkMetaDetector.detect(
    fileName: fileName,
    head: text,
    rules: rules,
  );
  final title = source.title;
  if (title == null) return detected;
  return WorkMeta(title: title, author: source.author ?? detected.author);
}

/// 索引を作るときに読む冒頭の大きさ（作者・作品名の判定と文字コードの見分けに足りる量）。
const int indexHeadBytes = 24 * 1024;

/// 元のファイルの冒頭を読む（文字コードを見分けて文字にする）。
///
/// 返す `bytes` は読んだバイト数、`total` はファイル全体のバイト数、
/// `encoding` は見分けた文字コード。
SourceHead readSourceHead(
  String path, {
  int maxBytes = indexHeadBytes,
}) {
  final file = File(path).openSync();
  try {
    final total = file.lengthSync();
    var data = file.readSync(maxBytes);
    // 途中で切れた多バイト文字で判別が乱れないよう、文字の切れ目まで戻す
    if (data.length < total) data = data.sublist(0, _cutPoint(data));
    final decoded = PlainTextNovelParser.decodeDetailed(data);
    return (
      text: decoded.text,
      bytes: data.length,
      total: total,
      encoding: decoded.encoding,
    );
  } finally {
    file.closeSync();
  }
}

// 末尾の、途中で切れているかもしれない1文字を落とす位置。
// UTF-8 の続きのバイト（10xxxxxx）をさかのぼり、その先頭のバイトごと落とす。
// UTF-16 は2バイトずつなので偶数にそろえる。
int _cutPoint(List<int> data) {
  var i = data.length - 1;
  var back = 0;
  while (i > 0 && back < 3 && (data[i] & 0xC0) == 0x80) {
    i--;
    back++;
  }
  var end = data[i] >= 0x80 ? i : data.length;
  if (end.isOdd) end--;
  return end;
}

/// [readSourceHead] の結果。
typedef SourceHead = ({String text, int bytes, int total, String encoding});

/// 冒頭の文字数とバイト数の割合から、全体の文字数を見積もる。
int estimateCharCount(SourceHead head) {
  if (head.bytes <= 0 || head.bytes >= head.total) return head.text.length;
  return (head.text.length * head.total / head.bytes).round();
}

/// [indexBatch] の1ファイルの結果。
typedef IndexedFile = ({
  ScannedFile file,
  WorkMeta? meta,
  int charCount,
  bool estimated,
  bool nonUtf8,
  bool converted,
});

/// フォルダのファイルを、本文を写さずに索引だけ作る（Isolate から呼ぶ）。
///
/// .txt は冒頭だけを読み、作者・作品名を判定して文字数を見積もる。
/// EPUB（目録が要る）と、元のファイルを UTF-8 に書き直す設定のときは全体を読む。
/// 読めなかったファイルは meta が null。
List<IndexedFile> indexBatch(
  List<ScannedFile> files,
  MetaRuleSet rules, {
  bool convertSource = false,
}) {
  return [
    for (final file in files) _indexOne(file, rules, convertSource),
  ];
}

IndexedFile _indexOne(ScannedFile file, MetaRuleSet rules, bool convert) {
  final fileName = p.basename(file.path);
  try {
    if (convert || file.path.toLowerCase().endsWith('.epub')) {
      final source = readSourceText(file.path, convertSource: convert);
      return (
        file: file,
        meta: metaOfSource(source, fileName, source.text, rules),
        charCount: source.text.length,
        estimated: false,
        nonUtf8: source.nonUtf8,
        converted: source.converted,
      );
    }
    final head = readSourceHead(file.path);
    final meta = WorkMetaDetector.detect(
      fileName: fileName,
      head: head.text,
      rules: rules,
    );
    return (
      file: file,
      meta: meta,
      charCount: estimateCharCount(head),
      estimated: head.bytes < head.total,
      nonUtf8: head.encoding != 'UTF-8',
      converted: false,
    );
  } on Object {
    return (
      file: file,
      meta: null,
      charCount: 0,
      estimated: false,
      nonUtf8: false,
      converted: false,
    );
  }
}

/// 元のファイルを全部読んで、正しい文字数を数える（Isolate から呼ぶ）。
///
/// 読めなかったものは結果に入れない。
Map<String, int> countSourceChars(Map<String, String> pathsById) {
  final counts = <String, int>{};
  for (final MapEntry(key: id, value: path) in pathsById.entries) {
    try {
      counts[id] = readSourceText(path).text.length;
    } on Object {
      // 開けないファイルは次の機会に
    }
  }
  return counts;
}
