/// 表紙の題名の大きさ（フォークで追加）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 表紙と帯に書く、題名の大きさ。すべての本棚で共通。
enum CoverTitleSize {
  /// 小さめ。
  small('小', 0.85),

  /// ふつう。
  normal('中', 1),

  /// 大きめ。
  large('大', 1.25),

  /// とても大きく。
  huge('特大', 1.5);

  const CoverTitleSize(this.label, this.scale);

  /// 表示名。
  final String label;

  /// 倍率。
  final double scale;

  /// 保存先。
  static const key = 'cover_title_size';

  /// いまの大きさ。変えると、出ている表紙がすぐ描き直される。
  static final ValueNotifier<CoverTitleSize> current = ValueNotifier(normal);

  /// 保存してある大きさを読む（起動時）。
  static Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    current.value = values.asNameMap()[prefs.getString(key)] ?? normal;
  }

  /// 大きさを変えて、覚えておく。
  static Future<void> select(CoverTitleSize size) async {
    current.value = size;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, size.name);
    } on Object catch (e) {
      debugPrint('題名の大きさを保存できませんでした: $e');
    }
  }
}

/// 題名の大きさを選ぶ部品。
class CoverTitleSizePicker extends StatelessWidget {
  /// コンストラクタ。
  const CoverTitleSizePicker({super.key});

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      NoveltySpace.m,
      NoveltySpace.m,
      NoveltySpace.m,
      NoveltySpace.s,
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          '表紙の題名の大きさ',
          style: Theme.of(context).textTheme.bodyLarge,
        ),
        const SizedBox(height: NoveltySpace.s),
        ValueListenableBuilder(
          valueListenable: CoverTitleSize.current,
          builder: (context, size, _) => SegmentedButton<CoverTitleSize>(
            showSelectedIcon: false,
            segments: [
              for (final size in CoverTitleSize.values)
                ButtonSegment(value: size, label: Text(size.label)),
            ],
            selected: {size},
            onSelectionChanged: (chosen) =>
                unawaited(CoverTitleSize.select(chosen.single)),
          ),
        ),
      ],
    ),
  );
}
