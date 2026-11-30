/// 作品の「カード」表示（フォークで追加）。
///
/// 動画アプリのサムネイルのように、作品を2列のカードで並べるための部品。
/// 小説にはサムネイルが無いので、絵の代わりに次の3つでカードの「顔」を作る。
/// - 背景の色：ジャンル（ローカルの作品は作者）ごとに決まった色
/// - 大きな題名
/// - ひとこと：あらすじの最初の一文など
///
/// ランキング（なろう・カクヨム）とローカル本棚のグリッドの両方で使う。
library;

import 'package:flutter/material.dart';
import 'package:novelty/theme/novelty_design.dart';

/// [seed]（ジャンルや作者）ごとに決まった、カードの背景色。
///
/// 同じ [seed] なら毎回同じ色になる。白い文字が読めるよう暗めにする。
Color novelCardColor(String seed, {String? variant}) =>
    NoveltyCardPalette.base(seed, variant: variant);

/// あらすじから、カードに載せるひとこと（最初の一文）を作る。
///
/// 改行や空白はまとめ、句点・感嘆符・疑問符までを1文とする。
/// [maxLength] 文字を超えるときは切って「…」を付ける。
String? novelCardBlurb(String? story, {int maxLength = 60}) {
  if (story == null) return null;
  final text = story.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (text.isEmpty) return null;
  final end = RegExp('[。！？!?]').firstMatch(text)?.end ?? text.length;
  final sentence = text.substring(0, end);
  if (sentence.length <= maxLength) return sentence;
  return '${sentence.substring(0, maxLength)}…';
}

/// 作品のカード。
class NovelCard extends StatelessWidget {
  /// コンストラクタ。
  const NovelCard({
    required this.title,
    required this.colorSeed,
    required this.onTap,
    this.colorVariant,
    this.rank,
    this.label,
    this.blurb,
    this.badge,
    this.meta,
    this.progress,
    this.onLongPress,
    super.key,
  });

  /// 題名。
  final String title;

  /// 背景色を決める文字列（ジャンルや作者）。
  final String colorSeed;

  /// 色を少しずらす文字列（題名など。同じジャンルのカードを見分けるため）。
  final String? colorVariant;

  /// 順位（無ければ出さない）。
  final int? rank;

  /// 右上の小さな見出し（ジャンル名・作者名など）。
  final String? label;

  /// ひとこと（あらすじの最初の一文など）。
  final String? blurb;

  /// 左下の札（「連載」「完結」「短編」など）。
  final String? badge;

  /// 右下の小さな情報（ポイント・話数など）。
  final String? meta;

  /// 読んだ割合（0〜1。無ければ出さない）。
  final double? progress;

  /// 押したとき。
  final VoidCallback onTap;

  /// 長押ししたとき。
  final VoidCallback? onLongPress;

  // 1〜3位の数字の色（金・銀・銅）
  static const _medals = [
    Color(0xFFFFD54F),
    Color(0xFFE0E0E0),
    Color(0xFFFFB47A),
  ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const onCard = Colors.white;
    final dim = onCard.withValues(alpha: 0.78);
    final rankValue = rank;
    final labelText = label;
    final blurbText = blurb;
    final badgeText = badge;
    final metaText = meta;
    final progressValue = progress;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      elevation: 1,
      shadowColor: Colors.black54,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Ink(
          decoration: BoxDecoration(
            gradient: NoveltyCardPalette.gradient(
              colorSeed,
              variant: colorVariant,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(
              NoveltySpace.m,
              NoveltySpace.m,
              NoveltySpace.m,
              NoveltySpace.s + 2,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // 順位と見出し
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    if (rankValue != null) ...[
                      Text(
                        '$rankValue',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: rankValue <= 3
                              ? _medals[rankValue - 1]
                              : onCard,
                          fontWeight: FontWeight.w900,
                          fontStyle: FontStyle.italic,
                          height: 1,
                        ),
                      ),
                      const SizedBox(width: NoveltySpace.s),
                    ],
                    if (labelText != null)
                      Flexible(child: NoveltyPill(labelText)),
                  ],
                ),
                const SizedBox(height: NoveltySpace.s),
                // 題名（サムネイルの太い見出しの代わり）
                Text(
                  title,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: onCard,
                    fontWeight: FontWeight.w800,
                    height: 1.3,
                  ),
                ),
                if (blurbText != null) ...[
                  const SizedBox(height: NoveltySpace.xs + 2),
                  Flexible(
                    child: Text(
                      blurbText,
                      overflow: TextOverflow.fade,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: dim,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
                const Spacer(),
                Row(
                  children: [
                    if (badgeText != null) NoveltyPill(badgeText),
                    const SizedBox(width: NoveltySpace.s),
                    if (metaText != null)
                      Expanded(
                        child: Text(
                          metaText,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: dim,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                  ],
                ),
                if (progressValue != null) ...[
                  const SizedBox(height: NoveltySpace.s),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: LinearProgressIndicator(
                      value: progressValue,
                      minHeight: 3,
                      color: onCard,
                      backgroundColor: onCard.withValues(alpha: 0.2),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
