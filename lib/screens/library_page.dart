import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novelty/bookmarks/ui/pins_tab.dart';
import 'package:novelty/database/database.dart';
import 'package:novelty/domain/library_filter_state.dart';
import 'package:novelty/koneri_secrets/koneri_dialog.dart';
import 'package:novelty/koneri_secrets/koneri_loading.dart';
import 'package:novelty/local_library/ui/local_library_view.dart';
import 'package:novelty/models/novel_info_extension.dart';
import 'package:novelty/models/novel_search_query.dart';
import 'package:novelty/reading_records/ui/reading_record_tab.dart';
import 'package:novelty/repositories/novel_repository.dart';
import 'package:novelty/router/router.dart';
import 'package:novelty/screens/search_page.dart';
import 'package:novelty/sites/adult_sites.dart';
import 'package:novelty/sites/novel_site_registry.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/widgets/app_bar_source_dropdown.dart';
import 'package:novelty/widgets/edge_scrollbar.dart';
import 'package:novelty/widgets/novel_list_tile.dart';
import 'package:novelty/widgets/ranking_filter_sheet.dart';
import 'package:novelty/widgets/search_modal.dart';

/// "ライブラリ"ページのウィジェット。
class LibraryPage extends ConsumerWidget {
  /// コンストラクタ。
  const LibraryPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final libraryNovelsAsync = ref.watch(libraryNovelsProvider);
    // 成人向けは、設定で切ってある間は出さない
    final sources = ref.watch(visibleSourcesProvider);
    final savedFilter = ref.watch(libraryFilterStateProvider);
    final filter = sources.contains(savedFilter.source ?? NovelSource.narou)
        ? savedFilter
        : LibraryFilterState(showOnlyOngoing: savedFilter.showOnlyOngoing);

    // フィルタリング処理
    final filteredNovelsAsync = libraryNovelsAsync.whenData((novels) {
      return novels.cast<Novel>().where((novel) {
        if (!sources.contains(novel.source)) return false;

        // サイト絞り込みフィルタ
        if (filter.source != null && novel.source != filter.source) {
          return false;
        }

        // 連載中のみフィルタ
        if (filter.showOnlyOngoing) {
          // end: 1 = 連載中, 0 = 完結/短編
          if (novel.end != 1) {
            return false;
          }
        }

        // ジャンルフィルタ
        if (filter.selectedGenreId != null) {
          if (novel.genreId != filter.selectedGenreId) {
            return false;
          }
        }

        return true;
      }).toList();
    });

    void showFilterSheet() {
      // ジャンル一覧は選択中のサイトのマスタデータを使用する
      final genres =
          defaultNovelSiteRegistry[filter.source ?? NovelSource.narou]!.genres;
      unawaited(
        showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (context) => RankingFilterSheet(
            genres: genres,
            initialShowOnlyOngoing: filter.showOnlyOngoing,
            initialSelectedGenreId: filter.selectedGenreId,
            onApply:
                ({
                  required showOnlyOngoing,
                  required selectedGenreId,
                }) {
                  ref
                      .read(libraryFilterStateProvider.notifier)
                      .setShowOnlyOngoing(value: showOnlyOngoing);
                  ref
                      .read(libraryFilterStateProvider.notifier)
                      .setSelectedGenreId(selectedGenreId);
                },
          ),
        ),
      );
    }

    return DefaultTabController(
      length: 4,
      child: Builder(
        builder: (context) {
          final tabs = DefaultTabController.of(context);
          return ListenableBuilder(
            listenable: tabs,
            // タブの切り替えで本棚の状態は作り直さない。
            child: TabBarView(
              children: [
                Column(
                  children: [
                    Expanded(
                      child: filteredNovelsAsync.when(
                        data: (novels) {
                          if (novels.isEmpty) {
                            // フィルタ適用中の場合はメッセージを変えるなどの配慮も可能だが、
                            // シンプルに「見つかりません」でも良い。
                            // ここでは元のメッセージを維持しつつ、フィルタ時は「条件に一致する小説がありません」とするのが親切。
                            if (libraryNovelsAsync.asData?.value.isNotEmpty ??
                                false) {
                              return const NoveltyEmptyState(
                                icon: Icons.filter_alt_off_outlined,
                                title: '条件に一致する小説がありません',
                                message: '右上の絞り込みを外すと、すべて表示されます',
                              );
                            }
                            return NoveltyEmptyState(
                              icon: Icons.travel_explore,
                              title: 'ライブラリに小説がありません',
                              message: '「見つける」のランキングや検索から、\n'
                                  '気になる作品をライブラリに追加できます',
                              action: FilledButton.icon(
                                icon: const Icon(Icons.explore_outlined),
                                label: const Text('見つけるで探す'),
                                onPressed: () =>
                                    const ExploreRoute().go(context),
                              ),
                            );
                          }
                          return EdgeScrollbar(
                            builder: (context, controller) => ListView.builder(
                              controller: controller,
                              itemCount: novels.length,
                              itemBuilder: (context, index) {
                                final novel = novels[index];

                                // NovelListTileを使用するため、NovelInfoに変換
                                final novelData = novel.toModel();

                                return NovelListTile(
                                  item: novelData,
                                  onLongPress: () {
                                    unawaited(
                                      showDialog<void>(
                                        context: context,
                                        builder: (context) => AlertDialog(
                                          title: const Text('削除の確認'),
                                          content: Text(
                                            '"${novel.title}"をライブラリから削除しますか？',
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.pop(context),
                                              child: const Text('キャンセル'),
                                            ),
                                            TextButton(
                                              onPressed: () async {
                                                await ref
                                                    .read(
                                                      novelRepositoryProvider,
                                                    )
                                                    .removeFromLibrary(
                                                      novel.source,
                                                      novel.workId,
                                                    );
                                                if (context.mounted) {
                                                  Navigator.pop(context);
                                                  ScaffoldMessenger.of(
                                                    context,
                                                  ).showSnackBar(
                                                    const SnackBar(
                                                      content: Text(
                                                        'ライブラリから削除しました',
                                                      ),
                                                    ),
                                                  );
                                                }
                                              },
                                              child: const Text('削除'),
                                            ),
                                          ],
                                        ),
                                      ),
                                    );
                                  },
                                );
                              },
                            ),
                          );
                        },
                        loading: () =>
                            const KoneriLoading(),
                        error: (err, stack) =>
                            Center(child: Text('Error: $err')),
                      ),
                    ),
                  ],
                ),
                const LocalLibraryView(),
                const AllPinsView(),
                const ReadingRecordView(),
              ],
            ),
            builder: (context, child) {
              // Web 検索・絞り込みは Web タブにだけ置く。
              // ローカルには専用の検索欄があるので二重にしない。
              final webTab = tabs.index == 0;
              final showSiteText = webTab &&
                  MediaQuery.sizeOf(context).width >= 480 &&
                  MediaQuery.textScalerOf(context).scale(14) <= 18;
              final scrollTabs = MediaQuery.sizeOf(context).width < 480 &&
                  MediaQuery.textScalerOf(context).scale(14) > 18;
              return Scaffold(
                appBar: AppBar(
                  // 拡大文字でもタブの名前は省略せず、横にスクロールする。
                  bottom: TabBar(
                    isScrollable: scrollTabs,
                    tabAlignment: scrollTabs
                        ? TabAlignment.start
                        : TabAlignment.fill,
                    tabs: const [
                      Tab(text: 'Web小説'),
                      Tab(text: 'ローカル'),
                      // 長押しで挟んだしおり（フォークで追加）
                      Tab(text: 'しおり'),
                      // 読了・評価・タグの記録（フォークで追加）
                      Tab(text: '記録'),
                    ],
                  ),
                  title: showSiteText ? Row(
                    children: [
                      const Text('ライブラリ'),
                      // プロバイダ絞り込み（探索画面と同一のAppBarドロップダウン）
                      // タイトルの残り領域で中央に配置する
                      Expanded(
                        child: Center(
                          child: AppBarSourceDropdown(
                            sources: sources,
                            selected: filter.source,
                            allLabel: 'すべて',
                            onChanged: (source) {
                              ref
                                  .read(libraryFilterStateProvider.notifier)
                                  .setSource(source);
                            },
                          ),
                        ),
                      ),
                    ],
                  ) : const Text(
                    'ライブラリ',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  actions: [
                    if (webTab) ...[
                    if (!showSiteText)
                      PopupMenuButton<String>(
                        tooltip: 'サイトを選択（'
                            '${filter.source?.label ?? 'すべて'}）',
                        icon: const Icon(Icons.language),
                        onSelected: (value) {
                          ref
                              .read(libraryFilterStateProvider.notifier)
                              .setSource(
                                value == 'all'
                                    ? null
                                    : NovelSource.values.byName(value),
                              );
                        },
                        itemBuilder: (_) => [
                          CheckedPopupMenuItem(
                            value: 'all',
                            checked: filter.source == null,
                            child: const Text('すべて'),
                          ),
                          for (final source in sources)
                            CheckedPopupMenuItem(
                              value: source.name,
                              checked: filter.source == source,
                              child: Text(source.label),
                            ),
                        ],
                      ),
                    IconButton(
                      icon: const Icon(Icons.search),
                      tooltip: 'Web小説を検索',
                      onPressed: () {
                        unawaited(
                          showModalBottomSheet<void>(
                            context: context,
                            isScrollControlled: true,
                            useSafeArea: true,
                            builder: (context) => SearchModal(
                              initialQuery: const NovelSearchQuery(),
                              sources: sources,
                              onSearch: (query) {
                                Navigator.pop(context);
                                unawaited(
                                  Navigator.of(context).push(
                                    MaterialPageRoute<void>(
                                      builder: (context) =>
                                          SearchPage(initialQuery: query),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        );
                      },
                    ),
                    IconButton(
                      icon: const Icon(Icons.filter_list),
                      tooltip: 'Web小説を絞り込む',
                      onPressed: showFilterSheet,
                    ),
                    ],
                    // コネリちゃんのヒミツ（フォークで追加）
                    const KoneriButton(),
                    const SizedBox(width: NoveltySpace.xs),
                  ],
                ),
                body: child,
              );
            },
          );
        },
      ),
    );
  }
}
