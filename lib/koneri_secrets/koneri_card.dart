/// 「コネリちゃんのヒミツ」の札の絵柄（フォークで追加）。
///
/// 原案は docs/collab/koneri-secrets/reference/dialog.webp。
/// 枠も文字もすべてここで描き、原案の画像は使わない。
library;

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:novelty/koneri_secrets/koneri_secrets.dart';
import 'package:novelty/utils/font_family.dart';

/// 札の色。
abstract final class KoneriColors {
  /// 外側の濃い緑。
  static const green = Color(0xFF143329);

  /// レア衣装の落ち着いた紫。
  static const violet = Color(0xFF45324F);

  /// 下地の生成り。
  static const cream = Color(0xFFFFF5E3);

  /// 縁の金。
  static const gold = Color(0xFFC6A15B);

  /// 絵の枠のピンク。
  static const pink = Color(0xFFE8A9A5);

  /// 本文。
  static const text = Color(0xFF15352B);
}

/// 札（閉じるボタン付き・大きい）。
class KoneriSecretCard extends StatelessWidget {
  /// コンストラクタ。
  const KoneriSecretCard({
    required this.pick,
    required this.onClose,
    super.key,
  });

  /// 出すヒミツ。
  final KoneriPick pick;

  /// 閉じるとき。
  final VoidCallback onClose;

  static const double _headerHeight = 58;
  static const double _footerHeight = 82;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 24,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: CustomPaint(
        painter: _FramePainter(
          header: _headerHeight,
          footer: _footerHeight,
          rare: pick.isRare,
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: _headerHeight, child: _Header(pick: pick)),
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 22, 20, 8),
                  child: _Body(pick: pick),
                ),
              ),
              SizedBox(
                height: _footerHeight,
                child: Center(child: _CloseButton(onPressed: onClose)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.pick});

  final KoneriPick pick;

  @override
  Widget build(BuildContext context) => Padding(
    // 右は金の飾りの分をあける
    padding: const EdgeInsets.fromLTRB(20, 6, 92, 2),
    child: Row(
      children: [
        const CustomPaint(size: Size(34, 24), painter: _OpenBookPainter()),
        const SizedBox(width: 10),
        Expanded(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              pick.isRare
                  ? 'コネリちゃんのヒミツ'
                  : 'コネリちゃんのヒミツ ${pick.numberLabel}',
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                fontFamily: appUiFontFamily,
                fontSize: 21,
                fontWeight: FontWeight.w700,
                color: KoneriColors.cream,
              ),
            ),
          ),
        ),
      ],
    ),
  );
}

class _Body extends StatelessWidget {
  const _Body({required this.pick});

  final KoneriPick pick;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final width = constraints.maxWidth;
      final scale = MediaQuery.textScalerOf(context).scale(16) / 16;
      final wide = width >= 420;
      // 文字が大きい・文が長いときに横へ並べると、1行が短くなりすぎる
      final stacked =
          width / scale < 270 || (!wide && pick.text.length > 70);
      final portrait = KoneriPortrait(
        expression: pick.expression,
        rare: pick.isRare,
        size: wide ? 168 : (stacked ? 132 : 112),
      );
      final text = Text(
        pick.text,
        style: TextStyle(
          fontFamily: appUiFontFamily,
          fontSize: wide ? 24 : 19,
          fontWeight: FontWeight.w700,
          height: 1.5,
          color: KoneriColors.text,
        ),
      );
      const dots = CustomPaint(
        size: Size(double.infinity, 8),
        painter: _DotsPainter(),
      );
      if (stacked) {
        return Column(
          children: [
            portrait,
            const SizedBox(height: 14),
            text,
            const SizedBox(height: 10),
            dots,
          ],
        );
      }
      return Row(
        children: [
          portrait,
          SizedBox(width: wide ? 24 : 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [text, const SizedBox(height: 10), dots],
            ),
          ),
        ],
      );
    },
  );
}

/// 枠付きの表情。
class KoneriPortrait extends StatelessWidget {
  /// コンストラクタ。
  const KoneriPortrait({
    required this.expression,
    required this.size,
    this.frame = KoneriColors.pink,
    this.rare = false,
    super.key,
  });

  /// 表情。
  final KoneriExpression expression;

  /// レア衣装を表示するか。
  final bool rare;

  /// 一辺の長さ。
  final double size;

  /// 枠の色。
  final Color frame;

  @override
  Widget build(BuildContext context) {
    final radius = size * 0.15;
    final still = MediaQuery.disableAnimationsOf(context);
    return Container(
      width: size,
      height: size,
      padding: EdgeInsets.all(math.max(3, size * 0.035)),
      decoration: BoxDecoration(
        color: frame,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: const Color(0x66FFFFFF)),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(radius * 0.8),
        child: ColoredBox(
          color: KoneriColors.green,
          // 切り出した絵の端に残る線を、枠の外へ出す
          child: Transform.scale(
            scale: 1.07,
            child: Image.asset(
              rare ? KoneriPick.rareAsset : expression.asset,
              fit: BoxFit.cover,
              excludeFromSemantics: true,
              frameBuilder: (context, child, frame, sync) => sync || still
                  ? child
                  : AnimatedOpacity(
                      opacity: frame == null ? 0 : 1,
                      duration: const Duration(milliseconds: 120),
                      child: child,
                    ),
              errorBuilder: (_, _, _) => const SizedBox(),
            ),
          ),
        ),
      ),
    );
  }
}

class _CloseButton extends StatelessWidget {
  const _CloseButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: const _RaysPainter(),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 34),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: KoneriColors.gold,
          borderRadius: BorderRadius.circular(26),
          border: Border.all(color: KoneriColors.green, width: 2),
        ),
        child: Padding(
          padding: const EdgeInsets.all(2),
          child: Material(
            type: MaterialType.transparency,
            child: Ink(
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFFFFBF2), Color(0xFFF3E1BE)],
                ),
                borderRadius: BorderRadius.circular(24),
              ),
              child: InkWell(
                onTap: onPressed,
                borderRadius: BorderRadius.circular(24),
                child: Semantics(
                  button: true,
                  label: '閉じる',
                  excludeSemantics: true,
                  child: const SizedBox(
                    width: 152,
                    height: 48,
                    child: Center(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.close_rounded,
                              color: KoneriColors.text,
                              size: 24,
                            ),
                            SizedBox(width: 6),
                            Text(
                              '閉じる',
                              style: TextStyle(
                                fontFamily: appUiFontFamily,
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: KoneriColors.text,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

/// 札（読み込み中に出す・小さい・ボタン無し）。
class KoneriCompactCard extends StatelessWidget {
  /// コンストラクタ。
  const KoneriCompactCard({required this.pick, super.key});

  /// 出すヒミツ。
  final KoneriPick pick;

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: KoneriColors.cream,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: KoneriColors.gold, width: 2),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CustomPaint(
          painter: const _RibbonPainter(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 5, 44, 6),
            child: Text(
              'コネリちゃんのヒミツ ${pick.numberLabel}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textScaler: TextScaler.noScaling,
              style: const TextStyle(
                fontFamily: appUiFontFamily,
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: KoneriColors.cream,
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              KoneriPortrait(
                expression: pick.expression,
                size: 72,
                frame: KoneriColors.gold,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  pick.text,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: appUiFontFamily,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    height: 1.45,
                    color: KoneriColors.text,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

// 金の細い縁・緑の帯・生成りの面・下の隅の点々
class _FramePainter extends CustomPainter {
  const _FramePainter({
    required this.header,
    required this.footer,
    required this.rare,
  });

  final double header;
  final double footer;
  final bool rare;

  @override
  void paint(Canvas canvas, Size size) {
    const radius = Radius.circular(24);
    final outer = RRect.fromRectAndRadius(Offset.zero & size, radius);
    final green = Paint()
      ..color = rare ? KoneriColors.violet : KoneriColors.green;
    final gold = Paint()..color = KoneriColors.gold;
    final cream = Paint()..color = KoneriColors.cream;
    canvas
      ..drawRRect(
        outer,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [Color(0xFFF0D9A4), KoneriColors.gold, Color(0xFFE8CB8C)],
          ).createShader(Offset.zero & size),
      )
      ..drawRRect(outer.deflate(3), green)
      ..save()
      ..clipRRect(outer.deflate(3));

    // 右上の、斜めの金の飾り
    final w = size.width;
    final h = size.height;
    canvas
      ..drawPath(
        Path()
          ..moveTo(w - 42, 0)
          ..lineTo(w, 0)
          ..lineTo(w, header)
          ..lineTo(w - 74, header)
          ..close(),
        gold,
      )
      ..drawPath(
        Path()
          ..moveTo(w - 54, 0)
          ..lineTo(w - 47, 0)
          ..lineTo(w - 79, header)
          ..lineTo(w - 86, header)
          ..close(),
        gold,
      );
    final dust = Paint()..color = const Color(0x66FFF5E3);
    for (var y = 8.0; y < header - 4; y += 7) {
      for (var x = w - 40 - y * 0.35; x < w; x += 7) {
        canvas.drawCircle(Offset(x + (y ~/ 7).isOdd.toOffset, y), 1.1, dust);
      }
    }
    // 狭い画面では、題の番号と本文に重なるので省く
    final roomy = w >= 480;
    if (roomy) {
      _sparkle(canvas, Offset(w - 100, 20), 7, gold);
      _sparkle(canvas, Offset(w - 114, 36), 4.5, gold);
    }

    // 生成りの面。下は、ゆるい弧で緑の帯と分ける
    final left = h - footer * 0.62;
    const inset = 7.0;
    Path face(double grow) => Path()
      ..moveTo(inset - grow, header + 16)
      ..quadraticBezierTo(inset - grow, header - grow, 23, header - grow)
      ..lineTo(w - 23, header - grow)
      ..quadraticBezierTo(
        w - inset + grow,
        header - grow,
        w - inset + grow,
        header + 16,
      )
      ..lineTo(w - inset + grow, left + grow)
      ..quadraticBezierTo(
        w / 2,
        2 * (h - 16) - left + grow,
        inset - grow,
        left + grow,
      )
      ..close();

    // 下の隅の点々（生成りの面で、はみ出した分が隠れる）
    final spot = Paint()..color = const Color(0xB3C6A15B);
    for (var row = 0; row * 7 < footer; row++) {
      final y = h - 6 - row * 7.0;
      for (var x = 8.0; x < w * 0.3; x += 7) {
        final at = x + row.isOdd.toOffset;
        final r = 1.5 * (1 - at / (w * 0.32)).clamp(0.2, 1);
        canvas
          ..drawCircle(Offset(at, y), r, spot)
          ..drawCircle(Offset(w - at, y), r, spot);
      }
    }
    canvas
      ..drawPath(face(2), gold)
      ..drawPath(face(0), cream);

    // 題の帯のすぐ下の、薄い点線
    final faint = Paint()..color = KoneriColors.pink.withValues(alpha: 0.6);
    for (var x = 24.0; x < w - 24; x += 7) {
      canvas.drawCircle(Offset(x, header + 9), 1, faint);
    }
    if (roomy) _bookStack(canvas, Offset(w - 26, header + 20));
    canvas.restore();
  }

  // 文字のじゃまをしない薄さの、積んだ本
  void _bookStack(Canvas canvas, Offset corner) {
    final shade = Paint()..color = const Color(0x24C6A15B);
    for (final (dx, dy, width) in [
      (-64.0, 0.0, 58.0),
      (-70.0, 15.0, 60.0),
      (-60.0, 30.0, 58.0),
    ]) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(corner.dx + dx, corner.dy + dy, width, 12),
          const Radius.circular(3),
        ),
        shade,
      );
    }
    _sparkle(canvas, corner + const Offset(-82, 8), 7, shade);
    _sparkle(canvas, corner + const Offset(2, 48), 6, shade);
  }

  @override
  bool shouldRepaint(_FramePainter old) =>
      old.header != header || old.footer != footer || old.rare != rare;
}

extension on bool {
  // 点を1行おきに半分ずらす
  double get toOffset => this ? 3.5 : 0;
}

void _sparkle(Canvas canvas, Offset center, double size, Paint paint) {
  final path = Path()..moveTo(center.dx, center.dy - size);
  for (var i = 1; i <= 4; i++) {
    final angle = -math.pi / 2 + i * math.pi / 2;
    path.quadraticBezierTo(
      center.dx,
      center.dy,
      center.dx + math.cos(angle) * size * (i.isOdd ? 0.8 : 1),
      center.dy + math.sin(angle) * size,
    );
  }
  canvas.drawPath(path, paint);
}

class _OpenBookPainter extends CustomPainter {
  const _OpenBookPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final line = Paint()
      ..color = const Color(0xFFF0D9A4)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeJoin = StrokeJoin.round;
    Path page(double side) => Path()
      ..moveTo(w / 2, h * 0.16)
      ..quadraticBezierTo(
        w / 2 + side * w * 0.2,
        -h * 0.06,
        w / 2 + side * w * 0.42,
        h * 0.08,
      )
      ..lineTo(w / 2 + side * w * 0.42, h * 0.78)
      ..quadraticBezierTo(
        w / 2 + side * w * 0.2,
        h * 0.66,
        w / 2,
        h * 0.88,
      )
      ..close();
    for (final side in [-1.0, 1.0]) {
      final path = page(side);
      canvas
        ..drawPath(path, Paint()..color = const Color(0x33FFF5E3))
        ..drawPath(path, line)
        ..drawPath(
          Path()
            ..moveTo(w / 2 + side * w * 0.48, h * 0.18)
            ..lineTo(w / 2 + side * w * 0.48, h * 0.92)
            ..quadraticBezierTo(
              w / 2 + side * w * 0.2,
              h * 0.82,
              w / 2,
              h,
            ),
          line,
        );
    }
  }

  @override
  bool shouldRepaint(_OpenBookPainter old) => false;
}

class _DotsPainter extends CustomPainter {
  const _DotsPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final dot = Paint()..color = KoneriColors.pink.withValues(alpha: 0.75);
    for (var x = 2.0; x < size.width - 2; x += 7) {
      canvas
        ..drawCircle(Offset(x, 2), 1.6, dot)
        ..drawCircle(Offset(x + 3.5, 6), 1.2, dot);
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => false;
}

// 閉じるボタンの両わきの、放射の線
class _RaysPainter extends CustomPainter {
  const _RaysPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final ray = Paint()
      ..color = KoneriColors.gold
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round;
    for (final side in [-1.0, 1.0]) {
      final x = side < 0 ? 24.0 : size.width - 24;
      final y = size.height / 2;
      for (final (dy, tilt) in [(-13.0, -8.0), (-1.0, -2.0), (11.0, 3.0)]) {
        canvas.drawLine(
          Offset(x, y + dy),
          Offset(x + side * 13, y + dy + tilt),
          ray,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_RaysPainter old) => false;
}

class _RibbonPainter extends CustomPainter {
  const _RibbonPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    canvas
      ..drawRect(Offset.zero & size, Paint()..color = KoneriColors.green)
      ..drawPath(
        Path()
          ..moveTo(w - 34, 0)
          ..lineTo(w - 24, 0)
          ..lineTo(w - 8, h)
          ..lineTo(w - 18, h)
          ..close(),
        Paint()..color = KoneriColors.gold,
      );
  }

  @override
  bool shouldRepaint(_RibbonPainter old) => false;
}

