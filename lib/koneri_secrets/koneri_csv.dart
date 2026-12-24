/// 公開されたスプレッドシート（CSV）を、ヒミツの一覧にする（フォークで追加）。
library;

/// 受け付ける件数の上限。
const koneriMaxSecrets = 1000;

/// 1件の長さの上限。
const koneriMaxLength = 500;

// 見出し（A1）。ログイン画面などの、別のページを取り込まないための目印
const _header = 'ヒミツ';

/// [csv] の A 列を読む。
///
/// 見出しと空の行は除く。見出しが違う・壊れている・1件も無いときは
/// [FormatException]。
List<String> parseKoneriCsv(String csv) {
  final column = _firstColumn(
    csv.startsWith('\uFEFF') ? csv.substring(1) : csv,
  );
  if (column.isEmpty || column.first.trim() != _header) {
    throw const FormatException('A1 が「$_header」ではありません');
  }
  final texts = [
    for (final cell in column.skip(1).map(_clean))
      if (cell.isNotEmpty && cell.length <= koneriMaxLength) cell,
  ];
  if (texts.isEmpty) throw const FormatException('ヒミツが1件もありません');
  return texts.take(koneriMaxSecrets).toList();
}

// 改行のほかの制御文字は、画面を乱すだけなので落とす
String _clean(String cell) => cell
    .replaceAll('\r\n', '\n')
    .replaceAll(RegExp(r'[\u0000-\u0009\u000B-\u001F\u007F]'), '')
    .trim();

// 引用符・カンマ・セルの中の改行に対応して、各行の1つ目のセルを取り出す
List<String> _firstColumn(String csv) {
  final cells = <String>[];
  final cell = StringBuffer();
  var column = 0;
  var quoted = false;
  var started = false;
  void endRow() {
    cells.add(cell.toString());
    cell.clear();
    column = 0;
    started = false;
  }

  for (var i = 0; i < csv.length; i++) {
    final c = csv[i];
    if (quoted) {
      if (c != '"') {
        if (column == 0) cell.write(c);
      } else if (i + 1 < csv.length && csv[i + 1] == '"') {
        if (column == 0) cell.write('"');
        i++;
      } else {
        quoted = false;
      }
      continue;
    }
    switch (c) {
      case '"' when !started:
        quoted = true;
        started = true;
      case ',':
        column++;
        started = false;
      case '\r' when i + 1 < csv.length && csv[i + 1] == '\n':
        break;
      case '\n' || '\r':
        endRow();
      default:
        started = true;
        if (column == 0) cell.write(c);
    }
  }
  if (quoted) throw const FormatException('引用符が閉じていません');
  if (cell.isNotEmpty || column > 0) endRow();
  return cells;
}
