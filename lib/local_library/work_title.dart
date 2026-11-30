/// ローカル作品の「見せる題名」と、版違いのまとめ（フォークで追加）。
///
/// ファイル名から取った題名には、作品名ではない飾りが付いていることが多い。
/// 例: 「金閣寺 (ルビ無しtxt) (2)」「家族八景 (青空文庫対応txt 表紙付)(校正08-04-25)」
/// 表示するときだけ、この飾りを外す（保存している題名は変えない）。
///
/// また、同じ作品の別の版（「(3)」付きのコピーや「校正」付き）は、
/// 飾りを外すと同じ題名になるので、本棚では1枚のカードにまとめる。
/// たとえるなら、同じ本の刷り違いを1冊の背表紙にまとめ、手に取ったときに
/// どの刷りを読むか選ぶ形。
library;

import 'package:novelty/local_library/local_library_models.dart';

// 丸かっこ（全角・半角）の中に、ファイルの説明らしい言葉があるもの
final _decoration = RegExp(
  '[（(][^（）()]*'
  '(?:青空文庫|txt|TXT|Txt|テキスト|ルビ|校正|表紙|縦書|横書|epub|EPUB|zip|ZIP)'
  '[^（）()]*[）)]',
);

// 末尾の「 (2)」など、コピーしたファイルに付く番号（前に空白があるものだけ）
final _copyNumber = RegExp(r'\s+[（(]\d{1,2}[）)]\s*$');

/// 表示に使う題名（ファイルの説明やコピーの番号を外したもの）。
String displayTitleOf(String title) {
  var text = title;
  for (var i = 0; i < 3; i++) {
    final next = text.replaceAll(_decoration, '').replaceAll(_copyNumber, '');
    if (next == text) break;
    text = next;
  }
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  return text.isEmpty ? title : text;
}

/// 版違いを見分けるための鍵（作者と、飾りを外した題名）。
String versionKeyOf(String? author, String title) {
  String normalize(String s) {
    final buffer = StringBuffer();
    for (final rune in s.runes) {
      // 全角の英数字・記号は半角に寄せ、空白は無視する
      if (rune >= 0xFF01 && rune <= 0xFF5E) {
        buffer.writeCharCode(rune - 0xFEE0);
      } else if (rune != 0x20 && rune != 0x3000) {
        buffer.writeCharCode(rune);
      }
    }
    return buffer.toString().toLowerCase();
  }

  return '${normalize(author ?? '')}\u0000${normalize(displayTitleOf(title))}';
}

/// 版違いをまとめた本棚の並び。
class WorkVersions {
  /// コンストラクタ。
  const WorkVersions({required this.heads, required this.versions});

  /// まとめなかったもの。
  static const none = WorkVersions(heads: [], versions: {});

  /// 本棚に出す作品（版違いは代表の1つだけ）。並びは元の順のまま。
  final List<LocalWork> heads;

  /// 代表の作品の id → その作品の版すべて（2つ以上あるときだけ入る）。
  final Map<String, List<LocalWork>> versions;
}

/// [works]（並べ替え済み）の版違いをまとめる。
///
/// 代表は、読みかけの版があればそれ（[readIds] に入っているもの）、
/// 無ければ並びで先に来るもの。
WorkVersions groupWorkVersions(
  List<LocalWork> works, {
  Set<String> readIds = const {},
}) {
  final keys = [for (final w in works) versionKeyOf(w.author, w.title)];
  final byKey = <String, List<LocalWork>>{};
  for (var i = 0; i < works.length; i++) {
    (byKey[keys[i]] ??= []).add(works[i]);
  }
  final heads = <LocalWork>[];
  final versions = <String, List<LocalWork>>{};
  final placed = <String>{};
  for (var i = 0; i < works.length; i++) {
    final key = keys[i];
    if (!placed.add(key)) continue;
    final group = byKey[key]!;
    final head = group.firstWhere(
      (w) => readIds.contains(w.id),
      orElse: () => group.first,
    );
    heads.add(head);
    if (group.length > 1) versions[head.id] = group;
  }
  return WorkVersions(heads: heads, versions: versions);
}
