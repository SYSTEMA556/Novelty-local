/// 本の表紙（フォークで追加）。
///
/// ローカルの小説には表紙の絵が無い。そこで文庫本の表紙を手本に、
/// 次のもので「顔」を作る。
/// - 作者ごとの和の色をうすく混ぜた紙（[NoveltyBookPalette]）
/// - 明朝体の縦書きの題名と作者名
/// - 下の帯：読み具合・評価・文字数と読み終えるまでの目安
///
/// 表紙全体の縦横比は文庫本（105×148mm）に合わせる。
library;

import 'package:flutter/material.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/font_family.dart';

/// 文庫本の縦横比（幅 ÷ 高さ）。
const double bookCoverAspectRatio = 105 / 148;

/// 縦書きで横に倒す文字（長音・括弧・ダッシュなど）。
const _rotated = {
  'ー', '－', '―', '—', '‐', '-', '…', '‥', '〜', '～', '~', '=', '＝',
  '(', ')', '（', '）', '「', '」', '『', '』', '[', ']', '【', '】',
  '〈', '〉', '《', '》', '<', '>', '＜', '＞', '｛', '｝', '{', '}',
};

/// 縦書きで右上に寄せる文字（句読点）。
const _corner = {'、', '。', '，', '．', ',', '.'};

/// 縦書きの小さな文字列。
///
/// Flutter の Text は縦書きができないので、1文字ずつ縦に積む。
/// 入りきらないときは [maxColumns] 列まで右から左へ折り返し、
/// それでも余る分は「…」で切る。
class VerticalText extends StatelessWidget {
  /// コンストラクタ。
  const VerticalText(
    this.text, {
    required this.style,
    this.maxColumns = 1,
    this.columnGap = 4,
    super.key,
  });

  /// 文字。
  final String text;

  /// 文字の見た目（fontSize は必ず指定する）。
  final TextStyle style;

  /// 最大の列数。
  final int maxColumns;

  /// 列と列のすき間。
  final double columnGap;

  @override
  Widget build(BuildContext context) {
    final size = style.fontSize ?? 14;
    final cell = size * 1.08;
    return LayoutBuilder(
      builder: (context, constraints) {
        final chars = text.characters.toList();
        final perColumn = constraints.maxHeight.isFinite
            ? (constraints.maxHeight / cell).floor().clamp(1, 999)
            : chars.length;
        final capacity = perColumn * maxColumns;
        if (chars.length > capacity) {
          chars
            ..removeRange(capacity - 1, chars.length)
            ..add('…');
        }
        final columns = <List<String>>[
          for (var i = 0; i < chars.length; i += perColumn)
            chars.sublist(i, (i + perColumn).clamp(0, chars.length)),
        ];
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          textDirection: TextDirection.rtl,
          children: [
            for (final (i, column) in columns.indexed) ...[
              if (i > 0) SizedBox(width: columnGap),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final char in column)
                    SizedBox(
                      width: cell,
                      height: cell,
                      child: _VerticalChar(char, style: style, size: size),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

class _VerticalChar extends StatelessWidget {
  const _VerticalChar(this.char, {required this.style, required this.size});

  final String char;
  final TextStyle style;
  final double size;

  @override
  Widget build(BuildContext context) {
    final text = Text(
      char,
      textAlign: TextAlign.center,
      // 表紙の文字は絵の一部。端末の文字を大きくしても、マスからはみ出さない
      textScaler: TextScaler.noScaling,
      style: style.copyWith(height: 1),
    );
    if (_rotated.contains(char)) {
      return Center(child: RotatedBox(quarterTurns: 1, child: text));
    }
    if (_corner.contains(char)) {
      return Transform.translate(
        offset: Offset(size * 0.32, -size * 0.32),
        child: Center(child: text),
      );
    }
    return Center(child: text);
  }
}

/// 本の表紙。
class BookCover extends StatelessWidget {
  /// コンストラクタ。
  const BookCover({
    required this.title,
    required this.colorSeed,
    required this.onTap,
    this.author,
    this.status,
    this.rating,
    this.details,
    this.progress,
    this.rank,
    this.onLongPress,
    this.dense = false,
    super.key,
  });

  /// 小さく並べるとき（横に流れる列・続きを聴くの札）。
  /// 文字を小さくし、帯は色と進み具合だけにする。
  final bool dense;

  /// 題名。
  final String title;

  /// 色を決める文字列（作者）。
  final String colorSeed;

  /// 作者名。
  final String? author;

  /// 帯の左上の状態（「読みかけ」「読了」など。未読なら null）。
  final String? status;

  /// 評価（1〜5）。
  final int? rating;

  /// 帯の下の段（文字数・読み終えるまでの目安など）。
  final String? details;

  /// 読んだ割合（0〜1。未読なら null）。
  final double? progress;

  /// 順位（おすすめ順のときだけ）。
  final int? rank;

  /// 押したとき。
  final VoidCallback onTap;

  /// 長押ししたとき。
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final brightness = theme.brightness;
    final accent = NoveltyBookPalette.accent(colorSeed);
    final paper = NoveltyBookPalette.paper(accent, brightness);
    final ink = NoveltyBookPalette.ink(accent, brightness);
    final band = NoveltyBookPalette.band(accent, brightness);
    final authorText = author;
    final statusText = status;
    final ratingValue = rating;
    final detailsText = details;
    final progressValue = progress;
    final rankValue = rank;
    final spine = Color.lerp(paper, Colors.black, 0.08)!;

    return AspectRatio(
      aspectRatio: bookCoverAspectRatio,
      child: Semantics(
        button: true,
        label: [
          title,
          ?authorText,
          ?statusText,
          if (ratingValue != null) '評価$ratingValue',
          ?detailsText,
        ].join('、'),
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(NoveltyRadius.s - 4),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: brightness == Brightness.light ? 0.16 : 0.4,
                ),
                blurRadius: 12,
                offset: const Offset(0, 5),
              ),
            ],
          ),
          child: Material(
            color: paper,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(NoveltyRadius.s - 4),
            child: InkWell(
              onTap: onTap,
              onLongPress: onLongPress,
              child: Ink(
                // 左端を少し暗くして、本の「のど」に見せる
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [spine, paper, paper],
                    stops: const [0, 0.05, 1],
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Padding(
                        padding: dense
                            ? const EdgeInsets.fromLTRB(6, 8, 6, 6)
                            : const EdgeInsets.fromLTRB(10, 12, 10, 8),
                        child: Stack(
                          children: [
                            // 題名（右上から縦書き）
                            Align(
                              alignment: Alignment.topRight,
                              child: VerticalText(
                                title,
                                maxColumns: 2,
                                columnGap: 2,
                                style: TextStyle(
                                  fontFamily: novelBodyFontFamily,
                                  fontSize: dense ? 13 : 17,
                                  color: ink,
                                ),
                              ),
                            ),
                            // 作者名（左下に小さく縦書き）
                            if (authorText != null)
                              Align(
                                alignment: Alignment.bottomLeft,
                                child: FractionallySizedBox(
                                  heightFactor: 0.62,
                                  alignment: Alignment.bottomLeft,
                                  child: Align(
                                    alignment: Alignment.bottomLeft,
                                    child: VerticalText(
                                      authorText,
                                      style: TextStyle(
                                        fontFamily: novelBodyFontFamily,
                                        fontSize: dense ? 9 : 11,
                                        color: ink.withValues(alpha: 0.72),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            if (rankValue != null)
                              Align(
                                alignment: Alignment.topLeft,
                                child: _RankMark(rankValue, color: band),
                              ),
                          ],
                        ),
                      ),
                    ),
                    // 帯
                    ColoredBox(
                      color: band,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(
                            height: 3,
                            child: progressValue == null
                                ? null
                                : LinearProgressIndicator(
                                    value: progressValue,
                                    color: Colors.white.withValues(alpha: 0.9),
                                    backgroundColor: Colors.black.withValues(
                                      alpha: 0.18,
                                    ),
                                  ),
                          ),
                          if (dense)
                            const SizedBox(height: 9)
                          else
                            Padding(
                              padding: const EdgeInsets.fromLTRB(8, 5, 8, 7),
                              child: _BandText(
                                status: statusText,
                                rating: ratingValue,
                                details: detailsText,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _BandText extends StatelessWidget {
  const _BandText({this.status, this.rating, this.details});

  final String? status;
  final int? rating;
  final String? details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const onBand = Colors.white;
    final dim = onBand.withValues(alpha: 0.78);
    final statusText = status;
    final ratingValue = rating;
    final detailsText = details;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (statusText != null || ratingValue != null)
          Row(
            children: [
              if (statusText != null)
                Expanded(
                  child: Text(
                    statusText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: onBand,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                    ),
                  ),
                )
              else
                const Spacer(),
              if (ratingValue != null)
                Text(
                  '★' * ratingValue,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: const Color(0xFFFFD37A),
                    letterSpacing: -0.5,
                    height: 1.2,
                  ),
                ),
            ],
          ),
        if (detailsText != null)
          Text(
            detailsText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: dim,
              height: 1.3,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
      ],
    );
  }
}

class _RankMark extends StatelessWidget {
  const _RankMark(this.rank, {required this.color});

  final int rank;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      child: Text(
        '$rank',
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: Colors.white,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

/// 一覧の左に置く、小さな背表紙（題名の1文字目を明朝で）。
class BookSpine extends StatelessWidget {
  /// コンストラクタ。
  const BookSpine({
    required this.title,
    required this.colorSeed,
    this.progress,
    this.size = 1,
    super.key,
  });

  /// 題名。
  final String title;

  /// 色を決める文字列（作者）。
  final String colorSeed;

  /// 読んだ割合（未読なら null）。
  final double? progress;

  /// 大きさの倍率（1 で幅 38・高さ 52）。
  final double size;

  @override
  Widget build(BuildContext context) {
    final brightness = Theme.of(context).brightness;
    final accent = NoveltyBookPalette.accent(colorSeed);
    final paper = NoveltyBookPalette.paper(accent, brightness);
    final ink = NoveltyBookPalette.ink(accent, brightness);
    final band = NoveltyBookPalette.band(accent, brightness);
    final first = title.characters.isEmpty ? '' : title.characters.first;
    final progressValue = progress;
    return SizedBox(
      width: 38 * size,
      height: 52 * size,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(4),
        child: ColoredBox(
          color: paper,
          child: Column(
            children: [
              Expanded(
                child: Center(
                  child: Text(
                    first,
                    textScaler: TextScaler.noScaling,
                    style: TextStyle(
                      fontFamily: novelBodyFontFamily,
                      fontSize: 18 * size,
                      color: ink,
                      height: 1,
                    ),
                  ),
                ),
              ),
              Container(
                height: 9 * size,
                color: band,
                alignment: Alignment.centerLeft,
                child: progressValue == null
                    ? null
                    : FractionallySizedBox(
                        widthFactor: progressValue.clamp(0, 1),
                        heightFactor: 0.34,
                        child: const ColoredBox(color: Colors.white70),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
