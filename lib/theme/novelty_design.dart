/// アプリ全体の見た目の決まり（フォークで追加）。
///
/// ウェブの Tailwind のように「余白は 4 の倍数」「角の丸みは3段階」などの
/// 決まりを先に作り、画面ごとにばらばらな数字を書かないようにする。
/// - 余白: [NoveltySpace]（4・8・12・16・24）
/// - 角の丸み: [NoveltyRadius]（小 8・中 12・大 16）
/// - 本の表紙・作品カードの色: [NoveltyBookPalette]（作者やジャンルごとの和の色）
/// - テーマ: [noveltyTheme]（カード・メニュー・通知・入力欄などをまとめて整える）
library;

import 'package:flutter/material.dart';
import 'package:novelty/utils/font_family.dart';

/// 余白（4 の倍数）。
abstract final class NoveltySpace {
  /// 4。
  static const double xs = 4;

  /// 8。
  static const double s = 8;

  /// 12。
  static const double m = 12;

  /// 16。
  static const double l = 16;

  /// 24。
  static const double xl = 24;
}

/// 角の丸み。
abstract final class NoveltyRadius {
  /// 札・小さなボタン。
  static const double s = 8;

  /// メニュー・入力欄・通知。
  static const double m = 12;

  /// カード・シート。
  static const double l = 16;
}

/// 本の表紙の色（ローカル本棚の表紙・一覧の背表紙で使う）。
///
/// 新潮文庫が作家ごとに背の色を決めているのにならい、作者ごとに
/// 和の色を1つ割り当てる。ランダムな色相だと黄緑や赤紫のような
/// 落ち着かない色が出るので、あらかじめ選んだ12色から選ぶ。
abstract final class NoveltyBookPalette {
  static int _hash(String text) {
    // FNV-1a（同じ文字列なら毎回同じ値）
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  /// 選んだ12色（藍・臙脂・深緑・黄土・鼠・紫紺・焦茶・浅葱・柿・鶯・葡萄・青磁）。
  static const accents = [
    Color(0xFF2E4B71),
    Color(0xFF8E2E3B),
    Color(0xFF2F5D50),
    Color(0xFFA0722A),
    Color(0xFF5F6270),
    Color(0xFF4A3A6B),
    Color(0xFF6B4A32),
    Color(0xFF2B7180),
    Color(0xFFB4583A),
    Color(0xFF6E7034),
    Color(0xFF5E3448),
    Color(0xFF4F8277),
  ];

  /// 作者（[seed]）ごとの色。同じ作者なら毎回同じ色。
  static Color accent(String seed) =>
      accents[_hash(seed) % accents.length];

  /// 作者の色を保ちながら、作品名ごとに紙の濃さを変える。
  static Color paper(
    Color accent,
    Brightness brightness, {
    String title = '',
    bool cloth = false,
  }) {
    final variant = _hash(title) % 7;
    if (cloth) {
      return Color.lerp(
        const Color(0xFF171B1A),
        accent,
        0.38 + variant * 0.025,
      )!;
    }
    return brightness == Brightness.light
        ? Color.lerp(const Color(0xFFFBF4E6), accent, 0.05 + variant * 0.02)!
        : Color.lerp(const Color(0xFF191918), accent, 0.20 + variant * 0.03)!;
  }

  /// 一部の作品には、明暗テーマ共通の濃い布装丁を選ぶ。
  /// 題名が同じなら設定や表示順を変えても装丁を維持する。
  static bool isCloth(String title) =>
      title.isNotEmpty && (_hash(title) >> 6) % 3 == 0;

  /// 題名で決まる8種類の装丁模様。表示し直しても変わらない。
  static int motif(String title) => _hash(title) % 8;

  /// 表紙の題名の色（装丁の地色に対する明暗差を保つ）。
  static Color ink(
    Color accent,
    Brightness brightness, {
    bool cloth = false,
  }) {
    if (cloth) return const Color(0xFFF3E0B7);
    return brightness == Brightness.light
        ? Color.lerp(accent, const Color(0xFF201A17), 0.62)!
        : const Color(0xFFF5E9D6);
  }

  /// 帯の色。白文字が埋もれないよう、色の明るさを抑える。
  static Color band(Color accent, Brightness brightness) => Color.lerp(
    accent,
    const Color(0xFF171514),
    brightness == Brightness.light ? 0.26 : 0.32,
  )!;
}

/// カードの上に置く、半透明の小さな札（「短編」「ローカル」など）。
class NoveltyPill extends StatelessWidget {
  /// コンストラクタ。
  const NoveltyPill(this.text, {this.color, this.textColor, super.key});

  /// 文字。
  final String text;

  /// 地の色（無ければ白の半透明）。
  final Color? color;

  /// 文字の色（無ければ白）。
  final Color? textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: color ?? Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        text,
        maxLines: 1,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: textColor ?? Colors.white,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        ),
      ),
    );
  }
}

/// 聴く画面（再生中・続きを聴く）の色。
///
/// 聴くための画面は明るいテーマでも暗い舞台にする。
/// 主役の色は古い真鍮のような金色にそろえる。
abstract final class NoveltyStage {
  /// 舞台の地（ほぼ黒）。
  static const background = Color(0xFF111614);

  /// 舞台の上の札。
  static const surface = Color(0xFF202823);

  /// 札の上の、さらに一段明るい面。
  static const surfaceHigh = Color(0xFF2D3730);

  /// 主役の色（再生ボタン・進み具合）。
  static const accent = Color(0xFFE0BE82);

  /// 主役の色の上の文字。
  static const onAccent = Color(0xFF211A10);

  /// 文字（白より少し落とす）。
  static const text = Color(0xFFF4EDE0);

  /// 控えめな文字。
  static const textDim = Color(0xFFBAB5A9);

  /// 舞台用の暗いテーマ（[fontFamily] はアプリの文字）。
  static ThemeData theme({String? fontFamily}) => noveltyTheme(
    ColorScheme.fromSeed(
      seedColor: accent,
      brightness: Brightness.dark,
    ).copyWith(
      primary: accent,
      onPrimary: onAccent,
      surface: background,
      onSurface: text,
      onSurfaceVariant: textDim,
      surfaceContainerLow: surface,
      surfaceContainer: surface,
      surfaceContainerHigh: surfaceHigh,
    ),
    fontFamily: fontFamily,
  );

  /// 本の色を混ぜた、舞台の上のほうのにじみ。
  static Color glow(String colorSeed) =>
      Color.lerp(NoveltyBookPalette.accent(colorSeed), background, 0.62)!;

  /// 本の背後に光を置き、舞台の端は暗く保つ。
  static Gradient spotlight(String colorSeed) => RadialGradient(
    center: const Alignment(-0.10, -0.55),
    radius: 1.05,
    colors: [glow(colorSeed), surface, background],
    stops: const [0, 0.48, 1],
  );
}

/// 画面の中の見出し（「タグ」「最近読み終えた本」など）。
///
/// どの画面でも同じ大きさ・太さ・余白にそろえる。
class NoveltySectionTitle extends StatelessWidget {
  /// コンストラクタ。
  const NoveltySectionTitle(this.text, {this.trailing, super.key});

  /// 見出しの文字。
  final String text;

  /// 右端に置くもの（「すべて見る」など）。
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final trailingWidget = trailing;
    return Padding(
      padding: const EdgeInsets.only(bottom: NoveltySpace.s),
      child: Row(
        children: [
          Container(
            width: 3,
            height: 17,
            decoration: BoxDecoration(
              color: theme.colorScheme.primary,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: NoveltySpace.s),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.titleSmall?.copyWith(
                fontFamily: novelBodyFontFamily,
                fontSize: 18,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.3,
              ),
            ),
          ),
          ?trailingWidget,
        ],
      ),
    );
  }
}

/// 何も無いときの案内（絵・ひとこと・説明・次にすること）。
///
/// 「ありません」の一行だけだと、次に何をすればよいか分からないので、
/// できることをボタンで示す。
class NoveltyEmptyState extends StatelessWidget {
  /// コンストラクタ。
  const NoveltyEmptyState({
    required this.icon,
    required this.title,
    this.message,
    this.action,
    super.key,
  });

  /// 絵の代わりのアイコン。
  final IconData icon;

  /// ひとこと。
  final String title;

  /// 説明。
  final String? message;

  /// 次にすること（ボタン）。
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final messageText = message;
    final actionWidget = action;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(NoveltySpace.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 88,
              height: 88,
              decoration: BoxDecoration(
                color: scheme.primaryContainer.withValues(alpha: 0.6),
                shape: BoxShape.circle,
              ),
              child: Icon(icon, size: 40, color: scheme.primary),
            ),
            const SizedBox(height: NoveltySpace.l),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (messageText != null) ...[
              const SizedBox(height: NoveltySpace.s),
              Text(
                messageText,
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.6,
                ),
              ),
            ],
            if (actionWidget != null) ...[
              const SizedBox(height: NoveltySpace.xl),
              actionWidget,
            ],
          ],
        ),
      ),
    );
  }
}

/// 書斎の紙・インク・臙脂を共通の色にする。
///
/// 読書に集中できる低彩度の面と、状態が読める明暗差を両立させる。
ColorScheme noveltyEditorialScheme(Brightness brightness) {
  final light = brightness == Brightness.light;
  return ColorScheme.fromSeed(
    seedColor: const Color(0xFF794044),
    brightness: brightness,
  ).copyWith(
    primary: light ? const Color(0xFF793D42) : const Color(0xFFE5B4AD),
    onPrimary: light ? const Color(0xFFFFFAF1) : const Color(0xFF391719),
    primaryContainer:
        light ? const Color(0xFFEBD8D2) : const Color(0xFF523033),
    onPrimaryContainer:
        light ? const Color(0xFF4B2228) : const Color(0xFFF6DCD5),
    secondary: light ? const Color(0xFF506453) : const Color(0xFFB5C9AE),
    tertiary: light ? const Color(0xFF83602E) : const Color(0xFFDEC18D),
    tertiaryContainer:
        light ? const Color(0xFFECE0C6) : const Color(0xFF473B29),
    onTertiaryContainer:
        light ? const Color(0xFF493517) : const Color(0xFFEFE2C7),
    surface: light ? const Color(0xFFF9F5EC) : const Color(0xFF191B19),
    onSurface: light ? const Color(0xFF29251F) : const Color(0xFFF3EBDD),
    onSurfaceVariant:
        light ? const Color(0xFF655D52) : const Color(0xFFC5BCAE),
    surfaceContainerLowest:
        light ? const Color(0xFFFFFCF5) : const Color(0xFF131513),
    surfaceContainerLow:
        light ? const Color(0xFFF3EEE3) : const Color(0xFF202320),
    surfaceContainer:
        light ? const Color(0xFFECE6DA) : const Color(0xFF292C28),
    surfaceContainerHigh:
        light ? const Color(0xFFE8E0D2) : const Color(0xFF333630),
    surfaceContainerHighest:
        light ? const Color(0xFFE0D8C9) : const Color(0xFF3D413A),
    outline: light ? const Color(0xFF87786A) : const Color(0xFF948E81),
    outlineVariant:
        light ? const Color(0xFFD7CDBE) : const Color(0xFF464B44),
  );
}

/// アプリのテーマ（明るい・暗いの両方で使う）。
ThemeData noveltyTheme(ColorScheme scheme, {String? fontFamily}) {
  const medium = BorderRadius.all(Radius.circular(NoveltyRadius.m));
  const large = BorderRadius.all(Radius.circular(NoveltyRadius.l));
  return ThemeData(
    colorScheme: scheme,
    fontFamily: fontFamily,
    scaffoldBackgroundColor: scheme.surface,
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      titleTextStyle: TextStyle(
        fontFamily: novelBodyFontFamily,
        fontSize: 22,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.25,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: large,
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.60)),
      ),
    ),
    listTileTheme: const ListTileThemeData(
      shape: RoundedRectangleBorder(borderRadius: medium),
    ),
    popupMenuTheme: PopupMenuThemeData(
      shape: const RoundedRectangleBorder(borderRadius: medium),
      color: scheme.surfaceContainerHigh,
      elevation: 3,
    ),
    menuTheme: const MenuThemeData(
      style: MenuStyle(
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: medium),
        ),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      shape: const RoundedRectangleBorder(borderRadius: medium),
      backgroundColor: scheme.inverseSurface,
      insetPadding: const EdgeInsets.fromLTRB(
        NoveltySpace.l,
        0,
        NoveltySpace.l,
        NoveltySpace.m,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: scheme.surfaceContainerLow,
      border: const OutlineInputBorder(
        borderRadius: medium,
        borderSide: BorderSide.none,
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: medium,
        borderSide: BorderSide(color: scheme.outlineVariant),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: medium,
        borderSide: BorderSide(color: scheme.primary, width: 1.5),
      ),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      showDragHandle: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(NoveltyRadius.l + 8),
        ),
      ),
    ),
    dialogTheme: const DialogThemeData(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(NoveltyRadius.l + 8)),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: scheme.surfaceContainer,
      indicatorColor: scheme.primaryContainer,
      labelTextStyle: WidgetStatePropertyAll(
        TextStyle(
          fontFamily: fontFamily,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
    tabBarTheme: TabBarThemeData(
      dividerColor: scheme.outlineVariant.withValues(alpha: 0.65),
      indicatorSize: TabBarIndicatorSize.label,
      indicatorColor: scheme.primary,
      labelColor: scheme.primary,
      unselectedLabelColor: scheme.onSurfaceVariant,
      labelStyle: TextStyle(
        fontFamily: fontFamily,
        fontWeight: FontWeight.w700,
      ),
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        visualDensity: VisualDensity.compact,
        side: WidgetStatePropertyAll(
          BorderSide(color: scheme.outlineVariant),
        ),
      ),
    ),
  );
}
