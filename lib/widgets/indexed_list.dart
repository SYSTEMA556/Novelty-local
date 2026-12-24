import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:novelty/widgets/edge_scrollbar.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

/// 右端にインデックス（#・A〜Z・あ〜わ など）を表示するリスト。
///
/// 見出しをタップ、または指でなぞると、その見出しの先頭の項目へ飛ぶ。
/// なぞっている間は画面中央に見出しを大きく表示する。
/// 見出しを出さない並び順では、代わりに文字の無いバーを出す。
class IndexedList extends HookWidget {
  /// コンストラクタ。
  const IndexedList({
    required this.itemCount,
    required this.itemBuilder,
    required this.labelOf,
    this.showIndex = true,
    this.header,
    super.key,
  });

  /// 項目数。
  final int itemCount;

  /// 一覧の上に置き、一緒に流れるもの（本棚のトップの「続きを聴く」など）。
  final Widget? header;

  /// 項目を作る。
  final IndexedWidgetBuilder itemBuilder;

  /// 項目の見出し（並び順どおりに並んでいる前提）。
  final String Function(int index) labelOf;

  /// インデックスを表示するか（並び順が見出しと関係ないときは false）。
  final bool showIndex;

  /// インデックスの幅。
  static const double barWidth = 28;

  @override
  Widget build(BuildContext context) {
    final controller = useMemoized(ItemScrollController.new);
    final positions = useMemoized(ItemPositionsListener.create);

    // 見出し → その見出しの最初の項目の位置
    final firstIndex = useMemoized(() {
      final map = <String, int>{};
      if (!showIndex) return map;
      for (var i = 0; i < itemCount; i++) {
        map.putIfAbsent(labelOf(i), () => i);
      }
      return map;
    }, [itemCount, labelOf, showIndex]);
    final labels = firstIndex.keys.toList();
    final hasIndex = showIndex && labels.length > 1;
    final active = useState<String?>(null);

    final headerWidget = header;
    final offset = headerWidget == null ? 0 : 1;

    void jumpTo(String label) {
      if (active.value == label) return;
      active.value = label;
      final index = firstIndex[label];
      if (index != null && controller.isAttached) {
        controller.jumpTo(index: index + offset);
        _selectionHaptic();
      }
    }

    return Stack(
      children: [
        ScrollConfiguration(
          // Windows で、標準のバーと二重にしない
          behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
          child: ScrollablePositionedList.builder(
            itemCount: itemCount + offset,
            itemBuilder: (context, index) => headerWidget != null && index == 0
                ? headerWidget
                : itemBuilder(context, index - offset),
            itemScrollController: controller,
            itemPositionsListener: positions,
            // インデックスやバーと項目が重ならないよう右側を空ける
            padding: EdgeInsets.only(
              right: hasIndex ? barWidth : EdgeBar.gutter,
            ),
          ),
        ),
        if (!hasIndex)
          Positioned.fill(
            child: PositionedListBar(
              itemCount: itemCount + offset,
              controller: controller,
              positions: positions,
            ),
          ),
        if (hasIndex)
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: barWidth,
            child: _IndexBar(
              labels: labels,
              active: active.value,
              onSelect: jumpTo,
              onEnd: () => active.value = null,
            ),
          ),
        if (active.value != null)
          IgnorePointer(
            child: Center(child: _Bubble(label: active.value!)),
          ),
      ],
    );
  }
}

/// 見出しが切り替わったことを指先に伝える。
void _selectionHaptic() {
  // 振動の完了を待つ必要はないため、戻り値の Future は待たない
  HapticFeedback.selectionClick().ignore();
}

/// 右端の見出しの列。
class _IndexBar extends StatelessWidget {
  const _IndexBar({
    required this.labels,
    required this.active,
    required this.onSelect,
    required this.onEnd,
  });

  final List<String> labels;
  final String? active;
  final ValueChanged<String> onSelect;
  final VoidCallback onEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) {
        // 見出しが多くて入りきらない場合は文字を小さくする。
        // 少ないときは間延びしないよう1つ 22 までにして、縦の真ん中に寄せる
        final slot = math.min<double>(
          constraints.maxHeight / labels.length,
          22,
        );
        final fontSize = slot.clamp(6, 12).toDouble();

        void select(double dy) {
          final i = (dy / slot).floor().clamp(0, labels.length - 1);
          onSelect(labels[i]);
        }

        return Center(
          child: SizedBox(
            height: slot * labels.length,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (d) => select(d.localPosition.dy),
              onTapUp: (_) => onEnd(),
              onTapCancel: onEnd,
              onVerticalDragStart: (d) => select(d.localPosition.dy),
              onVerticalDragUpdate: (d) => select(d.localPosition.dy),
              onVerticalDragEnd: (_) => onEnd(),
              onVerticalDragCancel: onEnd,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: active == null
                      ? theme.colorScheme.surfaceContainerHigh.withValues(
                          alpha: 0.7,
                        )
                      : theme.colorScheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  children: [
                    for (final label in labels)
                      SizedBox(
                        height: slot,
                        child: Center(
                          child: Text(
                            label,
                            style: TextStyle(
                              fontSize: fontSize,
                              fontWeight: label == active
                                  ? FontWeight.bold
                                  : FontWeight.w500,
                              color: label == active
                                  ? theme.colorScheme.primary
                                  : theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// なぞっている間、中央に出す大きな見出し。
class _Bubble extends StatelessWidget {
  const _Bubble({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: 72,
      height: 72,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Text(
        label,
        style: TextStyle(fontSize: 36, color: scheme.onPrimaryContainer),
      ),
    );
  }
}
