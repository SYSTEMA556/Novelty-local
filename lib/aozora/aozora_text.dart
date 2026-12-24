/// 青空文庫の本文ファイル（zip）を、読める文章にする（フォークで追加）。
library;

import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:novelty/aozora/jisx0213_table.dart';
import 'package:novelty/text/plain_text_novel_parser.dart';

/// zip の中の本文を取り出す。本文が無ければ [FormatException]。
///
/// ルビや字下げの記号はそのまま残す（読書画面がいつものとおり扱う）。
String readAozoraZip(Uint8List zip) {
  final file = ZipDecoder()
      .decodeBytes(zip)
      .files
      .where((f) => f.isFile && f.name.toLowerCase().endsWith('.txt'))
      .firstOrNull;
  if (file == null) throw const FormatException('本文のファイルがありません');
  final bytes = Uint8List.fromList(file.content as List<int>);
  return restoreGaiji(PlainTextNovelParser.decode(bytes));
}

final RegExp _gaiji = RegExp('※［＃([^］\n]*)］');
final RegExp _unicode = RegExp('U[+＋]([0-9A-Fa-f]{4,6})');
final RegExp _jis = RegExp(
  r'(?:第[34]水準|面区点番号|、)([12])-(\d{1,2})-(\d{1,2})',
);

/// 「※［＃「てへん＋劣」、第3水準1-84-77］」のような注記を、その漢字に戻す。
///
/// 番号の無いもの・表に無いものは、そのまま残す。
String restoreGaiji(String text) => text.replaceAllMapped(_gaiji, (match) {
  final note = match.group(1)!;
  final jis = _jis.firstMatch(note);
  if (jis != null) {
    final char = jisx0213Char(
      int.parse(jis.group(1)!),
      int.parse(jis.group(2)!),
      int.parse(jis.group(3)!),
    );
    if (char != null) return char;
  }
  final unicode = _unicode.firstMatch(note);
  if (unicode != null) {
    final code = int.parse(unicode.group(1)!, radix: 16);
    final surrogate = code >= 0xD800 && code <= 0xDFFF;
    if (code >= 0x20 && code <= 0x10FFFF && !surrogate) {
      return String.fromCharCode(code);
    }
  }
  return match.group(0)!;
});

/// 面区点番号の文字（無ければ null）。
String? jisx0213Char(int plane, int row, int cell) {
  final runes = jisx0213Rows[plane * 100 + row]?.runes;
  if (runes == null || cell < 1 || cell > runes.length) return null;
  final code = runes.elementAt(cell - 1);
  return code == jisx0213Missing ? null : String.fromCharCode(code);
}
