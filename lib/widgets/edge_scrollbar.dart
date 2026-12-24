import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

/// 右端のバーの見た目（フォークで追加）。
abstract final class EdgeBar {
  /// 太さ。
  static const double thickness = 6;

  /// つまみの長さ。何万冊あっても、指でつまめる長さを保つ。
  static const double thumbLength = 56;

  /// 右端からのすき間。
  static const double margin = 3;

  /// 一覧の右にあけておく幅。
  static const double gutter = thickness + margin * 2;

  /// 色。
  static Color color(BuildContext context, {bool active = false}) {
    final scheme = Theme.of(context).colorScheme;
    return active
        ? scheme.primary
        : scheme.onSurfaceVariant.withValues(alpha: 0.45);
  }
}

/// ふつうの一覧の右端に、つまんで動かせるバーをいつも出す。
class EdgeScrollbar extends HookWidget {
  /// コンストラクタ。
  const EdgeScrollbar({required this.builder, this.controller, super.key});

  /// 一覧を作る。渡された controller を必ず使うこと。
  final Widget Function(BuildContext context, ScrollController controller)
  builder;

  /// 使う controller（なければここで用意する）。
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    final own = useScrollController();
    final used = controller ?? own;
    return ScrollConfiguration(
      // Windows で、標準のバーと二重にしない
      behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
      child: RawScrollbar(
        controller: used,
        thumbVisibility: true,
        interactive: true,
        thickness: EdgeBar.thickness,
        radius: const Radius.circular(EdgeBar.thickness / 2),
        crossAxisMargin: EdgeBar.margin,
        minThumbLength: EdgeBar.thumbLength,
        thumbColor: EdgeBar.color(context),
        child: builder(context, used),
      ),
    );
  }
}

/// 項目の番号で動かす一覧（IndexedList）のための、文字の無いバー。
///
/// 高さの違う項目が何万あっても、全部を並べずに場所が分かるよう、
/// 画素ではなく「何番目の項目か」で動かす。
class PositionedListBar extends StatefulWidget {
  /// コンストラクタ。
  const PositionedListBar({
    required this.itemCount,
    required this.controller,
    required this.positions,
    super.key,
  });

  /// 項目数。
  final int itemCount;

  /// 一覧を動かす係。
  final ItemScrollController controller;

  /// いま見えている項目。
  final ItemPositionsListener positions;

  @override
  State<PositionedListBar> createState() => _PositionedListBarState();
}

class _PositionedListBarState extends State<PositionedListBar> {
  // つまんでいる間の場所（0〜1）。離しているときは null
  double? _dragged;

  void _moveTo(double progress, double visible) {
    setState(() => _dragged = progress);
    if (!widget.controller.isAttached) return;
    if (progress >= 1) {
      widget.controller.jumpTo(
        index: widget.itemCount - 1,
        alignment: math.max(0, 1 - 1 / visible),
      );
      return;
    }
    final target = progress * (widget.itemCount - visible);
    final index = target.floor();
    widget.controller.jumpTo(
      index: index,
      alignment: -(target - index) / visible,
    );
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) => ValueListenableBuilder(
      valueListenable: widget.positions.itemPositions,
      builder: (context, positions, _) {
        final view = _visibleRange(positions);
        if (view == null) return const SizedBox.shrink();
        final (top, visible) = view;
        final hidden = widget.itemCount - visible;
        final track = constraints.maxHeight - EdgeBar.thumbLength;
        if (hidden < 0.05 || track <= 0) return const SizedBox.shrink();
        final progress = _dragged ?? (top / hidden).clamp(0.0, 1.0);
        return Stack(
          children: [
            Positioned(
              top: progress * track,
              right: 0,
              width: 28,
              height: EdgeBar.thumbLength,
              child: ExcludeSemantics(
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onVerticalDragStart: (_) =>
                      setState(() => _dragged = progress),
                  onVerticalDragUpdate: (d) => _moveTo(
                    ((_dragged ?? progress) + d.delta.dy / track).clamp(0, 1),
                    visible,
                  ),
                  onVerticalDragEnd: (_) => setState(() => _dragged = null),
                  onVerticalDragCancel: () => setState(() => _dragged = null),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Container(
                      width: EdgeBar.thickness,
                      margin: const EdgeInsets.only(right: EdgeBar.margin),
                      decoration: BoxDecoration(
                        color: EdgeBar.color(
                          context,
                          active: _dragged != null,
                        ),
                        borderRadius: BorderRadius.circular(
                          EdgeBar.thickness / 2,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    ),
  );

  // 上に隠れている項目の数と、見えている項目の数（どちらも端数つき）
  static (double, double)? _visibleRange(Iterable<ItemPosition> positions) {
    ItemPosition? first;
    var visible = 0.0;
    for (final item in positions) {
      final extent = item.itemTrailingEdge - item.itemLeadingEdge;
      final shown =
          math.min(item.itemTrailingEdge, 1) -
          math.max(item.itemLeadingEdge, 0);
      if (extent <= 0 || shown <= 0) continue;
      visible += shown / extent;
      if (first == null || item.index < first.index) first = item;
    }
    if (first == null || visible <= 0) return null;
    final extent = first.itemTrailingEdge - first.itemLeadingEdge;
    return (
      first.index + math.max(0, -first.itemLeadingEdge) / extent,
      visible,
    );
  }
}
