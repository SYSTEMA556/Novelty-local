/// アプリの動きの決まりと、使い回す動く部品（フォークで追加）。
///
/// 動きは短く、待たせない。端末の「アニメーションを減らす」が入っていれば、
/// すべて止める。本文を読んでいる間の文字は動かさない。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/theme/novelty_design.dart';

/// 動きの長さ。
abstract final class NoveltyMotion {
  /// 押したときの沈み込み・印の入れ替わり。
  static const fast = Duration(milliseconds: 150);

  /// 画面の一部の切り替え。
  static const base = Duration(milliseconds: 220);

  /// 本を開く。
  static const open = Duration(milliseconds: 340);

  /// 本を閉じる。
  static const close = Duration(milliseconds: 260);

  /// 端末の設定を見て決めた長さ。
  static Duration of(BuildContext context, Duration duration) =>
      MediaQuery.disableAnimationsOf(context) ? Duration.zero : duration;
}

/// 押している間だけ、少し沈む部品。
class PressScale extends StatefulWidget {
  /// コンストラクタ。
  const PressScale({required this.builder, super.key});

  /// 中身を作る。渡される関数を `InkWell.onHighlightChanged` に付ける。
  final Widget Function(ValueChanged<bool> onHighlight) builder;

  @override
  State<PressScale> createState() => _PressScaleState();
}

class _PressScaleState extends State<PressScale> {
  bool _pressed = false;

  void _onHighlight(bool pressed) {
    if (mounted) setState(() => _pressed = pressed);
  }

  @override
  Widget build(BuildContext context) => AnimatedScale(
    scale: _pressed ? 0.96 : 1,
    duration: NoveltyMotion.of(context, NoveltyMotion.fast),
    curve: Curves.easeOut,
    child: widget.builder(_onHighlight),
  );
}

/// 再生と一時停止のアイコン。切り替わるときに形が変わる。
class PlayPauseIcon extends StatefulWidget {
  /// コンストラクタ。
  const PlayPauseIcon({required this.playing, super.key});

  /// 再生中か（再生中なら一時停止の形）。
  final bool playing;

  @override
  State<PlayPauseIcon> createState() => _PlayPauseIconState();
}

class _PlayPauseIconState extends State<PlayPauseIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shape = AnimationController(
    vsync: this,
    value: widget.playing ? 1 : 0,
  );

  @override
  void didUpdateWidget(PlayPauseIcon oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.playing == widget.playing) return;
    unawaited(
      _shape.animateTo(
        widget.playing ? 1 : 0,
        duration: NoveltyMotion.of(context, NoveltyMotion.base),
        curve: Curves.easeInOut,
      ),
    );
  }

  @override
  void dispose() {
    _shape.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      AnimatedIcon(icon: AnimatedIcons.play_pause, progress: _shape);
}

/// 読み込み中に置く、本の形の影。ゆっくり明るくなったり暗くなったりする。
class BookSkeleton extends StatefulWidget {
  /// コンストラクタ。
  const BookSkeleton({required this.grid, super.key});

  /// 表紙を並べた形か（false なら一覧の行の形）。
  final bool grid;

  @override
  State<BookSkeleton> createState() => _BookSkeletonState();
}

class _BookSkeletonState extends State<BookSkeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glow = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _glow.value = 0.5;
    } else if (!_glow.isAnimating) {
      unawaited(_glow.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    Widget bar(double width, double height) => FractionallySizedBox(
      widthFactor: width,
      alignment: Alignment.centerLeft,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(NoveltySpace.xs),
        ),
      ),
    );
    final cover = AspectRatio(
      aspectRatio: 0.62,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color,
          borderRadius: BorderRadius.circular(NoveltySpace.xs),
        ),
      ),
    );
    return Semantics(
      label: '読み込み中',
      child: ExcludeSemantics(
        child: FadeTransition(
          opacity: Tween<double>(begin: 0.05, end: 0.12).animate(
            CurvedAnimation(parent: _glow, curve: Curves.easeInOut),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final columns = (constraints.maxWidth / 150).ceil().clamp(2, 12);
              return SingleChildScrollView(
                physics: const NeverScrollableScrollPhysics(),
                padding: const EdgeInsets.all(NoveltySpace.l),
                child: Column(
                  spacing: NoveltySpace.l,
                  children: [
                    for (var row = 0; row < (widget.grid ? 5 : 12); row++)
                      if (widget.grid)
                        Row(
                          spacing: NoveltySpace.m,
                          children: [
                            for (var i = 0; i < columns; i++)
                              Expanded(child: cover),
                          ],
                        )
                      else
                        Column(
                          spacing: NoveltySpace.s,
                          children: [
                            bar(row.isEven ? 0.7 : 0.5, 16),
                            bar(row.isEven ? 0.4 : 0.55, 12),
                          ],
                        ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// 最後に押した表紙。続けて本を開くとき、そこから広げるのに使う。
class BookOpening {
  BookOpening._(this.rect, this.cover, this._at);

  // 受け取りに時間がかかったあとなら、もう同じ所には無いかもしれない
  static const _freshFor = Duration(seconds: 2);

  static BookOpening? _last;

  /// 表紙の場所（画面全体の中での位置）。
  final Rect rect;

  /// 表紙の見た目。
  final Widget cover;

  final DateTime _at;

  /// [context] にある表紙が押されたことを覚える。
  static void remember(BuildContext context, Widget cover) {
    final box = context.findRenderObject();
    if (box is! RenderBox || !box.hasSize) return;
    _last = BookOpening._(
      box.localToGlobal(Offset.zero) & box.size,
      cover,
      DateTime.now(),
    );
  }

  /// 覚えた表紙を取り出す。古ければ null。
  static BookOpening? take() {
    final last = _last;
    _last = null;
    if (last == null) return null;
    return DateTime.now().difference(last._at) < _freshFor ? last : null;
  }
}

/// 押した表紙が広がって本文になる、画面の切り替え。
///
/// 表紙から開いたのでなければ、ふつうの切り替えと同じ。
class BookOpenRoute<T> extends MaterialPageRoute<T> {
  /// コンストラクタ。
  BookOpenRoute({required super.builder, this.from});

  /// 広げ始める表紙。
  final BookOpening? from;

  @override
  Duration get transitionDuration =>
      from == null ? super.transitionDuration : NoveltyMotion.open;

  @override
  Duration get reverseTransitionDuration =>
      from == null ? super.reverseTransitionDuration : NoveltyMotion.close;

  // 表紙が広がる間、後ろの本棚は動かさない
  @override
  DelegatedTransitionBuilder? get delegatedTransition => from == null
      ? super.delegatedTransition
      : (context, animation, secondaryAnimation, allowSnapshotting, child) =>
            child;

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    final opening = from;
    if (opening == null || popGestureInProgress) {
      return super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return _BookOpenTransition(
      animation: animation,
      opening: opening,
      child: child,
    );
  }
}

class _BookOpenTransition extends StatelessWidget {
  const _BookOpenTransition({
    required this.animation,
    required this.opening,
    required this.child,
  });

  final Animation<double> animation;
  final BookOpening opening;
  final Widget child;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final screen = Offset.zero & constraints.biggest;
      final from = opening.rect;
      return AnimatedBuilder(
        animation: animation,
        // 本文は最初から画面いっぱいの大きさで組み、窓だけを広げる
        child: child,
        builder: (context, page) {
          final t = Curves.easeInOutCubic.transform(animation.value);
          final rect = Rect.lerp(from, screen, t)!;
          // 表紙が消えてから本文を出し、文字どうしを重ねない
          double during(double begin, double end) =>
              ((animation.value - begin) / (end - begin)).clamp(0.0, 1.0);
          final cover = 1 - during(0.45, 0.7);
          final done = animation.isCompleted;
          return Stack(
            fit: StackFit.expand,
            children: [
              ClipRRect(
                clipper: done ? null : _Window(rect, 4 * (1 - t)),
                clipBehavior: done ? Clip.none : Clip.antiAlias,
                child: ColoredBox(
                  // 初めは表紙だけを見せ、紙はあとから敷く
                  color: Theme.of(context).scaffoldBackgroundColor.withValues(
                    alpha: during(0.15, 0.43),
                  ),
                  child: Opacity(opacity: during(0.65, 1), child: page),
                ),
              ),
              if (cover > 0)
                Positioned.fromRect(
                  rect: rect,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Opacity(
                        opacity: cover,
                        child: FittedBox(
                          fit: BoxFit.fitWidth,
                          clipBehavior: Clip.hardEdge,
                          child: SizedBox.fromSize(
                            size: from.size,
                            child: opening.cover,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          );
        },
      );
    },
  );
}

class _Window extends CustomClipper<RRect> {
  const _Window(this.rect, this.radius);

  final Rect rect;
  final double radius;

  @override
  RRect getClip(Size size) =>
      RRect.fromRectAndRadius(rect, Radius.circular(radius));

  @override
  bool shouldReclip(_Window oldClipper) =>
      oldClipper.rect != rect || oldClipper.radius != radius;
}
