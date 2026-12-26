import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/utils/settings_provider.dart';

/// 「見つける」の一覧表示⇔カード表示の切り替え（フォークで追加）。
///
/// ランキングと青空文庫で、同じ設定を使う。
class CardViewButton extends ConsumerWidget {
  /// コンストラクタ。
  const CardViewButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cardView =
        ref.watch(settingsProvider.select((s) => s.value?.rankingCardView)) ??
        false;
    return IconButton(
      icon: Icon(cardView ? Icons.view_list : Icons.grid_view),
      tooltip: cardView ? '一覧で表示' : 'カードで表示',
      onPressed: () => unawaited(
        ref
            .read(settingsProvider.notifier)
            .setRankingCardView(enabled: !cardView),
      ),
    );
  }
}
