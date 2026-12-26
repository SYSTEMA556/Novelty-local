import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/models/novel_info.dart';
import 'package:novelty/reading_records/reading_journal.dart';
import 'package:novelty/router/router.dart';
import 'package:novelty/sites/novel_site_registry.dart';
import 'package:novelty/widgets/edge_scrollbar.dart';
import 'package:novelty/widgets/shelf_look.dart';

/// Web小説を表紙で並べる（フォークで追加）。
///
/// サイトの一覧には文字数が無いので、読む時間の代わりに話数を出す。
class NovelCoverGrid extends StatelessWidget {
  /// コンストラクタ。
  const NovelCoverGrid({
    required this.novels,
    required this.look,
    this.controller,
    this.ranked = false,
    this.loadingMore = false,
    this.onLongPress,
    super.key,
  });

  /// 並べる作品。
  final List<NovelInfo> novels;

  /// 見せ方。
  final ShelfLook look;

  /// 一覧の位置。
  final ScrollController? controller;

  /// 並びの順に順位を付けるか。
  final bool ranked;

  /// 続きを読み込んでいるか。
  final bool loadingMore;

  /// 長押ししたとき。
  final ValueChanged<NovelInfo>? onLongPress;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final columns = shelfColumns(
        constraints.maxWidth,
        MediaQuery.textScalerOf(context).scale(10) / 10,
      );
      final rows = (novels.length / columns).ceil();
      return EdgeScrollbar(
        controller: controller,
        builder: (context, scroll) => ListView.builder(
          controller: scroll,
          // 短くても、引き下げて更新できるように
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(right: EdgeBar.gutter),
          itemCount: rows + (loadingMore ? 1 : 0),
          itemBuilder: (context, row) {
            if (row == rows) {
              return const Padding(
                padding: EdgeInsets.all(16),
                child: Center(child: CircularProgressIndicator()),
              );
            }
            final start = row * columns;
            return ShelfRow(
              columns: columns,
              children: [
                for (
                  var i = start;
                  i < start + columns && i < novels.length;
                  i++
                )
                  _cover(context, novels[i], ranked ? i + 1 : null),
              ],
            );
          },
        ),
      );
    },
  );

  Widget _cover(BuildContext context, NovelInfo novel, int? rank) {
    final workId = novel.workId ?? novel.ncode;
    final episodes = novel.generalAllNo;
    final isShort = novel.novelType == 2;
    final status = isShort
        ? '短編'
        : novel.end == 1
        ? '連載中'
        : '完結';
    final longPress = onLongPress;
    return ShelfCover(
      look: look,
      title: novel.title ?? 'タイトルなし',
      author: novel.writer,
      // 同じ作者の作品は同じ色にする（手持ちの本と同じ決まり）
      colorSeed: 'web:${novel.writer ?? novel.title ?? ''}',
      coverKey: workId == null ? null : webJournalKey(novel.source, workId),
      note: isShort || episodes == null ? status : '$episodes話',
      mark: isShort || novel.end != 1 ? status : null,
      thickness: isShort || episodes == null
          ? 0
          : episodes >= 200
          ? 3
          : episodes >= 50
          ? 2
          : 1,
      rank: rank,
      spoken: [
        status,
        if (!isShort && episodes != null) '全$episodes話',
        ?defaultNovelSiteRegistry[novel.source]?.metaText(novel),
      ],
      onTap: () {
        if (workId == null) return;
        unawaited(
          NovelDetailRoute(
            source: novel.source.name,
            workId: workId,
          ).push(context),
        );
      },
      onLongPress: longPress == null ? null : () => longPress(novel),
    );
  }
}
