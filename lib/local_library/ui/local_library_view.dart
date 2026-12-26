/// ローカル本棚の一覧（フォークで追加）。
///
/// 並べ替え・作者でまとめる表示・右端のインデックス・長押しの操作シートを持つ。
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/aozora/aozora_index.dart';
import 'package:novelty/covers/cover_batch_sheet.dart';
import 'package:novelty/covers/cover_sheet.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/koneri_secrets/koneri_loading.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/meta/author_profiles.dart';
import 'package:novelty/local_library/meta/kana_index.dart';
import 'package:novelty/local_library/meta/kanji_reader.dart';
import 'package:novelty/local_library/meta/work_meta_detector.dart';
import 'package:novelty/local_library/meta/work_title.dart';
import 'package:novelty/local_library/ui/local_author_works_page.dart';
import 'package:novelty/local_library/ui/local_bookmarks_page.dart';
import 'package:novelty/local_library/ui/local_import.dart';
import 'package:novelty/local_library/ui/local_maintenance_page.dart';
import 'package:novelty/local_library/ui/local_work_reader_page.dart';
import 'package:novelty/read_aloud/playlist/read_aloud_playlist.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart'
    show charsPerSecondAt;
import 'package:novelty/read_aloud/ui/read_aloud_playlist_sheet.dart';
import 'package:novelty/reading_records/book_tags.dart';
import 'package:novelty/reading_records/reading_journal.dart';
import 'package:novelty/reading_records/ui/book_record_sheet.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/font_family.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:novelty/widgets/indexed_list.dart';
import 'package:novelty/widgets/motion.dart';
import 'package:novelty/widgets/shelf_look.dart';

/// ローカル作品の並び順。
enum LocalSort {
  /// タイトル順。
  title('タイトル順'),

  /// 追加が新しい順。
  added('追加順'),

  /// 最近読んだ順。
  recent('最近読んだ順'),

  /// おすすめ順（最近読んだ・読みかけ・新しく入れた作品を上に）。フォークで追加。
  picks('おすすめ順'),

  /// 文字数が多い順（読み終えるのに時間がかかる順）。フォークで追加。
  longest('文字数が多い順'),

  /// 文字数が少ない順（すぐ読める順）。フォークで追加。
  shortest('文字数が少ない順'),

  /// 読み終えるまでの残りの時間が短い順（読みかけの続きを片付けたいとき）。
  remaining('残りの読書時間が短い順'),

  /// 評価が高い順（付けていない作品は後ろ）。フォークで追加。
  rating('評価が高い順'),

  /// ジャンル順（内容のタグごとにまとめる）。フォークで追加。
  genre('ジャンル順');

  const LocalSort(this.label);

  /// 表示名。
  final String label;
}

/// 作品名の並べ替え用の読み。
///
/// 手で入れた読み仮名を優先し、なければ辞書（[reader]）で漢字を読む。
/// 辞書がなければ作品名そのもの（漢字は「漢」の行に入る）。
String workReading(LocalWork work, KanjiReader? reader) =>
    work.titleReading ?? reader?.read(work.title) ?? work.title;

/// 検索語と並び順を適用した作品一覧を返す。
///
/// 検索は作品名・読み・作者名（名前の変更を反映したもの）に当てる。
/// タイトル順は読みで「# → A〜Z → あ〜わ → 漢」の順に並べる。
List<LocalWork> filterAndSortWorks(
  List<LocalWork> works,
  Map<String, ReadingPosition> positions, {
  required String query,
  required LocalSort sort,
  AuthorProfiles profiles = AuthorProfiles.empty,
  KanjiReader? reader,
  DateTime? now,
  Map<String, JournalEntry> journal = const {},
}) {
  final readings = <String, String>{};
  String readingOf(LocalWork w) =>
      readings[w.id] ??= workReading(w, reader);
  int byTitle(LocalWork a, LocalWork b) =>
      KanaIndex.compare(readingOf(a), readingOf(b));

  // 「#恋愛」のように # で始まる語はタグで絞り込む（ほかの語と組み合わせられる）
  final words = query.trim().split(RegExp(r'\s+'));
  final tagWords = [
    for (final w in words)
      if (w.length > 1 && (w.startsWith('#') || w.startsWith('＃')))
        w.substring(1),
  ];
  final q = [
    for (final w in words)
      if (!(w.length > 1 && (w.startsWith('#') || w.startsWith('＃')))) w,
  ].join(' ').toLowerCase();
  bool hasTags(LocalWork w) {
    final tags = localTagsOf(w, journal[w.id]);
    return tagWords.every((t) => tags.any((tag) => tag.contains(t)));
  }

  bool matches(LocalWork w) {
    if (tagWords.isNotEmpty && !hasTags(w)) return false;
    if (q.isEmpty) return true;
    if (w.title.toLowerCase().contains(q)) return true;
    if (KanaIndex.sortKey(readingOf(w)).contains(KanaIndex.sortKey(q))) {
      return true;
    }
    final author = profiles.effectiveName(w.author);
    return author?.toLowerCase().contains(q) ?? false;
  }

  final result = q.isEmpty && tagWords.isEmpty
      ? [...works]
      : works.where(matches).toList();

  switch (sort) {
    case LocalSort.title:
      result.sort(byTitle);
    case LocalSort.added:
      result.sort((a, b) => b.addedAt.compareTo(a.addedAt));
    case LocalSort.recent:
      // 未読の作品は後ろ（タイトル順）に回す
      result.sort((a, b) {
        final pa = positions[a.id]?.updatedAt;
        final pb = positions[b.id]?.updatedAt;
        if (pa == null && pb == null) return byTitle(a, b);
        if (pa == null) return 1;
        if (pb == null) return -1;
        return pb.compareTo(pa);
      });
    case LocalSort.picks:
      final at = now ?? DateTime.now();
      final scores = {
        for (final w in result) w.id: localPickScore(w, positions[w.id], at),
      };
      result.sort((a, b) {
        final byScore = scores[b.id]!.compareTo(scores[a.id]!);
        return byScore != 0 ? byScore : byTitle(a, b);
      });
    case LocalSort.longest:
      result.sort((a, b) {
        final c = b.charCount.compareTo(a.charCount);
        return c != 0 ? c : byTitle(a, b);
      });
    case LocalSort.shortest:
      result.sort((a, b) {
        final c = a.charCount.compareTo(b.charCount);
        return c != 0 ? c : byTitle(a, b);
      });
    case LocalSort.remaining:
      // 読みかけの作品だけ残りで比べ、ほかは文字数（全部が残り）で比べる
      double left(LocalWork w) {
        final progress = (positions[w.id]?.progress ?? 0).clamp(0.0, 1.0);
        return w.charCount * (1 - progress);
      }

      final lefts = {for (final w in result) w.id: left(w)};
      result.sort((a, b) {
        final c = lefts[a.id]!.compareTo(lefts[b.id]!);
        return c != 0 ? c : byTitle(a, b);
      });
    case LocalSort.rating:
      result.sort((a, b) {
        final ra = journal[a.id]?.rating ?? 0;
        final rb = journal[b.id]?.rating ?? 0;
        return ra != rb ? rb.compareTo(ra) : byTitle(a, b);
      });
    case LocalSort.genre:
      // 内容のタグ（恋愛・ミステリーなど）の名前順、無いものは後ろ
      final genres = {
        for (final w in result)
          w.id: localTagsOf(w, journal[w.id])
              .where(contentTagKeywords.containsKey)
              .firstOrNull,
      };
      result.sort((a, b) {
        final ga = genres[a.id];
        final gb = genres[b.id];
        if (ga != gb) {
          if (ga == null) return 1;
          if (gb == null) return -1;
          return ga.compareTo(gb);
        }
        return byTitle(a, b);
      });
  }
  return result;
}

/// おすすめ順の点数（大きいほど上）。フォークで追加。
///
/// ローカルの作品には人気の順位が無いので、自分の読み方から点を付ける。
/// - 最近読んだほど高い：100点から、1週間ごとに半分になる
/// - 読みかけ（2%〜97%）は 1.5倍、読み終えた作品は 0.3倍
/// - まだ読んでいない作品は、入れたばかりなら30点から、3日ごとに半分になる
double localPickScore(LocalWork work, ReadingPosition? position, DateTime now) {
  double halfLife(DateTime since, double days) {
    final elapsed = now.difference(since).inMinutes / Duration.minutesPerDay;
    return math.pow(0.5, elapsed.clamp(0, 3650) / days).toDouble();
  }

  if (position == null) return 30 * halfLife(work.addedAt, 3);
  var score = 100 * halfLife(position.updatedAt, 7);
  final progress = position.progress;
  if (progress >= 0.97) {
    score *= 0.3;
  } else if (progress > 0.02) {
    score *= 1.5;
  }
  return score;
}

/// ローカルタブの表示単位。
enum LocalViewMode {
  /// 作品ごと。
  works,

  /// 作者ごと。
  authors,
}

/// 作者ごとの作品のまとまり。
class AuthorGroup {
  /// コンストラクタ。
  const AuthorGroup({
    required this.key,
    required this.name,
    required this.works,
    this.reading,
    this.guessedReading,
  });

  /// グループ分けのキー（作者不明は空文字）。
  final String key;

  /// 表示名。
  final String name;

  /// 読み仮名（未設定なら null）。
  final String? reading;

  /// 辞書から推測した読み（読み仮名が未設定のときだけ。推測できなければ null）。
  final String? guessedReading;

  /// 並べ替えに使う読み。
  String get sortText => reading ?? guessedReading ?? name;

  /// この作者の作品。
  final List<LocalWork> works;

  /// 作者不明のグループか。
  bool get isUnknown => key.isEmpty;

  /// 判定された元の作者名（名前の変更前。重複なし）。
  Set<String> get originalAuthors => {
    for (final w in works)
      if (w.author != null) w.author!,
  };

  /// 右端のインデックスの見出し。
  String get indexLabel =>
      isUnknown ? KanaIndex.unknownLabel : KanaIndex.labelOf(sortText);
}

/// 作者不明の作品をまとめるグループの表示名。
const unknownAuthorLabel = '作者不明';

/// 作品を作者ごとにまとめる。
///
/// 名前の変更（[profiles]）を反映し、表記揺れ（全角/半角・空白）は
/// 同じ作者として扱う。読み仮名があればそれで、なければ辞書（[reader]）で
/// 推測した読みで並べ、作者不明は最後に置く。
/// [query] は作者名・読み仮名で絞り込む。
List<AuthorGroup> groupByAuthor(
  List<LocalWork> works, {
  String query = '',
  AuthorProfiles profiles = AuthorProfiles.empty,
  KanjiReader? reader,
}) {
  final byKey = <String, List<LocalWork>>{};
  final names = <String, String>{};
  for (final work in works) {
    final author = profiles.effectiveName(work.author);
    final key = author == null ? '' : WorkMetaDetector.authorKey(author);
    byKey.putIfAbsent(key, () => []).add(work);
    names.putIfAbsent(key, () => author ?? unknownAuthorLabel);
  }

  final q = query.trim().toLowerCase();
  final groups = <AuthorGroup>[];
  for (final entry in byKey.entries) {
    final name = names[entry.key]!;
    final reading = entry.key.isEmpty ? null : profiles.readingOf(name);
    final guessed = entry.key.isEmpty || reading != null
        ? null
        : reader?.read(name);
    final hit =
        q.isEmpty ||
        name.toLowerCase().contains(q) ||
        (reading?.toLowerCase().contains(q) ?? false) ||
        (guessed?.contains(KanaIndex.sortKey(q)) ?? false);
    if (!hit) continue;
    groups.add(
      AuthorGroup(
        key: entry.key,
        name: name,
        reading: reading,
        guessedReading: guessed,
        works: entry.value
          ..sort(
            (a, b) => KanaIndex.compare(
              workReading(a, reader),
              workReading(b, reader),
            ),
          ),
      ),
    );
  }
  return groups..sort((a, b) {
    if (a.isUnknown != b.isUnknown) return a.isUnknown ? 1 : -1;
    return KanaIndex.compare(a.sortText, b.sortText);
  });
}

/// ライブラリ画面の「ローカル」タブ。
class LocalLibraryView extends HookConsumerWidget {
  /// コンストラクタ。
  const LocalLibraryView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final worksAsync = ref.watch(localWorksProvider);
    final positions =
        ref.watch(readingPositionsProvider).value ??
        const <String, ReadingPosition>{};
    final profiles =
        ref.watch(authorProfilesProvider).value ?? AuthorProfiles.empty;
    final query = useState('');
    final searchController = useTextEditingController();
    final searchFocus = useFocusNode();

    void clearSearch() {
      searchController.clear();
      query.value = '';
    }
    final sort = useState(LocalSort.title);
    final viewMode = useState(LocalViewMode.works);
    // 漢字の読みの辞書（読み込み中・失敗時は null で、漢字は「漢」にまとめる）
    final reader = ref.watch(kanjiReaderProvider).value;

    final allWorks = worksAsync.value;
    // 並べ替え・絞り込みは作品数に比例して重い（数万件で目立つ）。
    // - 読書位置は「最近読んだ順・おすすめ順」でしか使わないので、
    //   それ以外の並びでは読書位置が変わっても並べ直さない
    // - 読書位置は読んでいる間ひっきりなしに変わる（この画面は読書画面の下で
    //   生きている）ので、並べ直すのは変化が落ち着いてから
    // - 検索語は打ち終わるまで少し待つ
    final usesPositions =
        sort.value == LocalSort.recent ||
        sort.value == LocalSort.picks ||
        sort.value == LocalSort.remaining;
    // 評価・タグ（並べ替えと #タグ の絞り込みに使う）
    final journal =
        ref.watch(readingJournalProvider).value ??
        const <String, JournalEntry>{};
    final sortPositions = useSettledValue(
      usesPositions ? positions : const <String, ReadingPosition>{},
      const Duration(seconds: 3),
      immediateWhen: !usesPositions,
    );
    final debouncedQuery = useSettledValue(
      query.value,
      const Duration(milliseconds: 250),
      immediateWhen: query.value.isEmpty,
    );
    final works = useMemoized(
      () => allWorks == null
          ? const <LocalWork>[]
          : filterAndSortWorks(
              allWorks,
              sortPositions,
              query: debouncedQuery,
              sort: sort.value,
              profiles: profiles,
              reader: reader,
              journal: journal,
            ),
      [
        allWorks,
        sortPositions,
        debouncedQuery,
        sort.value,
        profiles,
        reader,
        journal,
      ],
    );
    // 同じ作品の版違い（「(2)」付きのコピーや「校正」付き）を1枚にまとめる
    final grouped = useMemoized(
      () => groupWorkVersions(works, readIds: positions.keys.toSet()),
      [works],
    );
    final shown = grouped.heads;
    // おすすめ順のときの順位（グリッドのカードに出す）
    final rankOf = useMemoized(
      () => {for (var i = 0; i < shown.length; i++) shown[i].id: i + 1},
      [shown],
    );
    // 作品を開く（版違いがあれば、どの版かを選んでから）
    Future<void> open(LocalWork work) async {
      final versions = grouped.versions[work.id];
      final chosen = versions == null
          ? work
          : await showWorkVersionsSheet(context, versions, positions);
      if (chosen != null && context.mounted) {
        await openLocalWork(context, chosen);
      }
    }

    final groups = useMemoized(
      () => allWorks == null || viewMode.value != LocalViewMode.authors
          ? const <AuthorGroup>[]
          : groupByAuthor(
              allWorks,
              query: debouncedQuery,
              profiles: profiles,
              reader: reader,
            ),
      [allWorks, debouncedQuery, profiles, reader, viewMode.value],
    );
    final isAuthorMode = viewMode.value == LocalViewMode.authors;
    // 本棚のトップ（続きを聴く・最近追加した作品）は、探していないときだけ出す
    final showHome =
        !isAuthorMode && query.value.isEmpty && (allWorks?.isNotEmpty ?? false);
    final appSettings = ref.watch(settingsProvider).value;
    final look = ref.watch(shelfLookProvider(ShelfPlace.local));
    final screenWidth = MediaQuery.sizeOf(context).width;
    final grid = look.isCover && appSettings != null
        ? GridOptions(
            // 広い画面では、表紙が大きくなりすぎないよう列を足す
            columns: math.max(
              appSettings.localGridColumns.clamp(2, 6),
              screenWidth < 600 ? 2 : shelfColumns(screenWidth, 1),
            ),
            showNames: appSettings.localGridShowNames,
            square: appSettings.localGridSquare,
          )
        : null;

    final toolbar = Padding(
      padding: const EdgeInsets.fromLTRB(
        NoveltySpace.m,
        NoveltySpace.s,
        NoveltySpace.xs,
        0,
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: searchController,
              focusNode: searchFocus,
              decoration: InputDecoration(
                hintText: '題名・作者・#タグ',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: query.value.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '検索をクリア',
                        icon: const Icon(Icons.close),
                        onPressed: clearSearch,
                      ),
                isDense: true,
              ),
              textInputAction: TextInputAction.search,
              onChanged: (value) => query.value = value,
            ),
          ),
          const SizedBox(width: NoveltySpace.xs),
          IconButton.filledTonal(
            icon: const Icon(Icons.add),
            tooltip: 'テキストファイルを取り込む',
            onPressed: () => unawaited(showLocalImportSheet(context, ref)),
          ),
          // よく使うものだけを残し、取り込みや作者の判定は別の画面にまとめた
          PopupMenuButton<String>(
            tooltip: 'その他',
            onSelected: (value) {
              switch (value) {
                case 'playlist':
                  unawaited(showReadAloudPlaylistSheet(context));
                case 'reading':
                  unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LocalBookmarksPage(),
                      ),
                    ),
                  );
                case 'covers':
                  unawaited(showCoverBatchSheet(context));
                case 'display':
                  unawaited(showLocalDisplayDialog(context, ref));
                case 'maintenance':
                  unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => const LocalMaintenancePage(),
                      ),
                    ),
                  );
              }
            },
            itemBuilder: (_) => [
              const PopupMenuItem(
                value: 'playlist',
                child: ListTile(
                  leading: Icon(Icons.queue_music),
                  title: Text('連続再生リスト'),
                ),
              ),
              const PopupMenuItem(
                value: 'reading',
                child: ListTile(
                  leading: Icon(Icons.history),
                  title: Text('読みかけの作品'),
                ),
              ),
              // Android はアプリの中の検索、Windows はブラウザーからの貼り付け
              if (defaultTargetPlatform == TargetPlatform.android ||
                  defaultTargetPlatform == TargetPlatform.windows)
                const PopupMenuItem(
                  value: 'covers',
                  child: ListTile(
                    leading: Icon(Icons.collections_outlined),
                    title: Text('表紙をまとめて選ぶ'),
                  ),
                ),
              const PopupMenuItem(
                value: 'display',
                child: ListTile(
                  leading: Icon(Icons.grid_view_rounded),
                  title: Text('表示の設定'),
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'maintenance',
                child: ListTile(
                  leading: Icon(Icons.inventory_2_outlined),
                  title: Text('取り込みと整理…'),
                ),
              ),
            ],
          ),
        ],
      ),
    );

    final content = Column(
      children: [
        toolbar,
        Expanded(
          child: worksAsync.when(
            loading: () => KoneriLoading(
              skeleton: BookSkeleton(
                grid: look.isCover,
              ),
            ),
            error: (e, _) => Center(child: Text('読み込めませんでした: $e')),
            data: (all) {
              if (all.isEmpty) {
                return NoveltyEmptyState(
                  icon: Icons.auto_stories_outlined,
                  title: 'ローカルの作品はまだありません',
                  message: '端末の TXT・EPUB を本棚に並べます。\n'
                      'フォルダごと選ぶと、まとめて取り込めます',
                  action: FilledButton.icon(
                    icon: const Icon(Icons.add),
                    label: const Text('テキストファイルを取り込む'),
                    onPressed: () =>
                        unawaited(showLocalImportSheet(context, ref)),
                  ),
                );
              }
              final countText = isAuthorMode
                  ? '${groups.length} 人'
                  : '${shown.length} / ${all.length} 件';
              // 一覧の上に置き、一緒に流れるもの（本棚のトップと、並びの切り替え）
              final listHeader = Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (showHome)
                    _ShelfHome(
                      works: all,
                      heads: shown,
                      positions: positions,
                      journal: journal,
                      authorOf: (work) => profiles.effectiveName(work.author),
                      onOpen: (work) => unawaited(openLocalWork(context, work)),
                      onPlay: (work) => unawaited(
                        openLocalWork(context, work, autoPlay: true),
                      ),
                    ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 16, 4),
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: NoveltySpace.s,
                      runSpacing: NoveltySpace.xs,
                      children: [
                        // 作品ごと／作者ごとの表示切り替え
                        SegmentedButton<LocalViewMode>(
                          segments: const [
                            ButtonSegment(
                              value: LocalViewMode.works,
                              label: Text('作品'),
                            ),
                            ButtonSegment(
                              value: LocalViewMode.authors,
                              label: Text('作者'),
                            ),
                          ],
                          selected: {viewMode.value},
                          showSelectedIcon: false,
                          onSelectionChanged: (selection) =>
                              viewMode.value = selection.first,
                        ),
                        if (!isAuthorMode)
                          _SortChip(
                            sort: sort.value,
                            onSelected: (value) => sort.value = value,
                          ),
                        const ShelfLookButton(place: ShelfPlace.local),
                        Text(
                          countText,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                        ),
                      ],
                    ),
                  ),
                ],
              );
              if (isAuthorMode ? groups.isEmpty : shown.isEmpty) {
                return Column(
                  children: [
                    listHeader,
                    Expanded(
                      child: NoveltyEmptyState(
                        icon: Icons.search_off,
                        title: '一致する作品がありません',
                        message: '題名や作者名、タグを変えて探してみましょう。',
                        action: OutlinedButton(
                          onPressed: clearSearch,
                          child: const Text('検索をクリア'),
                        ),
                      ),
                    ),
                  ],
                );
              }
              return Column(
                children: [
                  Expanded(
                    child: isAuthorMode
                        ? _AuthorList(
                            header: listHeader,
                            groups: groups,
                            positions: positions,
                            grid: grid,
                          )
                        : grid != null
                        ? GridIndexedList<LocalWork>(
                            header: listHeader,
                            items: shown,
                            options: grid,
                            showIndex: sort.value == LocalSort.title,
                            labelOf: (work) =>
                                KanaIndex.labelOf(workReading(work, reader)),
                            tileBuilder: (context, work) => _WorkGridTile(
                              work: work,
                              position: positions[work.id],
                              versionCount:
                                  grouped.versions[work.id]?.length ?? 1,
                              showName: grid.showNames,
                              // 正方形や細かい並びでは、帯の文字が入らない
                              look:
                                  grid.square ||
                                      (screenWidth - 48) / grid.columns < 84
                                  ? null
                                  : look,
                              // おすすめ順では、上からの順位を付ける
                              rank: sort.value == LocalSort.picks
                                  ? rankOf[work.id]
                                  : null,
                              onTap: () => unawaited(open(work)),
                              onLongPress: () => unawaited(
                                showLocalWorkActions(context, ref, work),
                              ),
                            ),
                          )
                        : IndexedList(
                            header: listHeader,
                            itemCount: shown.length,
                            // 見出しが意味を持つのはタイトル順のときだけ
                            showIndex: sort.value == LocalSort.title,
                            labelOf: (index) => KanaIndex.labelOf(
                              workReading(shown[index], reader),
                            ),
                            itemBuilder: (context, index) {
                              final work = shown[index];
                              return LocalWorkTile(
                                work: work,
                                position: positions[work.id],
                                versionCount:
                                    grouped.versions[work.id]?.length ?? 1,
                                onTap: () => unawaited(open(work)),
                                onLongPress: () => unawaited(
                                  showLocalWorkActions(context, ref, work),
                                ),
                              );
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyF, control: true):
            searchFocus.requestFocus,
      },
      child: content,
    );
  }
}

/// 並び替えの札（押すと並びの一覧が出る）。
class _SortChip extends StatelessWidget {
  const _SortChip({required this.sort, required this.onSelected});

  final LocalSort sort;
  final ValueChanged<LocalSort> onSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return PopupMenuButton<LocalSort>(
      tooltip: '並び替え',
      initialValue: sort,
      onSelected: onSelected,
      itemBuilder: (_) => [
        for (final s in LocalSort.values)
          PopupMenuItem(value: s, child: Text(s.label)),
      ],
      child: Container(
        constraints: const BoxConstraints(minHeight: 36),
        padding: const EdgeInsets.symmetric(
          horizontal: NoveltySpace.m,
          vertical: NoveltySpace.s,
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.swap_vert, size: 18, color: scheme.primary),
            const SizedBox(width: NoveltySpace.xs),
            Flexible(
              child: Text(
                sort.label,
                maxLines: 1,
                softWrap: false,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurface,
                ),
              ),
            ),
            Icon(
              Icons.arrow_drop_down,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

/// 作者ごとの一覧。
class _AuthorList extends ConsumerWidget {
  const _AuthorList({
    required this.groups,
    required this.positions,
    this.grid,
    this.header,
  });

  final List<AuthorGroup> groups;
  final Map<String, ReadingPosition> positions;
  final GridOptions? grid;
  final Widget? header;

  void _open(BuildContext context, AuthorGroup group) {
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => LocalAuthorWorksPage(
            authorKey: group.key,
            authorName: group.name,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final gridOptions = grid;
    if (gridOptions != null) {
      return GridIndexedList<AuthorGroup>(
        header: header,
        items: groups,
        options: gridOptions,
        labelOf: (group) => group.indexLabel,
        tileBuilder: (context, group) => _GridTile(
          icon: group.isUnknown ? Icons.help_outline : Icons.person_outline,
          title: gridOptions.showNames ? group.name : null,
          subtitle: gridOptions.showNames
              ? '${group.works.length} 作品'
              : null,
          onTap: () => _open(context, group),
          onLongPress: group.isUnknown
              ? null
              : () => unawaited(showEditAuthorDialog(context, ref, group)),
        ),
      );
    }
    return IndexedList(
      header: header,
      itemCount: groups.length,
      labelOf: (index) => groups[index].indexLabel,
      itemBuilder: (context, index) {
        final group = groups[index];
        final readCount = group.works
            .where((w) => positions.containsKey(w.id))
            .length;
        final reading = group.reading;
        final counts = readCount == 0
            ? '${group.works.length} 作品'
            : '${group.works.length} 作品・読みかけ $readCount';
        return ListTile(
          leading: Icon(
            group.isUnknown ? Icons.help_outline : Icons.person_outline,
          ),
          title: Text(group.name),
          subtitle: Text(reading == null ? counts : '$reading・$counts'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => unawaited(
            Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => LocalAuthorWorksPage(
                  authorKey: group.key,
                  authorName: group.name,
                ),
              ),
            ),
          ),
          onLongPress: group.isUnknown
              ? null
              : () => unawaited(showEditAuthorDialog(context, ref, group)),
        );
      },
    );
  }
}

/// グリッド表示の設定。
class GridOptions {
  /// コンストラクタ。
  const GridOptions({
    required this.columns,
    required this.showNames,
    required this.square,
  });

  /// 列数。
  final int columns;

  /// 名前を表示するか。
  final bool showNames;

  /// 各マスを正方形にするか。
  final bool square;
}

/// 右端のインデックス付きのグリッド。
///
/// インデックスで飛べるよう、1行ずつを [IndexedList] の項目として並べる
/// （見出しが行の途中から始まる場合は、その行へ飛ぶ）。
class GridIndexedList<T> extends StatelessWidget {
  /// コンストラクタ。
  const GridIndexedList({
    required this.items,
    required this.options,
    required this.labelOf,
    required this.tileBuilder,
    this.showIndex = true,
    this.header,
    super.key,
  });

  /// 一覧の上に置き、一緒に流れるもの。
  final Widget? header;

  /// 並べる項目。
  final List<T> items;

  /// グリッドの設定。
  final GridOptions options;

  /// 項目の見出し。
  final String Function(T item) labelOf;

  /// マスを作る。
  final Widget Function(BuildContext context, T item) tileBuilder;

  /// インデックスを表示するか。
  final bool showIndex;

  @override
  Widget build(BuildContext context) {
    final columns = options.columns;
    final rowCount = (items.length + columns - 1) ~/ columns;
    return IndexedList(
      itemCount: rowCount,
      showIndex: showIndex,
      header: header,
      labelOf: (row) => labelOf(items[row * columns]),
      itemBuilder: (context, row) {
        final start = row * columns;
        return ShelfRow(
          columns: columns,
          children: [
            for (final item in items.skip(start).take(columns))
              if (options.square)
                AspectRatio(aspectRatio: 1, child: tileBuilder(context, item))
              else
                tileBuilder(context, item),
          ],
        );
      },
    );
  }
}

/// グリッドの1マス（アイコン＋名前）。
class _GridTile extends StatelessWidget {
  const _GridTile({
    required this.icon,
    required this.onTap,
    this.title,
    this.subtitle,
    this.iconColor,
    this.progress,
    this.onLongPress,
  });

  final IconData icon;
  final Color? iconColor;
  final String? title;
  final String? subtitle;
  final double? progress;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleText = title;
    final subtitleText = subtitle;
    final progressValue = progress;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 32, color: iconColor),
              if (titleText != null) ...[
                const SizedBox(height: 6),
                Text(
                  titleText,
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
              if (subtitleText != null)
                Text(
                  subtitleText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              if (progressValue != null) ...[
                const SizedBox(height: 4),
                LinearProgressIndicator(value: progressValue),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// 作品のグリッドのマス。
class _WorkGridTile extends ConsumerWidget {
  const _WorkGridTile({
    required this.work,
    required this.position,
    required this.showName,
    required this.onTap,
    required this.onLongPress,
    this.look,
    this.rank,
    this.versionCount = 1,
  });

  /// 見せ方。null なら、題名を絵に重ねるだけの小さな表紙。
  final ShelfLook? look;

  final LocalWork work;
  final ReadingPosition? position;
  final bool showName;
  final int? rank;
  final int versionCount;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profiles =
        ref.watch(authorProfilesProvider).value ?? AuthorProfiles.empty;
    final pos = position;
    if (!showName) {
      return _GridTile(
        icon: pos == null ? Icons.description_outlined : Icons.bookmark,
        iconColor: pos == null ? null : Theme.of(context).colorScheme.primary,
        progress: pos?.progress,
        onTap: onTap,
        onLongPress: onLongPress,
      );
    }
    // 名前を出すときは文庫本の表紙にする（色は作者ごと。フォークで変更）
    final author = profiles.effectiveName(work.author);
    final progress = pos?.progress;
    // 読了は自分で印を付けたものだけ（最後まで読んだだけなら「最後まで」）
    final entry = ref.watch(
      readingJournalProvider.select((v) => v.value?[work.id]),
    );
    final finished = entry?.finished ?? false;
    final percent = '${((progress ?? 0) * 100).round()}%';
    final shelfLook = look;
    if (shelfLook != null) {
      final rating = entry?.rating;
      return ShelfCover(
        look: shelfLook,
        title: displayTitleOf(work.title),
        author: author,
        colorSeed: 'local:${author ?? ''}',
        coverKey: CustomCovers.localKey(work.id),
        rank: rank,
        // 未読は読む時間、読みかけは進み具合
        note: finished
            ? '読了'
            : pos != null
            ? percent
            : work.charCount > 0
            ? aozoraShortTime(work.charCount)
            : null,
        mark: rating == null ? null : '★$rating',
        thickness: bookThickness(work.charCount),
        progress: finished || pos == null ? null : progress,
        spoken: [
          formatCharCount(work.charCount),
          readingTimeLabel(work.charCount),
          if (finished) '読了',
          if (versionCount > 1) '$versionCount版',
        ],
        onTap: onTap,
        onLongPress: onLongPress,
      );
    }
    return BookCover(
      title: displayTitleOf(work.title),
      colorSeed: 'local:${author ?? ''}',
      coverKey: CustomCovers.localKey(work.id),
      author: author,
      rank: rank,
      rating: entry?.rating,
      // 未読の本に「未読」と書くと全部の表紙に並んでうるさいので、何も出さない
      status: finished
          ? '読了'
          : pos == null
          ? null
          : (progress ?? 0) >= 0.97
          ? '最後まで'
          : '読みかけ $percent',
      details: [
        formatCharCount(work.charCount),
        // 読み終えるまでの目安（読みかけなら残りの分）
        readingTimeLabel(
          finished || pos == null
              ? work.charCount
              : (work.charCount * (1 - (progress ?? 0))).round(),
          compact: true,
        ),
        if (versionCount > 1) '$versionCount版',
      ].join('・'),
      progress: finished || pos == null ? null : progress,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

/// ローカル作品一覧の表示設定ダイアログ（リスト／グリッド、列数など）。
Future<void> showLocalDisplayDialog(BuildContext context, WidgetRef ref) {
  return showDialog<void>(
    context: context,
    builder: (_) => const _LocalDisplayDialog(),
  );
}

class _LocalDisplayDialog extends HookConsumerWidget {
  const _LocalDisplayDialog();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.read(settingsProvider).value;
    final look = ref.read(shelfLookProvider(ShelfPlace.local));
    final grid = useState(look.isCover);
    final columns = useState((current?.localGridColumns ?? 3).clamp(2, 6));
    final showNames = useState(current?.localGridShowNames ?? true);
    final square = useState(current?.localGridSquare ?? false);

    return AlertDialog(
      title: const Text('表示の設定'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SegmentedButton<bool>(
              segments: const [
                ButtonSegment(
                  value: false,
                  label: Text('リスト'),
                  icon: Icon(Icons.view_list),
                ),
                ButtonSegment(
                  value: true,
                  label: Text('グリッド'),
                  icon: Icon(Icons.grid_view),
                ),
              ],
              selected: {grid.value},
              showSelectedIcon: false,
              onSelectionChanged: (v) => grid.value = v.first,
            ),
            if (grid.value) ...[
              const SizedBox(height: 12),
              Text('列数: ${columns.value}'),
              Slider(
                value: columns.value.toDouble(),
                min: 2,
                max: 6,
                divisions: 4,
                label: '${columns.value}',
                onChanged: (v) => columns.value = v.round(),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('名前を表示'),
                value: showNames.value,
                onChanged: (v) => showNames.value = v ?? true,
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('正方形'),
                value: square.value,
                onChanged: (v) => square.value = v ?? false,
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: () async {
            Navigator.pop(context);
            if (grid.value != look.isCover) {
              ref
                  .read(shelfLookProvider(ShelfPlace.local).notifier)
                  .select(grid.value ? ShelfLook.band : ShelfLook.list);
            }
            try {
              await ref
                  .read(settingsProvider.notifier)
                  .setLocalGrid(
                    enabled: grid.value,
                    columns: columns.value,
                    showNames: showNames.value,
                    square: square.value,
                  );
            } on Exception catch (e) {
              debugPrint('Failed to save grid settings: $e');
            }
          },
          child: const Text('確認'),
        ),
      ],
    );
  }
}

/// 作者の名前・読み仮名の編集ダイアログ。
///
/// 保存した名前を返す（キャンセルなら null）。
/// 名前の変更はその作者の全作品に反映され、再判定しても失われない。
Future<String?> showEditAuthorDialog(
  BuildContext context,
  WidgetRef ref,
  AuthorGroup group,
) async {
  final result = await showDialog<(String, String)>(
    context: context,
    builder: (_) => _EditAuthorDialog(group: group),
  );
  if (result == null) return null;
  final (name, reading) = result;
  await ref
      .read(authorProfilesProvider.notifier)
      .edit(
        originalAuthors: group.originalAuthors,
        newName: name,
        reading: reading,
      );
  return name.trim();
}

class _EditAuthorDialog extends HookWidget {
  const _EditAuthorDialog({required this.group});

  final AuthorGroup group;

  @override
  Widget build(BuildContext context) {
    final name = useTextEditingController(text: group.name);
    final reading = useTextEditingController(text: group.reading ?? '');
    useListenable(name);
    final nameEmpty = name.text.trim().isEmpty;

    return AlertDialog(
      title: const Text('作者を編集'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: InputDecoration(
                labelText: '作者名',
                errorText: nameEmpty ? '作者名を入力してください' : null,
                helperText: '他の作者と同じ名前にすると1人にまとまります',
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reading,
              decoration: InputDecoration(
                labelText: '読み仮名',
                hintText: group.guessedReading,
                helperText: group.guessedReading == null
                    ? '入れると右端の「あ〜わ」の正しい行に並びます'
                    : '空欄なら薄字の推測した読みで並びます。'
                          '違っていたら入れ直してください',
                helperMaxLines: 2,
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: nameEmpty
              ? null
              : () => Navigator.pop(context, (name.text, reading.text)),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// 作品の長押しメニュー（作者・作品名の修正、自動判定に戻す、削除）。
Future<void> showLocalWorkActions(
  BuildContext context,
  WidgetRef ref,
  LocalWork work,
) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: Text(
              work.title,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
            subtitle: Text(work.fileName),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.auto_stories_outlined),
            title: const Text('記録（読了・評価・メモ・タグ）'),
            onTap: () {
              Navigator.pop(sheetContext);
              unawaited(showLocalRecordSheet(context, ref, work));
            },
          ),
          _PlaylistToggleTile(work: work, sheetContext: sheetContext),
          ListTile(
            leading: const Icon(Icons.image_outlined),
            title: const Text('表紙を変える'),
            onTap: () {
              Navigator.pop(sheetContext);
              final author =
                  (ref.read(authorProfilesProvider).value ??
                          AuthorProfiles.empty)
                      .effectiveName(work.author);
              unawaited(
                showCoverSheet(
                  context,
                  coverKey: CustomCovers.localKey(work.id),
                  title: displayTitleOf(work.title),
                  author: author,
                  colorSeed: 'local:${author ?? ''}',
                ),
              );
            },
          ),
          ListTile(
            leading: const Icon(Icons.edit_outlined),
            title: const Text('作者・作品名を修正'),
            onTap: () async {
              Navigator.pop(sheetContext);
              await showEditWorkMetaDialog(context, ref, work);
            },
          ),
          if (work.manualMeta)
            ListTile(
              leading: const Icon(Icons.auto_fix_high),
              title: const Text('自動判定に戻す'),
              subtitle: const Text('手で直した内容を取り消し、ルールで読み取り直します'),
              onTap: () async {
                Navigator.pop(sheetContext);
                await ref.read(localWorksProvider.notifier).resetMeta(work.id);
              },
            ),
          ListTile(
            leading: const Icon(Icons.delete_outline),
            title: const Text('削除'),
            onTap: () async {
              Navigator.pop(sheetContext);
              await confirmDeleteLocalWork(context, ref, work);
            },
          ),
        ],
      ),
    ),
  );
}

/// 作品を連続再生リストに入れる・外す項目。
class _PlaylistToggleTile extends ConsumerWidget {
  const _PlaylistToggleTile({required this.work, required this.sheetContext});

  final LocalWork work;
  final BuildContext sheetContext;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ids = ref.watch(readAloudPlaylistProvider).value ?? const [];
    final inList = ids.contains(work.id);
    final notifier = ref.read(readAloudPlaylistProvider.notifier);
    return ListTile(
      leading: Icon(inList ? Icons.playlist_remove : Icons.playlist_add),
      title: Text(inList ? '連続再生リストから外す' : '連続再生リストに追加'),
      subtitle: inList ? null : Text('いま${ids.length}作品・読み上げで順に流します'),
      onTap: () {
        Navigator.pop(sheetContext);
        unawaited(inList ? notifier.remove(work.id) : notifier.add(work.id));
      },
    );
  }
}

/// 作者・作品名の修正ダイアログ。保存すると再判定の対象外になる。
Future<void> showEditWorkMetaDialog(
  BuildContext context,
  WidgetRef ref,
  LocalWork work,
) async {
  final guessed = ref.read(kanjiReaderProvider).value?.read(work.title);
  final result = await showDialog<(String, String, String)>(
    context: context,
    builder: (_) => _EditWorkMetaDialog(work: work, guessedReading: guessed),
  );
  if (result == null) return;
  final (title, author, reading) = result;
  await ref
      .read(localWorksProvider.notifier)
      .editMeta(
        work.id,
        title: title,
        author: author,
        titleReading: reading,
      );
}

class _EditWorkMetaDialog extends HookWidget {
  const _EditWorkMetaDialog({required this.work, this.guessedReading});

  final LocalWork work;

  // 辞書から推測した作品名の読み（入力欄の薄字に出す）
  final String? guessedReading;

  @override
  Widget build(BuildContext context) {
    final title = useTextEditingController(text: work.title);
    final author = useTextEditingController(text: work.author ?? '');
    final reading = useTextEditingController(text: work.titleReading ?? '');
    useListenable(title);
    final titleEmpty = title.text.trim().isEmpty;

    return AlertDialog(
      title: const Text('作者・作品名を修正'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: title,
              decoration: InputDecoration(
                labelText: '作品名',
                errorText: titleEmpty ? '作品名を入力してください' : null,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reading,
              decoration: InputDecoration(
                labelText: '作品名の読み仮名',
                hintText: guessedReading,
                helperText: '空欄なら辞書で推測した読みで並びます',
                helperMaxLines: 2,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: author,
              decoration: const InputDecoration(
                labelText: '作者',
                helperText: '空欄にすると「作者不明」になります',
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: titleEmpty
              ? null
              : () => Navigator.pop(
                  context,
                  (title.text, author.text, reading.text),
                ),
          child: const Text('保存'),
        ),
      ],
    );
  }
}

/// ローカル作品の削除を確認し、承認されたら削除する。
Future<void> confirmDeleteLocalWork(
  BuildContext context,
  WidgetRef ref,
  LocalWork work,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('削除の確認'),
      content: Text('"${work.title}"をローカルライブラリから削除しますか？\n'
          'しおりも削除されます（元のファイルは残ります）。'),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('キャンセル'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('削除'),
        ),
      ],
    ),
  );
  if (confirmed != true) return;
  await ref.read(localWorksProvider.notifier).delete({work.id});
  if (context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('削除しました')));
  }
}

/// ローカル作品の1行表示。
class LocalWorkTile extends ConsumerWidget {
  /// コンストラクタ。
  const LocalWorkTile({
    required this.work,
    required this.position,
    required this.onTap,
    this.onLongPress,
    this.showLastRead = false,
    this.showAuthor = true,
    this.trailing,
    this.versionCount = 1,
    super.key,
  });

  /// 作品。
  final LocalWork work;

  /// 版違いの数（まとめて1行にしているとき）。
  final int versionCount;

  /// 読書位置（未読なら null）。
  final ReadingPosition? position;

  /// タップ時の処理。
  final VoidCallback onTap;

  /// 長押し時の処理。
  final VoidCallback? onLongPress;

  /// 最終閲覧日時を表示するか。
  final bool showLastRead;

  /// 作者名を表示するか（作者別の画面では不要）。
  final bool showAuthor;

  /// 右端に置くウィジェット（削除ボタンなど）。
  final Widget? trailing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final pos = position;
    final profiles =
        ref.watch(authorProfilesProvider).value ?? AuthorProfiles.empty;
    final author = profiles.effectiveName(work.author);
    final details = [
      if (showAuthor && author != null) author,
      if (work.manualMeta) '手修正',
      if (versionCount > 1) '$versionCount版',
      formatCharCount(work.charCount),
      if (pos != null) '${(pos.progress * 100).round()}%',
      if (pos != null && showLastRead) formatDateTime(pos.updatedAt),
    ].join('・');

    return ListTile(
      leading: BookSpine(
        title: displayTitleOf(work.title),
        colorSeed: 'local:${author ?? ''}',
        coverKey: CustomCovers.localKey(work.id),
        progress: pos?.progress,
      ),
      title: Text(
        displayTitleOf(work.title),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(details),
        ],
      ),
      trailing: trailing,
      onTap: onTap,
      onLongPress: onLongPress,
    );
  }
}

/// 文字数を「1.2万字」のように整形する。
String formatCharCount(int count) {
  if (count >= 10000) return '${(count / 10000).toStringAsFixed(1)}万字';
  return '$count字';
}

/// 日時を `YYYY/MM/DD HH:mm` 形式に整形する。
String formatDateTime(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  final date = '${t.year}/${two(t.month)}/${two(t.day)}';
  return '$date ${two(t.hour)}:${two(t.minute)}';
}

/// [value] が変わってから [delay] のあいだ変化が無ければ、新しい値を返す
/// （それまでは前の値）。フォークで追加。
///
/// [immediateWhen] が true のときは待たずにすぐ新しい値を返す
/// （検索語を消したときなど、待たせたくない場合）。
T useSettledValue<T>(T value, Duration delay, {bool immediateWhen = false}) {
  final settled = useRef<T>(value);
  // 待ち終わったら画面を作り直すための合図
  final tick = useState(0);
  // すぐ返す場合は、ref に入れるだけ（作り直しは起こさない）
  if (immediateWhen) settled.value = value;
  useEffect(() {
    if (immediateWhen || identical(settled.value, value)) return null;
    final timer = Timer(delay, () {
      settled.value = value;
      tick.value++;
    });
    return timer.cancel;
  }, [value, immediateWhen]);
  return settled.value;
}

/// 版違いの中から、どれを開くか選ぶ（フォークで追加）。
Future<LocalWork?> showWorkVersionsSheet(
  BuildContext context,
  List<LocalWork> versions,
  Map<String, ReadingPosition> positions,
) {
  return showModalBottomSheet<LocalWork>(
    context: context,
    useSafeArea: true,
    builder: (sheetContext) {
      final theme = Theme.of(sheetContext);
      return SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text(
                '${displayTitleOf(versions.first.title)}（${versions.length}版）',
                style: theme.textTheme.titleMedium,
              ),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  for (final work in versions)
                    LocalWorkTile(
                      work: work,
                      position: positions[work.id],
                      showAuthor: false,
                      onTap: () => Navigator.pop(sheetContext, work),
                      // 版の見分けには、元のファイル名がいちばん確か
                      trailing: SizedBox(
                        width: 96,
                        child: Text(
                          work.fileName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// 本棚のトップ（続きを聴く・最近追加した作品）。
class _ShelfHome extends HookWidget {
  const _ShelfHome({
    required this.works,
    required this.heads,
    required this.positions,
    required this.journal,
    required this.authorOf,
    required this.onOpen,
    required this.onPlay,
  });

  final List<LocalWork> works;

  // 版違いを1つにまとめた一覧（「最近追加した作品」に同じ本を並べない）
  final List<LocalWork> heads;
  final Map<String, ReadingPosition> positions;
  final Map<String, JournalEntry> journal;
  final String? Function(LocalWork work) authorOf;
  final ValueChanged<LocalWork> onOpen;
  final ValueChanged<LocalWork> onPlay;

  @override
  Widget build(BuildContext context) {
    // 続き：最後に読んだ・聴いた本（読み終えた印のもの・最後まで行ったものは除く）
    final current = useMemoized(() {
      ({LocalWork work, ReadingPosition pos})? latest;
      for (final work in works) {
        final pos = positions[work.id];
        if (pos == null || pos.progress >= 0.97) continue;
        if (journal[work.id]?.finished ?? false) continue;
        if (latest == null || pos.updatedAt.isAfter(latest.pos.updatedAt)) {
          latest = (work: work, pos: pos);
        }
      }
      return latest;
    }, [works, positions, journal]);
    // 本が多いと並べ替えが重いので、本棚が変わったときだけ並べ直す
    final recent = useMemoized(
      () => ([...heads]..sort((a, b) => b.addedAt.compareTo(a.addedAt)))
          .take(12)
          .toList(),
      [heads],
    );
    final continueCard = current == null
        ? null
        : _ContinueCard(
            work: current.work,
            position: current.pos,
            author: authorOf(current.work),
            onOpen: () => onOpen(current.work),
            onPlay: () => onPlay(current.work),
          );
    final theme = Theme.of(context);
    final scale = MediaQuery.textScalerOf(context);
    const coverWidth = 88.0;
    final recentShelf = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const NoveltySectionTitle('最近追加した作品'),
        SizedBox(
          height: coverWidth / bookCoverAspectRatio +
              scale.scale(13) * 1.5 +
              scale.scale(11) * 1.5 +
              NoveltySpace.l,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.only(bottom: NoveltySpace.s),
            itemCount: recent.length,
            separatorBuilder: (_, _) => const SizedBox(width: NoveltySpace.m),
            itemBuilder: (context, i) {
              final work = recent[i];
              final author = authorOf(work);
              final title = displayTitleOf(work.title);
              return SizedBox(
                width: coverWidth,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    BookCover(
                      dense: true,
                      title: title,
                      author: author,
                      colorSeed: 'local:${author ?? ''}',
                      coverKey: CustomCovers.localKey(work.id),
                      progress: positions[work.id]?.progress,
                      onTap: () => onOpen(work),
                    ),
                    const SizedBox(height: NoveltySpace.xs),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontSize: 13,
                        height: 1.25,
                      ),
                    ),
                    if (author != null)
                      Text(
                        author,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurfaceVariant,
                          fontSize: 11,
                          height: 1.25,
                        ),
                      ),
                  ],
                ),
              );
            },
          ),
        ),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        NoveltySpace.l,
        NoveltySpace.m,
        // 右端の索引やバーの分の余白がもうある
        NoveltySpace.xs,
        0,
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final sideBySide = constraints.maxWidth >= 820 &&
              MediaQuery.textScalerOf(context).scale(14) <= 18;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (sideBySide && continueCard != null)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(flex: 4, child: continueCard),
                    const SizedBox(width: NoveltySpace.xl),
                    Expanded(flex: 6, child: recentShelf),
                  ],
                )
              else ...[
                if (continueCard != null) ...[
                  continueCard,
                  const SizedBox(height: NoveltySpace.l),
                ],
                recentShelf,
              ],
              const SizedBox(height: NoveltySpace.m),
              const NoveltySectionTitle('すべての本'),
            ],
          );
        },
      ),
    );
  }
}

/// 「続きを聴く」の大きな札（暗い舞台の上に、表紙・題名・進み具合・再生）。
class _ContinueCard extends StatelessWidget {
  const _ContinueCard({
    required this.work,
    required this.position,
    required this.author,
    required this.onOpen,
    required this.onPlay,
  });

  final LocalWork work;
  final ReadingPosition position;
  final String? author;
  final VoidCallback onOpen;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final seed = 'local:${author ?? ''}';
    final progress = position.progress.clamp(0.0, 1.0);
    // 残り時間は、ふつうの速さで聴いたときの目安
    final remainingChars = (work.charCount * (1 - progress)).round();
    final minutes = (remainingChars / charsPerSecondAt(0.5) / 60).ceil();
    final remaining = minutes < 60
        ? '$minutes分'
        : '${minutes ~/ 60}時間${minutes % 60 == 0 ? '' : '${minutes % 60}分'}';
    final authorText = author;
    return Material(
      color: NoveltyStage.surface,
      borderRadius: BorderRadius.circular(NoveltyRadius.l),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
        child: Ink(
          decoration: BoxDecoration(
            gradient: NoveltyStage.spotlight(seed),
            borderRadius: BorderRadius.circular(NoveltyRadius.l),
            border: Border.all(
              color: NoveltyStage.accent.withValues(alpha: 0.24),
            ),
          ),
          padding: const EdgeInsets.all(NoveltySpace.m),
          child: Row(
            children: [
              SizedBox(
                width: 76,
                child: BookCover(
                  dense: true,
                  title: displayTitleOf(work.title),
                  author: authorText,
                  colorSeed: seed,
                  coverKey: CustomCovers.localKey(work.id),
                  progress: progress,
                  onTap: onOpen,
                ),
              ),
              const SizedBox(width: NoveltySpace.m),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '読書の続き',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: NoveltyStage.accent,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.7,
                      ),
                    ),
                    const SizedBox(height: NoveltySpace.xs),
                    Text(
                      displayTitleOf(work.title),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        color: NoveltyStage.text,
                        fontFamily: novelBodyFontFamily,
                        fontSize: 19,
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                    if (authorText != null)
                      Text(
                        authorText,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: NoveltyStage.textDim,
                        ),
                      ),
                    const SizedBox(height: NoveltySpace.s),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 3,
                        color: NoveltyStage.accent,
                        backgroundColor: NoveltyStage.surfaceHigh,
                      ),
                    ),
                    const SizedBox(height: NoveltySpace.xs),
                    Text(
                      '${(progress * 100).round()}%・残り 約$remaining',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: NoveltyStage.textDim,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                    TextButton.icon(
                      onPressed: onOpen,
                      style: TextButton.styleFrom(
                        foregroundColor: NoveltyStage.text,
                        padding: const EdgeInsets.symmetric(
                          horizontal: NoveltySpace.xs,
                        ),
                      ),
                      icon: const Icon(Icons.menu_book_outlined, size: 18),
                      label: const Text('読む'),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: NoveltySpace.s),
              SizedBox.square(
                dimension: 48,
                child: IconButton.filled(
                  iconSize: 27,
                  style: IconButton.styleFrom(
                    backgroundColor: NoveltyStage.accent,
                    foregroundColor: NoveltyStage.onAccent,
                  ),
                  tooltip: '続きから聴く',
                  icon: const Icon(Icons.play_arrow_rounded),
                  onPressed: onPlay,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
