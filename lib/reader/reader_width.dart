import 'dart:math' as math;

import 'package:flutter/material.dart';

/// 本文幅の設定範囲。
const int minReaderWidthPercent = 30;

/// 本文表示の最大幅（全幅）。
const int maxReaderWidthPercent = 100;

/// 本文幅を計算する。小さいウィンドウでは読める幅を優先する。
double readerBodyWidth(double availableWidth, int percent) {
  final fraction = percent.clamp(
        minReaderWidthPercent,
        maxReaderWidthPercent,
      ) /
      100;
  return math.min(availableWidth, math.max(240.0, availableWidth * fraction));
}

/// Windows の本文だけを横方向に中央寄せする。
///
/// タップ領域や背景は呼び出し側が全幅で保持する。100% のときは
/// 従来の本文と同じ領域を確保し、ウィジェットの状態も維持する。
class ReaderWidthFrame extends StatelessWidget {
  /// コンストラクタ。
  const ReaderWidthFrame({
    required this.percent,
    required this.child,
    super.key,
  });

  /// ウィンドウに対する本文の幅（%）。
  final int percent;

  /// 本文またはプレビュー。
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Theme.of(context).platform != TargetPlatform.windows) return child;
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedWidth) return child;
        return Align(
          alignment: Alignment.topCenter,
          child: SizedBox(
            key: const ValueKey('reader-width-viewport'),
            width: readerBodyWidth(constraints.maxWidth, percent),
            height: constraints.hasBoundedHeight ? constraints.maxHeight : null,
            child: child,
          ),
        );
      },
    );
  }
}
