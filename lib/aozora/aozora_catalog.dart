/// 青空文庫の作品一覧（フォークで追加）。
///
/// 青空文庫が配っている一覧（CSV）を端末に写し、検索はその写しの中だけで行う。
/// 探すたびに通信しないので速く、相手のサーバーにも負担をかけない。
library;

import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/foundation.dart';
import 'package:novelty/aozora/aozora_index.dart';
import 'package:novelty/local_library/meta/kana_index.dart';

/// 青空文庫の1作品。
@immutable
class AozoraWork {
  /// コンストラクタ。
  AozoraWork({
    required this.id,
    required this.title,
    required this.textUrl,
    this.subtitle = '',
    this.titleReading = '',
    this.author = '',
    this.authorReading = '',
    this.translator = '',
    this.writing = '',
    this.published = '',
    this.copyrighted = false,
  });

  /// 保存した形から戻す。
  factory AozoraWork.fromList(List<dynamic> v) => AozoraWork(
    id: v[0] as String,
    title: v[1] as String,
    subtitle: v[2] as String,
    titleReading: v[3] as String,
    author: v[4] as String,
    authorReading: v[5] as String,
    translator: v[6] as String,
    writing: v[7] as String,
    published: v[8] as String,
    textUrl: v[9] as String,
    copyrighted: v[10] as bool,
  );

  /// 保存する形。
  List<Object> toList() => [
    id,
    title,
    subtitle,
    titleReading,
    author,
    authorReading,
    translator,
    writing,
    published,
    textUrl,
    copyrighted,
  ];

  /// 作品ID（6桁）。
  final String id;

  /// 作品名。
  final String title;

  /// 副題（無ければ空）。
  final String subtitle;

  /// 作品名の読み。
  final String titleReading;

  /// 著者（無ければ空）。
  final String author;

  /// 著者の読み。
  final String authorReading;

  /// 翻訳者（無ければ空）。
  final String translator;

  /// 文字遣い（新字新仮名・旧字旧仮名など）。
  final String writing;

  /// 公開日（yyyy-mm-dd）。
  final String published;

  /// 本文（zip）の場所。
  final String textUrl;

  /// 著作権のある作品か（著者などが公開を認めたもの）。
  final bool copyrighted;

  /// 副題まで入れた作品名。
  String get fullTitle => subtitle.isEmpty ? title : '$title　$subtitle';

  /// 本棚でのファイル名（同じ作品を二重に入れない目印）。
  String get fileName => 'aozora_$id.txt';

  /// 作品名のよみがな（無ければ作品名）。
  String get titleSortText => titleReading.isEmpty ? title : titleReading;

  /// 作者のよみがな（無ければ作者名）。
  String get authorSortText => authorReading.isEmpty ? author : authorReading;

  late final String _titleKey = aozoraSearchKey('$title$subtitle');
  late final String _readingKey = aozoraSearchKey(titleReading);
  late final String _peopleKey = aozoraSearchKey(
    '$author $authorReading $translator',
  );
}

/// 青空文庫の一覧の並び順。
enum AozoraSort {
  /// 新しく公開された順（探しているときは、題名の合い方が近い順）。
  newest('新しい順', '青空文庫への公開日が新しい作品'),

  /// 公式のアクセスランキング順。順位の無い作品は後ろ。
  popular('人気順', aozoraRankingSource),

  /// 文字数の少ない順。分からない作品は後ろ。
  shortest('短い順', 'ちょっとした空き時間に'),

  /// 文字数の多い順。分からない作品は後ろ。
  longest('長い順', 'じっくり物語を楽しみたいとき'),

  /// 作品名のよみがな順。
  title('作品名順', '作品名の五十音順'),

  /// 作者のよみがな順。
  author('作者順', '作者名の五十音順');

  const AozoraSort(this.label, this.description);

  /// 表示名。
  final String label;

  /// 説明。
  final String description;

  /// 右端に文字の索引を出すか（よみがな順のときだけ）。
  bool get hasIndex => this == AozoraSort.title || this == AozoraSort.author;

  /// [work] の、右端の索引の見出し（よみがな順でなければ空）。
  String indexOf(AozoraWork work) => switch (this) {
    AozoraSort.newest ||
    AozoraSort.popular ||
    AozoraSort.shortest ||
    AozoraSort.longest => '',
    AozoraSort.title => KanaIndex.labelOf(work.titleSortText),
    AozoraSort.author =>
      work.author.isEmpty
          ? KanaIndex.unknownLabel
          : KanaIndex.labelOf(work.authorSortText),
  };

  /// [works] をこの順に並べる。文字数と順位は [index] から引く。
  ///
  /// 並びが同じになる作品は、作品名のよみがな・作品IDの順で決める。
  List<AozoraWork> apply(
    List<AozoraWork> works, [
    AozoraIndex index = AozoraIndex.empty,
  ]) {
    if (this == AozoraSort.newest) return works;
    // 比べるたびに作ると遅いので、鍵は先に1回だけ作る
    final keyed = [
      for (final work in works)
        (
          order: hasIndex
              ? KanaIndex.orderOf(indexOf(work))
              : _numberOf(work, index),
          author: this == AozoraSort.author
              ? KanaIndex.sortKey(work.authorSortText)
              : '',
          title: KanaIndex.sortKey(work.titleSortText),
          work: work,
        ),
    ]..sort((a, b) {
      final byOrder = a.order.compareTo(b.order);
      if (byOrder != 0) return byOrder;
      final byAuthor = a.author.compareTo(b.author);
      if (byAuthor != 0) return byAuthor;
      final byTitle = a.title.compareTo(b.title);
      return byTitle != 0 ? byTitle : a.work.id.compareTo(b.work.id);
    });
    return [for (final k in keyed) k.work];
  }

  // 分からない値の並び位置（どの順でも最後）
  static const int _last = 1 << 40;

  int _numberOf(AozoraWork work, AozoraIndex index) {
    if (this == AozoraSort.popular) return index.rankOf(work.id) ?? _last;
    final length = index.lengthOf(work.id);
    if (length == null) return _last;
    return this == AozoraSort.longest ? -length : length;
  }
}

/// 作品の一覧。
@immutable
class AozoraCatalog {
  /// コンストラクタ。
  const AozoraCatalog(this.works, {required this.fetchedAt});

  /// すべての作品（新しく公開された順）。
  final List<AozoraWork> works;

  /// 一覧を受け取った時刻。
  final DateTime fetchedAt;

  /// [query] に合う作品。空白で区切ると、すべての言葉に合うものだけ。
  ///
  /// 作品名がそのもの・言葉で始まる・途中に含む、の順に並べる。
  /// [modernOnly] なら、新字新仮名の作品だけ。
  List<AozoraWork> search(String query, {bool modernOnly = false}) {
    final words = [
      for (final word in query.split(RegExp(r'[\s　]+')))
        if (aozoraSearchKey(word) case final key when key.isNotEmpty) key,
    ];
    final ranked = <List<AozoraWork>>[[], [], [], []];
    for (final work in works) {
      if (modernOnly && work.writing != '新字新仮名') continue;
      var rank = 3;
      var matched = true;
      for (final word in words) {
        final title = work._titleKey;
        final reading = work._readingKey;
        final int found;
        if (title == word || reading == word) {
          found = 0;
        } else if (title.startsWith(word) || reading.startsWith(word)) {
          found = 1;
        } else if (title.contains(word) || reading.contains(word)) {
          found = 2;
        } else if (work._peopleKey.contains(word)) {
          found = 3;
        } else {
          matched = false;
          break;
        }
        if (found < rank) rank = found;
      }
      if (matched) ranked[rank].add(work);
    }
    return [for (final works in ranked) ...works];
  }
}

/// 表記ゆれを吸収した検索用の文字列（カタカナ→ひらがな、全角英数→半角）。
String aozoraSearchKey(String text) {
  final out = StringBuffer();
  for (final c in text.toLowerCase().codeUnits) {
    if (c == 0x20 || c == 0x3000 || c == 0x30FB || c == 0xFF65) {
      continue; // 空白と中点
    } else if (c >= 0x30A1 && c <= 0x30F6) {
      out.writeCharCode(c - 0x60);
    } else if (c >= 0xFF01 && c <= 0xFF5E) {
      final half = c - 0xFEE0;
      out.writeCharCode(half >= 0x41 && half <= 0x5A ? half + 0x20 : half);
    } else {
      out.writeCharCode(c);
    }
  }
  return out.toString();
}

/// 受け取った zip（中は CSV）から一覧を作る。
///
/// 一覧として読めなければ [FormatException]。
List<AozoraWork> parseAozoraCatalogZip(Uint8List zip) {
  final file = ZipDecoder()
      .decodeBytes(zip)
      .files
      .where((f) => f.isFile && f.name.toLowerCase().endsWith('.csv'))
      .firstOrNull;
  if (file == null) throw const FormatException('一覧の CSV がありません');
  return parseAozoraCsv(utf8.decode(file.content as List<int>));
}

/// 一覧の CSV を読む。人物ごとに分かれた行を、作品ごとにまとめる。
List<AozoraWork> parseAozoraCsv(String csv) {
  final rows = _rowsOf(csv.startsWith('\uFEFF') ? csv.substring(1) : csv);
  if (!rows.moveNext()) throw const FormatException('一覧が空です');
  // 列の順番が変わっても読めるよう、見出しの名前で探す
  final header = {for (final (i, name) in rows.current.indexed) name: i};
  for (final name in ['作品ID', '作品名', 'テキストファイルURL']) {
    if (!header.containsKey(name)) {
      throw FormatException('一覧に「$name」の列がありません');
    }
  }
  final works = <String, Map<String, String>>{};
  while (rows.moveNext()) {
    final row = rows.current;
    String at(String name) {
      final i = header[name];
      return i == null || i >= row.length ? '' : row[i].trim();
    }

    final id = at('作品ID');
    if (id.isEmpty) continue;
    final url = _textUrlOf(at('テキストファイルURL'));
    if (url == null) continue;
    final work = works.putIfAbsent(
      id,
      () => {
        'title': at('作品名'),
        'subtitle': at('副題'),
        'reading': at('作品名読み'),
        'writing': at('文字遣い種別'),
        'published': at('公開日'),
        'copyright': at('作品著作権フラグ'),
        'url': url,
      },
    );
    final name = _personOf(at('姓'), at('名'));
    final role = at('役割フラグ');
    if (role == '翻訳者') {
      work.putIfAbsent('translator', () => name);
    } else if (role == '著者' || role.isEmpty) {
      if (!work.containsKey('author')) {
        work['author'] = name;
        work['authorReading'] = _personOf(at('姓読み'), at('名読み'));
      }
    } else {
      work.putIfAbsent('other', () => name);
    }
  }
  if (works.isEmpty) throw const FormatException('一覧に作品がありません');
  return [
    for (final MapEntry(key: id, value: w) in works.entries)
      AozoraWork(
        id: id,
        title: w['title']!,
        subtitle: w['subtitle']!,
        titleReading: w['reading']!,
        author: w['author'] ?? w['other'] ?? '',
        authorReading: w['authorReading'] ?? '',
        translator: w['translator'] ?? '',
        writing: w['writing']!,
        published: w['published']!,
        copyrighted: w['copyright'] == 'あり',
        textUrl: w['url']!,
      ),
  ]..sort((a, b) => b.published.compareTo(a.published));
}

/// 端末に写した一覧を読む（無い・壊れているなら null）。
AozoraCatalog? readAozoraCatalog(String path) {
  final file = File(path);
  if (!file.existsSync()) return null;
  try {
    final json = jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
    return AozoraCatalog([
      for (final work in json['works'] as List<dynamic>)
        AozoraWork.fromList(work as List<dynamic>),
    ], fetchedAt: DateTime.fromMillisecondsSinceEpoch(json['at'] as int));
  } on Object catch (e) {
    debugPrint('青空文庫の一覧を読めませんでした: $e');
    return null;
  }
}

/// 一覧を端末に写す。
void writeAozoraCatalog(String path, AozoraCatalog catalog) {
  final file = File(path)..parent.createSync(recursive: true);
  File('$path.tmp')
    ..writeAsStringSync(
      jsonEncode({
        'at': catalog.fetchedAt.millisecondsSinceEpoch,
        'works': [for (final work in catalog.works) work.toList()],
      }),
      flush: true,
    )
    ..renameSync(file.path);
}

// 青空文庫に置かれた zip だけを扱う（よそのサイトのものは形が分からない）
String? _textUrlOf(String url) {
  final uri = Uri.tryParse(url);
  if (uri == null || uri.host != 'www.aozora.gr.jp') return null;
  if (!uri.path.toLowerCase().endsWith('.zip')) return null;
  return uri.replace(scheme: 'https').toString();
}

final RegExp _katakana = RegExp('[ァ-ヺ]');

// 日本の人は「夏目漱石」、カタカナの人は「アーサー・コナン・ドイル」
String _personOf(String family, String given) {
  if (family.isEmpty || given.isEmpty) return '$family$given';
  return _katakana.hasMatch(family) && _katakana.hasMatch(given)
      ? '$given・$family'
      : '$family$given';
}

// CSV を1行ずつ読む（引用符の中のカンマ・改行に対応）
Iterator<List<String>> _rowsOf(String csv) => _rows(csv).iterator;

Iterable<List<String>> _rows(String csv) sync* {
  const quote = 0x22;
  const comma = 0x2C;
  const lf = 0x0A;
  const cr = 0x0D;
  var row = <String>[];
  var i = 0;
  while (i < csv.length) {
    if (csv.codeUnitAt(i) == quote) {
      var end = csv.indexOf('"', i + 1);
      var doubled = false;
      while (end >= 0 &&
          end + 1 < csv.length &&
          csv.codeUnitAt(end + 1) == quote) {
        doubled = true;
        end = csv.indexOf('"', end + 2);
      }
      if (end < 0) throw const FormatException('引用符が閉じていません');
      final cell = csv.substring(i + 1, end);
      row.add(doubled ? cell.replaceAll('""', '"') : cell);
      i = end + 1;
    } else {
      final start = i;
      while (i < csv.length) {
        final c = csv.codeUnitAt(i);
        if (c == comma || c == lf || c == cr) break;
        i++;
      }
      row.add(csv.substring(start, i));
    }
    if (i < csv.length && csv.codeUnitAt(i) == comma) {
      i++;
      // 行の最後のカンマのあとは、空のセル
      if (i == csv.length) row.add('');
      continue;
    }
    while (i < csv.length &&
        (csv.codeUnitAt(i) == cr || csv.codeUnitAt(i) == lf)) {
      i++;
    }
    yield row;
    row = <String>[];
  }
  if (row.isNotEmpty) yield row;
}
