/// ローカル作品に自動で付けるタグ（フォークで追加）。
///
/// 2段階で付ける。
/// 1. すぐ分かるもの（[fileTagsOf]）：文字数（短編・中編・長編）、作者名の文字
///    （日本の作家・海外の作家）、ファイル名の先頭の分類「(一般小説)」、
///    《〇〇賞受賞作》の賞の名前、青空文庫。
/// 2. 本文から推測するもの（[guessContentTags]）：冒頭の数万字に出てくる言葉の
///    多さから、恋愛・ファンタジー・ミステリーなどを推測する。外れることもあるので、
///    合わないタグは記録の画面で外せる（外したものは付け直さない）。
///
/// たとえるなら、本屋の店員が背表紙と最初の数ページを見て、棚の札を
/// 仮に挿しておくようなもの。
library;

import 'package:novelty/local_library/data/local_library_models.dart';

/// 短編とみなす文字数の上限（だいたい原稿用紙100枚）。
const shortStoryChars = 40000;

/// 中編とみなす文字数の上限（だいたい原稿用紙300枚）。
const novellaChars = 120000;

// 先頭の「(一般小説)」のような分類
final _leadingCategory = RegExp(r'^\s*[(（]([^)）]{1,10})[)）]');
// 《〇〇賞受賞作》の中の賞の名前
final _awardBlock = RegExp('《([^》]*)》');
// 短い順に区切る（「読売文学賞受賞作」→「読売文学賞」と「受賞」）
final _awardName = RegExp('[一-龥ァ-ヶー々A-Za-zＡ-Ｚａ-ｚ]+?賞');
// 漢字・ひらがな（日本の作家らしさ）
final _japaneseLetters = RegExp('[一-龥々ぁ-ゖ]');
// カタカナ・中黒・長音だけ（海外の作家の名前らしさ）
final _katakanaOnly = RegExp(r'^[ァ-ヶー・＝=\s]+$');

/// ファイル名・文字数・作者名から分かるタグ。
List<String> fileTagsOf(LocalWork work) {
  final tags = <String>[
    if (work.charCount < shortStoryChars)
      '短編'
    else if (work.charCount < novellaChars)
      '中編'
    else
      '長編',
  ];
  final author = work.author?.trim();
  if (author != null && author.isNotEmpty) {
    if (_katakanaOnly.hasMatch(author)) {
      tags.add('海外の作家');
    } else if (_japaneseLetters.hasMatch(author)) {
      tags.add('日本の作家');
    }
  }
  final name = work.fileName;
  final category = _leadingCategory.firstMatch(name)?.group(1)?.trim();
  if (category != null &&
      category.isNotEmpty &&
      !RegExp('[0-9０-９「」『』第巻]').hasMatch(category)) {
    tags.add(category);
  }
  for (final block in _awardBlock.allMatches('$name ${work.title}')) {
    final inside = block.group(1)!;
    if (!inside.contains('賞')) continue;
    tags.add('受賞作');
    for (final award in _awardName.allMatches(inside)) {
      final name = award.group(0)!;
      if (name.length >= 3 && name != '受賞') tags.add(name);
    }
  }
  if (name.contains('青空文庫')) tags.add('青空文庫');
  return tags.toSet().toList();
}

/// 本文から推測するタグと、手がかりにする言葉。
const contentTagKeywords = <String, List<String>>{
  '恋愛': [
    '恋',
    '愛して',
    '好きだ',
    '好きです',
    'キス',
    '告白',
    '恋人',
    '婚約',
    '抱きしめ',
    '頬を染め',
  ],
  'ファンタジー': [
    '魔法',
    '魔王',
    '勇者',
    '王国',
    '騎士',
    'ドラゴン',
    'エルフ',
    '精霊',
    '魔術',
    '魔物',
  ],
  '異世界': [
    '異世界',
    '転生',
    '転移',
    'ステータス',
    'スキル',
    'レベル',
  ],
  'SF': [
    '宇宙',
    'ロボット',
    '惑星',
    '宇宙船',
    'アンドロイド',
    '人工知能',
    '銀河',
    '光年',
    '地球',
  ],
  'ミステリー': [
    '事件',
    '刑事',
    '探偵',
    '犯人',
    '殺人',
    '警部',
    '推理',
    '容疑者',
    'アリバイ',
    '死体',
  ],
  'ホラー': [
    '幽霊',
    '怨霊',
    '呪い',
    '悪霊',
    '怪異',
    '化け物',
    '祟り',
    '霊',
    '悲鳴',
  ],
  '時代・歴史': [
    '殿',
    '藩',
    '侍',
    '武士',
    '将軍',
    '奉行',
    '城下',
    '拙者',
    '浪人',
    '大名',
  ],
  '学園': [
    '教室',
    '先生',
    '部活',
    '放課後',
    '生徒会',
    '同級生',
    '高校',
    '授業',
    '転校生',
  ],
  '戦記': [
    '戦争',
    '兵士',
    '軍',
    '艦隊',
    '戦車',
    '師団',
    '将校',
    '前線',
    '砲',
  ],
};

/// 1万字あたり、手がかりの言葉がこれだけ出てきたら、そのタグを付ける。
const _hitsPer10k = 12.0;

/// 推測に使う本文の長さ（冒頭から）。
const contentSampleChars = 30000;

/// 本文（の冒頭）から、内容のタグを推測する（多くて2つ）。
List<String> guessContentTags(String text) {
  final sample = text.length > contentSampleChars
      ? text.substring(0, contentSampleChars)
      : text;
  if (sample.length < 500) return const [];
  final per10k = sample.length / 10000;
  final scores = <String, double>{};
  for (final MapEntry(key: tag, value: words) in contentTagKeywords.entries) {
    var hits = 0;
    for (final word in words) {
      var from = 0;
      while (true) {
        final i = sample.indexOf(word, from);
        if (i < 0) break;
        hits++;
        from = i + word.length;
      }
    }
    scores[tag] = hits / per10k;
  }
  final ranked = scores.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  if (ranked.isEmpty || ranked.first.value < _hitsPer10k) return const [];
  final best = ranked.first.value;
  return [
    for (final e in ranked.take(2))
      if (e.value >= _hitsPer10k && e.value >= best * 0.6) e.key,
  ];
}
