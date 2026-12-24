/// Novelty-local で足したデータのバックアップ（フォークで追加）。
///
/// 元のアプリのバックアップ（BackupService）は、なろう・カクヨムの本棚や履歴の
/// データベースだけを書き出す。こちらは、フォークで足した次のものを1つの zip にまとめる。
///
/// - `reader/*.json`：読書の記録（読了・評価・メモ・タグ）、Web 小説のしおりと
///   読書位置、読みの辞書
/// - `local_library/*.json`：ローカルの本棚の一覧・読書位置・しおり、作者の
///   読み取りルール、作者名の変更、連続再生リスト、読み込み設定
/// - `covers/*.img`：自分で選んだ表紙の絵
/// - `manifest.json`：どのアプリの、いつのバックアップか
///
/// 本文（`local_library/texts/`）は入れない。大きすぎるうえ、元のファイルから
/// 取り込み直せば同じ ID（ファイル名から計算する）になり、記録や読書位置がそのまま
/// つながるため。取り込んだフォルダの許可（`sources.json`）も端末ごとのものなので
/// 戻さない。
///
/// 戻すとき、本棚の一覧（`index.json`）は丸ごと置き換えず、今の本棚にある作品へ
/// 「手で直した作品名・作者・読み仮名」だけを写す（本文の無い作品を増やさないため）。
library;

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/read_aloud/voice_cast.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// バックアップの印（ほかのアプリの zip と見分ける）。
const backupAppName = 'novelty-local';

/// バックアップの形式の版。
const backupFormatVersion = 1;

/// 戻した結果。
class LocalBackupSummary {
  /// コンストラクタ。
  const LocalBackupSummary({
    required this.files,
    required this.mergedWorks,
    required this.createdAt,
    this.cast,
    this.castFailed = false,
  });

  /// 配役のJSON。旧形式では null。
  final String? cast;

  /// 本棚などは戻せたが、配役だけ保存できなかったか。
  final bool castFailed;

  /// 戻したファイルの数。
  final int files;

  /// 手で直した作品名などを写した作品の数。
  final int mergedWorks;

  /// バックアップを作った日時。
  final DateTime? createdAt;
}

/// バックアップに入れないファイル（端末ごとのもの）。
const _skipped = {'local_library/sources.json'};

/// [documents]（アプリの書類フォルダ）から、バックアップの zip の中身を作る。
List<int> buildLocalBackup(Directory documents, {DateTime? now, String? cast}) {
  final archive = Archive();
  void add(String name, List<int> bytes) =>
      archive.addFile(ArchiveFile(name, bytes.length, bytes));

  var count = 0;
  for (final folder in ['reader', 'local_library']) {
    final dir = Directory(p.join(documents.path, folder));
    if (!dir.existsSync()) continue;
    for (final file in dir.listSync().whereType<File>()) {
      final name = '$folder/${p.basename(file.path)}';
      if (!name.endsWith('.json') || _skipped.contains(name)) continue;
      add(name, file.readAsBytesSync());
      count++;
    }
  }
  final covers = Directory(p.join(documents.path, CustomCovers.folderName));
  if (covers.existsSync()) {
    for (final file in covers.listSync().whereType<File>()) {
      final name = p.basename(file.path);
      if (!CustomCovers.fileNamePattern.hasMatch(name)) continue;
      add('${CustomCovers.folderName}/$name', file.readAsBytesSync());
      count++;
    }
  }
  add(
    'manifest.json',
    utf8.encode(
      jsonEncode({
        'app': backupAppName,
        'format': backupFormatVersion,
        'createdAt': (now ?? DateTime.now()).toIso8601String(),
        'files': count,
        if (cast != null) 'voiceCast': jsonDecode(cast),
      }),
    ),
  );
  return ZipEncoder().encode(archive);
}

/// バックアップの zip（[bytes]）を [documents] に戻す。
///
/// 形式が違えば [FormatException]。
LocalBackupSummary restoreLocalBackup(Directory documents, List<int> bytes) {
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } on Object {
    throw const FormatException('zip として開けませんでした');
  }
  final manifestFile = archive.findFile('manifest.json');
  if (manifestFile == null) {
    throw const FormatException('Novelty-local のバックアップではありません');
  }
  final manifest =
      jsonDecode(utf8.decode(manifestFile.content)) as Map<String, dynamic>;
  if (manifest['app'] != backupAppName) {
    throw const FormatException('Novelty-local のバックアップではありません');
  }
  if ((manifest['format'] as int? ?? 0) > backupFormatVersion) {
    throw const FormatException(
      '新しい版のアプリで作ったバックアップです。アプリを更新してください',
    );
  }

  // 壊れた配役で復元が途中まで進まないよう、書き込み前に検証する。
  final cast = manifest['voiceCast'];
  if (cast != null &&
      (cast is! Map<String, dynamic> ||
          cast.values.any(
            (work) =>
                work is! Map<String, dynamic> ||
                work.values.any((voice) => voice is! String),
          ))) {
    throw const FormatException('作品別の配役の形式が正しくありません');
  }

  var files = 0;
  var merged = 0;
  for (final entry in archive) {
    final name = entry.name;
    if (!entry.isFile || name == 'manifest.json' || _skipped.contains(name)) {
      continue;
    }
    // 表紙の絵と、決まった2つのフォルダの直下の json だけを戻す（それ以外は無視）
    final parts = name.split('/');
    if (parts.length == 2 && parts[0] == CustomCovers.folderName) {
      if (_restoreCover(documents, parts[1], entry.content)) files++;
      continue;
    }
    if (parts.length != 2 ||
        !{'reader', 'local_library'}.contains(parts[0]) ||
        !parts[1].endsWith('.json') ||
        parts[1].contains('..')) {
      continue;
    }
    final target = File(p.join(documents.path, parts[0], parts[1]));
    if (name == 'local_library/index.json') {
      merged = _mergeIndex(target, entry.content);
      continue;
    }
    _writeAtomically(target, entry.content);
    files++;
  }
  return LocalBackupSummary(
    cast: cast == null ? null : jsonEncode(cast),
    files: files,
    mergedWorks: merged,
    createdAt: DateTime.tryParse(manifest['createdAt'] as String? ?? ''),
  );
}

// 表紙の絵を戻す。同じ本に今入っている絵は、バックアップのものに置き換える
bool _restoreCover(Directory documents, String name, List<int> bytes) {
  final match = CustomCovers.fileNamePattern.firstMatch(name);
  if (match == null) return false;
  final dir = Directory(p.join(documents.path, CustomCovers.folderName));
  if (dir.existsSync()) {
    for (final old in dir.listSync().whereType<File>()) {
      if (p.basename(old.path).startsWith('${match.group(1)}_')) {
        old.deleteSync();
      }
    }
  }
  _writeAtomically(File(p.join(dir.path, name)), bytes);
  return true;
}

// 今の本棚の作品へ、バックアップの「手で直したもの」を写す
int _mergeIndex(File current, List<int> backupBytes) {
  if (!current.existsSync()) return 0;
  final backup = {
    for (final w in jsonDecode(utf8.decode(backupBytes)) as List)
      (w as Map<String, dynamic>)['id'] as String: w,
  };
  final works = (jsonDecode(current.readAsStringSync()) as List)
      .cast<Map<String, dynamic>>();
  var merged = 0;
  for (final work in works) {
    final old = backup[work['id']];
    if (old == null) continue;
    var changed = false;
    if (old['manualMeta'] == true) {
      work
        ..['title'] = old['title']
        ..['author'] = old['author']
        ..['manualMeta'] = true;
      changed = true;
    }
    if (old['titleReading'] != null) {
      work['titleReading'] = old['titleReading'];
      changed = true;
    }
    if (changed) merged++;
  }
  if (merged > 0) _writeAtomically(current, utf8.encode(jsonEncode(works)));
  return merged;
}

void _writeAtomically(File target, List<int> bytes) {
  target.parent.createSync(recursive: true);
  File('${target.path}.restore')
    ..writeAsBytesSync(bytes)
    ..renameSync(target.path);
}

String _stamp(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  return '${t.year}${two(t.month)}${two(t.day)}_'
      '${two(t.hour)}${two(t.minute)}${two(t.second)}';
}

/// 保存先を選んで、バックアップの zip を書き出す（やめたら null）。
Future<String?> exportLocalBackup() async {
  final dir = await FilePicker.platform.getDirectoryPath(
    dialogTitle: 'バックアップの保存先を選択',
  );
  if (dir == null) return null;
  final documents = await getApplicationDocumentsDirectory();
  final bytes = buildLocalBackup(documents, cast: VoiceCast.snapshot());
  final path = p.join(dir, 'novelty-local_${_stamp(DateTime.now())}.zip');
  await File(path).writeAsBytes(bytes, flush: true);
  return path;
}

/// バックアップの zip を選んで戻す（やめたら null）。
Future<LocalBackupSummary?> importLocalBackup() async {
  final result = await FilePicker.platform.pickFiles(
    type: FileType.custom,
    allowedExtensions: ['zip'],
    dialogTitle: 'Novelty-local のバックアップを選択',
  );
  final path = result?.files.singleOrNull?.path;
  if (path == null) return null;
  final documents = await getApplicationDocumentsDirectory();
  try {
    final bytes = await File(path).readAsBytes();
    final result = restoreLocalBackup(documents, bytes);
    await CustomCovers.load();
    try {
      await VoiceCast.restore(result.cast);
    } on Object catch (e) {
      // ファイルはもう戻してあるので、配役だけ戻せなかったことを伝える
      debugPrint('配役を戻せませんでした: $e');
      return LocalBackupSummary(
        files: result.files,
        mergedWorks: result.mergedWorks,
        createdAt: result.createdAt,
        cast: result.cast,
        castFailed: true,
      );
    }
    return result;
  } finally {
    try {
      await FilePicker.platform.clearTemporaryFiles();
    } on Object {
      // 消せなくても続ける
    }
  }
}
