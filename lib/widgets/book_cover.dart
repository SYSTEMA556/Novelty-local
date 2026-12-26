/// 本の表紙（フォークで追加）。
///
/// ローカルの小説には表紙の絵が無い。そこで文庫本の表紙を手本に、
/// 次のもので「顔」を作る。
/// - 作者ごとの和の色と、作品名から決まる固有の装丁模様（[NoveltyBookPalette]）
/// - 明朝体の縦書きの題名と作者名
/// - 下の帯：読み具合・評価・文字数と読み終えるまでの目安
///
/// 表紙全体の縦横比は文庫本（105×148mm）に合わせる。
/// 本人が選んだ絵（[CustomCovers]）があれば、描いた表紙の代わりに出す。
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/font_family.dart';
import 'package:novelty/widgets/cover_title_size.dart';
import 'package:novelty/widgets/motion.dart';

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

/// 本人が選んだ絵。無い・開けないときは [fallback] を出す。
class _ChosenCover extends StatelessWidget {
  const _ChosenCover({required this.coverKey, required this.fallback});

  final String? coverKey;
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    if (coverKey == null) return fallback;
    return ValueListenableBuilder<Map<String, File>>(
      valueListenable: CustomCovers.files,
      builder: (context, _, _) {
        final file = CustomCovers.of(coverKey);
        if (file == null) return fallback;
        return LayoutBuilder(
          builder: (context, constraints) {
            final ratio = MediaQuery.devicePixelRatioOf(context);
            return Image.file(
              file,
              fit: BoxFit.cover,
              // 題名は上のほうにあることが多いので、はみ出す分は下を切る
              alignment: Alignment.topCenter,
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              // 並べても重くならないよう、出す大きさで読み込む
              cacheWidth: math.max(1, (constraints.maxWidth * ratio).round()),
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => fallback,
            );
          },
        );
      },
    );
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
    this.coverKey,
    this.dense = false,
    this.caption,
    super.key,
  });

  /// 帯に入れる作品名など。渡すと、帯は文の長さだけ下へ伸びる
  /// （表紙の絵の大きさは変わらない）。[status] などは出さない。
  final BookCaption? caption;

  /// 本人が選んだ絵を引く鍵（[CustomCovers]）。null なら描いた表紙だけ。
  final String? coverKey;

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
    final cloth = NoveltyBookPalette.isCloth(title);
    final paper = NoveltyBookPalette.paper(
      accent,
      brightness,
      title: title,
      cloth: cloth,
    );
    final ink = NoveltyBookPalette.ink(accent, brightness, cloth: cloth);
    final band = NoveltyBookPalette.band(accent, brightness);
    final authorText = author;
    final statusText = status;
    final ratingValue = rating;
    final detailsText = details;
    final progressValue = progress;
    final rankValue = rank;
    final spine = Color.lerp(paper, Colors.black, 0.22)!;
    // 暗い紙を強く光らせると、ビニールのように見える
    final shine = cloth || brightness == Brightness.dark ? 0.05 : 0.20;
    final highlight = Color.lerp(paper, Colors.white, shine)!;
    final edge = Color.lerp(paper, Colors.black, 0.08)!;
    final captionValue = caption;

    Widget coverFace({required bool compact}) => _ChosenCover(
      coverKey: coverKey,
      fallback: _CoverFace(
        title: title,
        // 帯に作者を出すときは、表紙に重ねて書かない
        author: captionValue == null || !captionValue.showBand
            ? authorText
            : captionValue.mark,
        ink: ink,
        accent: cloth
            ? ink
            : brightness == Brightness.dark
            ? Color.lerp(accent, ink, 0.40)!
            : accent,
        band: band,
        rank: rankValue,
        dense: compact,
        fitTitle: captionValue != null,
      ),
    );

    void tap() {
      BookOpening.remember(context, this);
      onTap();
    }

    final cover = PressScale(
      builder: (onHighlight) => Semantics(
        button: true,
        label: [
          title,
          ?authorText,
          ?statusText,
          if (ratingValue != null) '評価$ratingValue',
          if (rankValue != null) 'おすすめ順位$rankValue',
          ?detailsText,
          ...?captionValue?.spoken,
          if (progressValue != null) '進捗${(progressValue * 100).round()}%',
        ].join('、'),
        onTap: tap,
        onLongPress: onLongPress,
        excludeSemantics: true,
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(4),
            boxShadow: [
              // 長い本ほど、紙の重なりを厚く見せる（外側から描く）
              for (var i = captionValue?.thickness ?? 0; i > 0; i--) ...[
                BoxShadow(
                  color: Color.lerp(
                    _pageColor(brightness),
                    Colors.black,
                    0.35,
                  )!,
                  offset: Offset(i * 2, i * 2),
                ),
                BoxShadow(
                  color: _pageColor(brightness),
                  offset: Offset(i * 2 - 0.7, i * 2 - 0.7),
                ),
              ],
              BoxShadow(
                color: Colors.black.withValues(
                  alpha: brightness == Brightness.light ? 0.18 : 0.42,
                ),
                blurRadius: 11,
                offset: const Offset(1, 4),
              ),
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.16),
                blurRadius: 2,
                offset: const Offset(1, 1),
              ),
            ],
          ),
          child: Material(
            color: paper,
            clipBehavior: Clip.antiAlias,
            borderRadius: BorderRadius.circular(4),
            child: InkWell(
              onTap: tap,
              onLongPress: onLongPress,
              onHighlightChanged: onHighlight,
              child: Ink(
                // 左端を少し暗くして、本の「のど」に見せる
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [spine, paper, highlight, paper, edge],
                    stops: const [0, 0.055, 0.16, 0.94, 1],
                  ),
                ),
                child: captionValue != null
                    ? _CaptionedCover(
                        face: coverFace(compact: false),
                        band: band,
                        title: title,
                        author: authorText,
                        caption: captionValue,
                        progress: progressValue,
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          final width = constraints.maxWidth;
                          final compact = dense || width < 88;
                          final hasDetails = statusText != null ||
                              ratingValue != null || detailsText != null;
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Expanded(
                                child: coverFace(compact: compact),
                              ),
                              // 作品情報は幅が取れる表紙だけ。全情報は支援機能から読める。
                              ColoredBox(
                                color: band,
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    SizedBox(
                                      height: 2.5,
                                      child: progressValue == null
                                          ? const ColoredBox(
                                              color: Color(0x38FFFFFF),
                                            )
                                          : LinearProgressIndicator(
                                              value: progressValue.clamp(0, 1),
                                              color: const Color(0xFFF0D5A1),
                                              backgroundColor:
                                                  const Color(0x33000000),
                                            ),
                                    ),
                                    // 選んだ絵では題名が読めないことがあるので、帯に出す
                                    ValueListenableBuilder(
                                      valueListenable: CustomCovers.files,
                                      builder: (context, _, _) {
                                        final chosen =
                                            CustomCovers.of(coverKey) != null;
                                        if (compact ||
                                            !(hasDetails || chosen)) {
                                          return SizedBox(
                                            height: width < 60 ? 5 : 8,
                                          );
                                        }
                                        return Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            8,
                                            5,
                                            8,
                                            6,
                                          ),
                                          child: _BandText(
                                            title: chosen ? title : null,
                                            status: statusText,
                                            rating: ratingValue,
                                            details: detailsText,
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ),
          ),
        ),
      ),
    );
    return captionValue == null
        ? AspectRatio(aspectRatio: bookCoverAspectRatio, child: cover)
        : cover;
  }
}

/// 小口（本文の紙）の色。
Color _pageColor(Brightness brightness) => brightness == Brightness.light
    ? const Color(0xFFF7F0DF)
    : const Color(0xFFB9B09C);

/// 帯に作品名・作者と並べるもの。
@immutable
class BookCaption {
  /// コンストラクタ。
  const BookCaption({
    this.note,
    this.mark,
    this.thickness = 0,
    this.showBand = true,
    this.spoken = const [],
  });

  /// 作者の右に置く、短いひとこと（「約20分」「2位」など）。
  final String? note;

  /// 表紙の左下に小さく入れる印（「旧字」など）。
  final String? mark;

  /// 本の厚み（0〜3）。
  final int thickness;

  /// 帯を付けるか。付けなければ、絵だけの表紙にする。
  final bool showBand;

  /// 読み上げの支援機能に伝える、くわしい情報。
  final List<String> spoken;
}

/// 絵の下に、中身の長さだけ伸びる帯を付けた表紙。
///
/// 横に並ぶ表紙と高さをそろえられるよう、余った分は帯が埋める。
class _CaptionedCover extends StatelessWidget {
  const _CaptionedCover({
    required this.face,
    required this.band,
    required this.title,
    required this.author,
    required this.caption,
    this.progress,
  });

  /// 読んだ割合（0〜1。未読なら null）。
  final double? progress;

  final Widget face;
  final Color band;
  final String title;
  final String? author;
  final BookCaption caption;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dim = Colors.white.withValues(alpha: 0.82);
    final small = theme.textTheme.labelSmall?.copyWith(color: dim, height: 1.4);
    final noteText = caption.note;
    final progressValue = progress;
    final read = progressValue == null
        ? null
        : LinearProgressIndicator(
            minHeight: 3,
            value: progressValue.clamp(0, 1),
            color: const Color(0xFFF0D5A1),
            backgroundColor: const Color(0x55000000),
          );
    if (!caption.showBand) {
      return AspectRatio(
        aspectRatio: bookCoverAspectRatio,
        child: read == null
            ? face
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: face),
                  read,
                ],
              ),
      );
    }
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.5,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 帯の分を引いた、これまでの表紙の絵と同じ比率
          AspectRatio(aspectRatio: 0.86, child: face),
          ?read,
          Expanded(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: band,
                border: const Border(
                  top: BorderSide(color: Color(0x38FFFFFF), width: 2.5),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    ValueListenableBuilder(
                      valueListenable: CoverTitleSize.current,
                      builder: (context, size, _) => Text(
                        title,
                        maxLines: size.scale > 1 ? 3 : 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelLarge
                            ?.copyWith(
                              color: Colors.white,
                              fontFamily: novelBodyFontFamily,
                              fontWeight: FontWeight.w700,
                              height: 1.3,
                            )
                            .apply(fontSizeFactor: size.scale),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            author ?? '',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: small,
                          ),
                        ),
                        if (noteText != null) ...[
                          const SizedBox(width: 4),
                          Text(
                            noteText,
                            maxLines: 1,
                            style: small?.copyWith(
                              color: const Color(0xFFF6DA9F),
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 右に題名、左に作者と作品固有の装丁を置く。
/// 幅を基準に縮めるため、6列の本棚や正方形の設定でも破綻しない。
class _CoverFace extends StatelessWidget {
  const _CoverFace({
    required this.title,
    required this.author,
    required this.ink,
    required this.accent,
    required this.band,
    required this.rank,
    required this.dense,
    this.fitTitle = false,
  });

  /// 題名が入りきらないとき、文字を少し小さくして収めるか。
  final bool fitTitle;

  final String title;
  final String? author;
  final Color ink;
  final Color accent;
  final Color band;
  final int? rank;
  final bool dense;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: CoverTitleSize.current,
    builder: (context, size, _) => _build(size.scale),
  );

  Widget _build(double scale) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final height = constraints.maxHeight;
        final inset = (width * 0.075).clamp(3.0, 17.0);
        final contentWidth = math.max(0, width - inset * 2);
        final columns = width < 64 ? 1 : 2;
        // 大きくしても、左下の作者には重ねない
        final titleWidth =
            contentWidth *
            (0.62 * scale).clamp(0.62, author == null ? 0.88 : 0.68);
        final roomy = math.min(
          (dense ? 14.0 : 26.0) * scale,
          math.min(
            (titleWidth - (columns - 1) * 2) / columns / 1.08,
            (height - inset * 2) / 1.08,
          ),
        ).clamp(5.0, 39.0);
        // 題名が全部入る行数に合わせて縮める（元の7割まで。大きくしたいと
        // 選んだ人には、入りきることより読みやすさを優先して8割まで）
        // 4文字までの短い題名は、1文字だけ隣の列へ送らず1列に収める
        final letters = title.characters.length;
        final short = letters <= 4;
        final least = short
            ? 0.6
            : scale > 1
            ? 0.8
            : 0.7;
        final rows = short ? letters : (letters / columns).ceil();
        final titleSize = fitTitle && rows > 0
            ? ((height - inset * 2) / rows / 1.09).clamp(roomy * least, roomy)
            : roomy;
        final authorSize = (contentWidth * 0.15).clamp(7.0, 12.0);
        final authorText = author;
        return Stack(
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _CoverOrnament(
                  ink: ink,
                  accent: accent,
                  motif: NoveltyBookPalette.motif(title),
                ),
              ),
            ),
            Positioned(
              top: inset,
              right: inset,
              bottom: inset,
              width: titleWidth,
              child: Align(
                alignment: Alignment.topRight,
                child: VerticalText(
                  title,
                  maxColumns: columns,
                  columnGap: 2,
                  style: TextStyle(
                    fontFamily: novelBodyFontFamily,
                    fontSize: titleSize,
                    color: ink,
                  ),
                ),
              ),
            ),
            if (authorText != null && width >= 42 && height >= 34)
              Positioned(
                left: inset,
                bottom: inset,
                height: height * 0.44,
                width: contentWidth * 0.32,
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: VerticalText(
                    authorText,
                    style: TextStyle(
                      fontFamily: novelBodyFontFamily,
                      fontSize: authorSize,
                      color: ink,
                    ),
                  ),
                ),
              ),
            if (rank != null && width >= 88 && height >= 80)
              Positioned(
                top: inset,
                left: inset,
                child: _RankMark(rank!, color: band),
              ),
          ],
        );
      },
    );
  }
}

/// 装丁用の抽象画。作者の色と作品固有の構図で見分けられるようにする。
/// 描画は1枚につき数本の線だけで、画像資産や通信を必要としない。
class _CoverOrnament extends CustomPainter {
  const _CoverOrnament({
    required this.ink,
    required this.accent,
    required this.motif,
  });

  final Color ink;
  final Color accent;
  final int motif;

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    if (w <= 0 || h <= 0) return;

    final fine = Paint()
      ..color = ink.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.65;
    final mark = Paint()
      ..color = accent.withValues(alpha: 0.82)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.9
      ..strokeCap = StrokeCap.round;
    final pale = Paint()..color = accent.withValues(alpha: 0.24);

    final margin = w * 0.045;
    canvas
      ..drawRect(
        Rect.fromLTRB(margin, margin, w - margin, h - margin),
        fine,
      )
      // 細い綴じ目と、題名を邪魔しない左側の図案。
      ..drawLine(Offset(w * 0.028, 0), Offset(w * 0.028, h), fine);
    // 大判では二重の罫線、小さな表紙では1本に抑える。
    if (w >= 88 && h >= 72) {
      final inner = margin + 2.5;
      canvas.drawRect(Rect.fromLTRB(inner, inner, w - inner, h - inner), fine);
    }
    final area = Rect.fromLTWH(w * 0.09, h * 0.10, w * 0.30, h * 0.41);
    if (area.width < 10 || area.height < 10) return;
    canvas
      ..save()
      ..clipRect(area);
    final center = area.center;
    final unit = math.min(area.width, area.height);
    switch (motif) {
      case 0:
        // 月と水平線。
        canvas
          ..drawCircle(center, unit * 0.34, pale)
          ..drawCircle(center, unit * 0.34, mark);
        for (var i = 0; i < 4; i++) {
          final y = center.dy + unit * (0.15 + i * 0.12);
          canvas.drawLine(
            Offset(area.left + unit * 0.08, y),
            Offset(area.right - unit * 0.08, y),
            fine,
          );
        }
      case 1:
        // 山の稜線。
        final ridge = Path()
          ..moveTo(area.left, area.bottom)
          ..lineTo(area.left, center.dy + unit * 0.2)
          ..lineTo(center.dx - unit * 0.14, center.dy - unit * 0.3)
          ..lineTo(center.dx + unit * 0.08, center.dy + unit * 0.02)
          ..lineTo(area.right, center.dy - unit * 0.18)
          ..lineTo(area.right, area.bottom)
          ..close();
        canvas
          ..drawPath(ridge, pale)
          ..drawPath(ridge, mark);
      case 2:
        // 水紋。
        for (var i = 0; i < 5; i++) {
          final y = area.top + area.height * (0.15 + i * 0.17);
          final wave = Path()
            ..moveTo(area.left, y)
            ..quadraticBezierTo(center.dx, y - unit * 0.36, area.right, y);
          canvas.drawPath(wave, i.isEven ? mark : fine);
        }
      case 3:
        // 幾何学の木版模様。
        for (var i = 0; i < 3; i++) {
          final y = center.dy + unit * (i - 1) * 0.46;
          final diamond = Path()
            ..moveTo(center.dx, y - unit * 0.34)
            ..lineTo(center.dx + unit * 0.34, y)
            ..lineTo(center.dx, y + unit * 0.34)
            ..lineTo(center.dx - unit * 0.34, y)
            ..close();
          canvas
            ..drawPath(diamond, i == 1 ? pale : fine)
            ..drawPath(diamond, mark);
        }
      case 4:
        // 木漏れ日：幹から伸びる枝と小さな葉。
        final stem = Path()
          ..moveTo(center.dx, area.bottom)
          ..quadraticBezierTo(
            center.dx - unit * 0.18, center.dy, center.dx, area.top,
          );
        canvas.drawPath(stem, mark);
        for (var i = 0; i < 4; i++) {
          // 葉先は付け根より unit * 0.43 上。一番上の葉先が切れない高さから並べる
          final highest = unit * 0.47;
          final fromTop =
              highest + (area.height * 0.8 - highest) * i / 3;
          final y = area.top + fromTop;
          // 付け根は、しなった枝の上に置く
          final t = 1 - fromTop / area.height;
          final x = center.dx - unit * 0.36 * t * (1 - t);
          final sign = i.isEven ? -1 : 1;
          final leaf = Path()
            ..moveTo(x, y)
            ..quadraticBezierTo(
              x + sign * unit * 0.45,
              y - unit * 0.30,
              x + sign * unit * 0.36,
              y - unit * 0.43,
            )
            ..quadraticBezierTo(
              x + sign * unit * 0.07,
              y - unit * 0.35,
              x,
              y,
            );
          canvas
            ..drawPath(leaf, pale)
            ..drawPath(leaf, mark);
        }
      case 5:
        // 夜の窓：連なるアーチと月。
        for (var i = 0; i < 3; i++) {
          final shift = i * unit * 0.14;
          final window = Path()
            ..moveTo(area.left + shift, area.bottom)
            ..lineTo(area.left + shift, center.dy)
            ..quadraticBezierTo(
              center.dx, area.top + shift,
              area.right - shift, center.dy,
            )
            ..lineTo(area.right - shift, area.bottom);
          canvas.drawPath(window, i == 0 ? mark : fine);
        }
        canvas.drawCircle(
          Offset(center.dx, center.dy + unit * 0.12), unit * 0.11, pale,
        );
      case 6:
        // 星座：小さな星を結んだ原図。
        final stars = [
          Offset(center.dx - unit * 0.29, area.top + unit * 0.24),
          Offset(center.dx + unit * 0.22, center.dy - unit * 0.24),
          Offset(center.dx - unit * 0.18, center.dy + unit * 0.14),
          Offset(center.dx + unit * 0.28, area.bottom - unit * 0.24),
        ];
        final constellation = Path()
          ..moveTo(stars.first.dx, stars.first.dy);
        for (final star in stars.skip(1)) {
          constellation.lineTo(star.dx, star.dy);
        }
        canvas.drawPath(constellation, fine);
        for (final star in stars) {
          canvas
            ..drawCircle(star, unit * 0.055, pale)
            ..drawCircle(star, unit * 0.055, mark);
        }
      case 7:
        // 重なる扇：和紙に押した版画のような円弧。
        for (var i = 0; i < 5; i++) {
          final radius = unit * (0.12 + i * 0.085);
          final arc = Rect.fromCircle(
            center: Offset(center.dx, center.dy + unit * 0.24),
            radius: radius,
          );
          canvas.drawArc(arc, math.pi, math.pi, false, i.isEven ? mark : fine);
        }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CoverOrnament oldDelegate) =>
      oldDelegate.ink != ink ||
      oldDelegate.accent != accent ||
      oldDelegate.motif != motif;
}

class _BandText extends StatelessWidget {
  const _BandText({this.title, this.status, this.rating, this.details});

  final String? title;

  final String? status;
  final int? rating;
  final String? details;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const onBand = Colors.white;
    final dim = onBand.withValues(alpha: 0.78);
    final titleText = title;
    final statusText = status;
    final ratingValue = rating;
    final detailsText = details;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (titleText != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 2),
            child: Text(
              titleText,
              textScaler: TextScaler.noScaling,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelLarge?.copyWith(
                color: onBand,
                fontFamily: novelBodyFontFamily,
                fontWeight: FontWeight.w700,
                height: 1.25,
              ),
            ),
          ),
        if (statusText != null || ratingValue != null)
          Row(
            children: [
              if (statusText != null)
                Expanded(
                  child: Text(
                    statusText,
                    textScaler: TextScaler.noScaling,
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
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '★' * ratingValue,
                      textScaler: TextScaler.noScaling,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: const Color(0xFFF6DA9F),
                        letterSpacing: -0.5,
                        height: 1.2,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        if (detailsText != null)
          Text(
            detailsText,
            textScaler: TextScaler.noScaling,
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
        textScaler: TextScaler.noScaling,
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
    this.coverKey,
    this.size = 1,
    super.key,
  });

  /// 本人が選んだ絵を引く鍵（[CustomCovers]）。
  final String? coverKey;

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
    final cloth = NoveltyBookPalette.isCloth(title);
    final paper = NoveltyBookPalette.paper(
      accent,
      brightness,
      title: title,
      cloth: cloth,
    );
    final ink = NoveltyBookPalette.ink(accent, brightness, cloth: cloth);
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
                child: _ChosenCover(
                  coverKey: coverKey,
                  fallback: Center(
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
