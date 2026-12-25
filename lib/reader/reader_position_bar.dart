import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:novelty/reader/reader_navigation.dart';

/// 本文の下に出す、今のページ（位置）とシークバー。
class ReaderPositionBar extends HookWidget {
  /// コンストラクタ。
  const ReaderPositionBar({
    required this.navigation,
    required this.isVertical,
    required this.isPageFlip,
    this.textColor,
    this.onToggleControls,
    this.controlsVisible = false,
    super.key,
  });

  /// バーの高さ。
  static const double height = 48;

  /// 位置の情報と移動。
  final ReaderNavigation navigation;

  /// 縦書きか。
  final bool isVertical;

  /// ページ送りか。
  final bool isPageFlip;

  /// 色調の文字色（端末に合わせる場合は null）。
  final Color? textColor;

  /// 本文の操作バーを開閉する。指定しなければ位置表示だけを出す。
  final VoidCallback? onToggleControls;

  /// 現在、操作バーを表示しているか。
  final bool controlsVisible;

  @override
  Widget build(BuildContext context) {
    final paged = isVertical && isPageFlip;
    final page = useValueListenable(navigation.currentPage);
    final pageCount = useValueListenable(navigation.pageCount);
    final progress = useValueListenable(navigation.progress);
    // 指で動かしている間の値（離したときに移動する）
    final dragging = useState<double?>(null);

    final double max;
    final double value;
    final String label;
    if (paged) {
      max = pageCount > 1 ? (pageCount - 1).toDouble() : 1;
      final current = (dragging.value ?? page.toDouble()).clamp(0.0, max);
      value = current;
      label = pageCount == 0
          ? ''
          : '${current.round() + 1} / $pageCount';
    } else {
      max = 1;
      value = (dragging.value ?? progress).clamp(0.0, 1.0);
      label = '${(value * 100).round()}%';
    }
    final enabled = !paged || pageCount > 1;

    final scheme = Theme.of(context).colorScheme;
    // 本文の色に合わせた、細くて目立たないシークバー（読書の邪魔をしない）
    final ink = textColor ?? scheme.primary;
    return SizedBox(
      height: height,
      child: Row(
        children: [
          const SizedBox(width: 8),
          Expanded(
            // 縦書きは右から左へ読み進めるため、シークバーも右から左にする
            child: Directionality(
              textDirection: isVertical ? TextDirection.rtl : TextDirection.ltr,
              child: SliderTheme(
                data: SliderTheme.of(context).copyWith(
                  trackHeight: 3,
                  activeTrackColor: ink.withValues(alpha: 0.7),
                  inactiveTrackColor: ink.withValues(alpha: 0.14),
                  thumbColor: ink,
                  overlayColor: ink.withValues(alpha: 0.12),
                  thumbShape: const RoundSliderThumbShape(
                    enabledThumbRadius: 7,
                  ),
                  overlayShape: const RoundSliderOverlayShape(
                    overlayRadius: 18,
                  ),
                  inactiveTickMarkColor: Colors.transparent,
                  activeTickMarkColor: Colors.transparent,
                ),
                child: Slider(
                  value: value,
                  max: max,
                  divisions: paged && pageCount > 1 ? pageCount - 1 : null,
                  label: label,
                  onChanged: enabled ? (v) => dragging.value = v : null,
                  onChangeEnd: enabled
                      ? (v) {
                          dragging.value = null;
                          if (paged) {
                            navigation.jumpToPage(v.round());
                          } else {
                            navigation.seek(v, isVertical: isVertical);
                          }
                        }
                      : null,
                ),
              ),
            ),
          ),
          SizedBox(
            width: (72 * MediaQuery.textScalerOf(context).scale(1))
                .clamp(72.0, 112.0),
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: (textColor ?? scheme.onSurfaceVariant).withValues(
                  alpha: 0.75,
                ),
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          if (onToggleControls case final toggle?)
            IconButton(
              icon: Icon(
                controlsVisible
                    ? Icons.keyboard_arrow_down_rounded
                    : Icons.keyboard_arrow_up_rounded,
              ),
              tooltip: controlsVisible ? '読書の操作を隠す' : '読書の操作を表示',
              color: ink,
              onPressed: toggle,
            ),
        ],
      ),
    );
  }
}
