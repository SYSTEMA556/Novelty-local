/// アプリ全体の見た目の決まり（フォークで追加）。
///
/// ウェブの Tailwind のように「余白は 4 の倍数」「角の丸みは3段階」などの
/// 決まりを先に作り、画面ごとにばらばらな数字を書かないようにする。
/// - 余白: [NoveltySpace]（4・8・12・16・24）
/// - 角の丸み: [NoveltyRadius]（小 10・中 14・大 20）
/// - 作品カードの色: [NoveltyCardPalette]（ジャンルや作者で色の系統、作品で少しずらす）
/// - テーマ: [noveltyTheme]（カード・メニュー・通知・入力欄などをまとめて整える）
library;

import 'package:flutter/material.dart';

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
  static const double s = 10;

  /// メニュー・入力欄・通知。
  static const double m = 14;

  /// カード・シート。
  static const double l = 20;
}

/// 作品カードの色。
///
/// 小説には表紙の絵が無いので、色で見分けられるようにする。
/// ジャンル（ローカルは作者）で色の系統を決め、題名で少しだけずらす。
/// 同じジャンルが並ぶランキングでも、カードが一色に塗りつぶされない。
abstract final class NoveltyCardPalette {
  static int _hash(String text) {
    // FNV-1a（同じ文字列なら毎回同じ値）
    var hash = 0x811c9dc5;
    for (final unit in text.codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash;
  }

  /// カードの地の色（白い文字が読める暗さ）。
  static Color base(String seed, {String? variant}) {
    final hue = (_hash(seed) % 360).toDouble();
    if (variant == null || variant.isEmpty) {
      return HSLColor.fromAHSL(1, hue, 0.42, 0.32).toColor();
    }
    final v = _hash(variant);
    // 色相を ±24°、明るさを少しずらす
    final shift = (v % 49) - 24;
    final light = 0.28 + (v ~/ 49 % 7) * 0.01;
    return HSLColor.fromAHSL(
      1,
      (hue + shift) % 360,
      0.44,
      light,
    ).toColor();
  }

  /// カードの背景（左上から右下へ、少し暗くなる）。
  static Gradient gradient(String seed, {String? variant}) {
    final color = base(seed, variant: variant);
    final hsl = HSLColor.fromColor(color);
    return LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [
        hsl.withLightness((hsl.lightness + 0.06).clamp(0, 1)).toColor(),
        color,
        hsl.withLightness(0.14).withHue((hsl.hue + 18) % 360).toColor(),
      ],
      stops: const [0, 0.45, 1],
    );
  }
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
        fontFamily: fontFamily,
        fontSize: 22,
        fontWeight: FontWeight.w700,
        color: scheme.onSurface,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      color: scheme.surfaceContainerLow,
      shape: const RoundedRectangleBorder(borderRadius: large),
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
      fillColor: scheme.surfaceContainerHigh,
      border: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(999)),
        borderSide: BorderSide.none,
      ),
      enabledBorder: const OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(999)),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: const BorderRadius.all(Radius.circular(999)),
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
      dividerColor: Colors.transparent,
      indicatorSize: TabBarIndicatorSize.label,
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
