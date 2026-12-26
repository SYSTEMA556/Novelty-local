import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/aozora/aozora_catalog.dart';
import 'package:novelty/aozora/aozora_index.dart';
import 'package:novelty/aozora/aozora_providers.dart';
import 'package:novelty/aozora/aozora_view.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/koneri_secrets/koneri_loading.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/local_library/ui/local_library_view.dart';
import 'package:novelty/local_library/ui/local_work_reader_page.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:novelty/widgets/choice_picker.dart';
import 'package:novelty/widgets/indexed_list.dart';
import 'package:novelty/widgets/motion.dart';

/// 青空文庫の画面を開く（フォークで追加）。
Future<void> openAozoraPage(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(builder: (_) => const AozoraPage()),
);

/// 青空文庫だけの画面（本棚の「＋」から開く）。
class AozoraPage extends StatelessWidget {
  /// コンストラクタ。
  const AozoraPage({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('青空文庫'),
      actions: const [AozoraRefreshButton()],
    ),
    body: const AozoraBrowser(),
  );
}

/// 作品の一覧を新しくするボタン。
class AozoraRefreshButton extends ConsumerStatefulWidget {
  /// コンストラクタ。
  const AozoraRefreshButton({super.key});

  @override
  ConsumerState<AozoraRefreshButton> createState() =>
      _AozoraRefreshButtonState();
}

class _AozoraRefreshButtonState extends ConsumerState<AozoraRefreshButton> {
  bool _refreshing = false;

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    var message = '作品の一覧を新しくしました';
    try {
      await ref.read(aozoraCatalogProvider.notifier).refresh();
    } on Object catch (e) {
      debugPrint('青空文庫の一覧を新しくできませんでした: $e');
      message = aozoraErrorMessage(e);
    }
    if (!mounted) return;
    setState(() => _refreshing = false);
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => IconButton(
    icon: _refreshing
        ? const SizedBox.square(
            dimension: 20,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : const Icon(Icons.refresh),
    tooltip: '作品の一覧を新しくする',
    onPressed: _refreshing || !ref.watch(aozoraCatalogProvider).hasValue
        ? null
        : () => unawaited(_refresh()),
  );
}

/// 青空文庫の作品を探して、読む・本棚に入れる所。
class AozoraBrowser extends ConsumerStatefulWidget {
  /// コンストラクタ。
  const AozoraBrowser({super.key});

  @override
  ConsumerState<AozoraBrowser> createState() => _AozoraBrowserState();
}

class _AozoraBrowserState extends ConsumerState<AozoraBrowser> {
  // 最初に見せる作者（押すとその作者で探す）
  static const _authors = [
    '夏目漱石',
    '芥川龍之介',
    '太宰治',
    '宮沢賢治',
    '江戸川乱歩',
    '夢野久作',
    '中島敦',
    '森鴎外',
    '坂口安吾',
    '泉鏡花',
  ];

  final _query = TextEditingController();
  bool _modernOnly = false;
  Timer? _typing;

  // 同じ条件では探し直さない（受け取り中の印が変わるだけで描き直すため）
  Object? _searched;
  List<AozoraWork> _found = const [];

  @override
  void initState() {
    super.initState();
    // ほかのサイトを見て戻ったときも、探していた言葉から続ける
    _query.text = ref.read(aozoraViewProvider).query;
  }

  @override
  void dispose() {
    _typing?.cancel();
    _query.dispose();
    super.dispose();
  }

  List<AozoraWork> _search(
    AozoraCatalog catalog,
    AozoraIndex index,
    AozoraView view,
  ) {
    final condition = (
      catalog,
      index,
      view.query,
      view.sort,
      view.length,
      _modernOnly,
    );
    if (_searched != condition) {
      _searched = condition;
      _found = view.sort.apply([
        for (final work in catalog.search(view.query, modernOnly: _modernOnly))
          if (view.length.contains(index.lengthOf(work.id))) work,
      ], index);
    }
    return _found;
  }

  void _searchFor(String text) {
    _typing?.cancel();
    _query.text = text;
    ref.read(aozoraViewProvider.notifier).setQuery(text);
  }

  // 打っている途中では探さず、手が止まってから探す
  void _onTyped(String text) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 200), () {
      if (mounted) ref.read(aozoraViewProvider.notifier).setQuery(text);
    });
  }

  Future<void> _pickSort(BuildContext anchor, AozoraSort current) async {
    final sort = await showChoicePicker<AozoraSort>(
      anchor,
      title: '並び替え',
      selected: current,
      choices: [
        for (final sort in AozoraSort.values)
          Choice(
            value: sort,
            icon: switch (sort) {
              AozoraSort.newest => Icons.fiber_new_outlined,
              AozoraSort.popular => Icons.trending_up,
              AozoraSort.shortest => Icons.coffee_outlined,
              AozoraSort.longest => Icons.menu_book_outlined,
              AozoraSort.title => Icons.sort_by_alpha,
              AozoraSort.author => Icons.person_outline,
            },
            label: sort.label,
            description: sort.description,
          ),
      ],
    );
    if (sort != null && mounted) {
      ref.read(aozoraViewProvider.notifier).setSort(sort);
    }
  }

  static IconData _iconOf(AozoraLook look) => switch (look) {
    AozoraLook.list => Icons.view_list,
    AozoraLook.band => Icons.grid_view,
    AozoraLook.quiet => Icons.crop_portrait,
    AozoraLook.plain => Icons.image_outlined,
  };

  Future<void> _pickLook(BuildContext anchor, AozoraLook current) async {
    final look = await showChoicePicker<AozoraLook>(
      anchor,
      title: '見せ方',
      selected: current,
      choices: [
        for (final look in AozoraLook.values)
          Choice(
            value: look,
            icon: _iconOf(look),
            label: look.label,
            description: look.description,
          ),
      ],
    );
    if (look != null && mounted) {
      ref.read(aozoraViewProvider.notifier).setLook(look);
    }
  }

  Future<void> _pickLength(BuildContext anchor, AozoraLength current) async {
    final length = await showChoicePicker<AozoraLength>(
      anchor,
      title: '文章量（時間は黙読の目安）',
      selected: current,
      choices: [
        for (final length in AozoraLength.values)
          Choice(
            value: length,
            icon: switch (length) {
              AozoraLength.all => Icons.all_inclusive,
              AozoraLength.tiny => Icons.note_outlined,
              AozoraLength.short => Icons.article_outlined,
              AozoraLength.medium => Icons.book_outlined,
              AozoraLength.long => Icons.auto_stories_outlined,
            },
            label: length.label,
            description: length.description,
          ),
      ],
    );
    if (length != null && mounted) {
      ref.read(aozoraViewProvider.notifier).setLength(length);
    }
  }

  void _notify(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<LocalWork?> _save(AozoraWork work) async {
    try {
      return await ref.read(aozoraDownloadsProvider.notifier).save(work);
    } on Object catch (e) {
      debugPrint('青空文庫の作品を受け取れませんでした: $e');
      _notify('『${work.title}』：${aozoraErrorMessage(e)}');
      return null;
    }
  }

  Future<void> _read(AozoraWork work) async {
    final saved = await _save(work);
    // 待っている間に画面を離れていたら、勝手に開かない
    if (saved == null || !mounted) return;
    if (ModalRoute.of(context)?.isCurrent != true) return;
    await openLocalWork(context, saved);
  }

  Future<void> _download(AozoraWork work) async {
    if (await _save(work) != null) _notify('『${work.title}』を本棚に入れました');
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(aozoraCatalogProvider);
    return switch (catalog) {
      AsyncValue(:final value?) => _list(value),
      AsyncValue(:final error?) => NoveltyEmptyState(
        icon: Icons.cloud_off_outlined,
        title: '作品の一覧を受け取れませんでした',
        message: aozoraErrorMessage(error),
        action: FilledButton(
          onPressed: () => ref.invalidate(aozoraCatalogProvider),
          child: const Text('もう一度試す'),
        ),
      ),
      _ => KoneriLoading(
        skeleton: BookSkeleton(
          grid: ref.watch(aozoraViewProvider).look != AozoraLook.list,
        ),
      ),
    };
  }

  Widget _list(AozoraCatalog catalog) {
    final loadedIndex = ref.watch(aozoraIndexProvider).value;
    final index = loadedIndex ?? AozoraIndex.empty;
    final view = ref.watch(aozoraViewProvider);
    final found = _search(catalog, index, view);
    final downloading = ref.watch(aozoraDownloadsProvider);
    final owned = {
      for (final w in ref.watch(localWorksProvider).value ?? <LocalWork>[])
        w.id,
    };
    // 条件を変えたら、一番上から見せる
    final listKey = ValueKey((
      view.query,
      view.sort,
      view.length,
      _modernOnly,
    ));
    final header = _header(
      view,
      empty: found.isEmpty,
      indexMissing: loadedIndex != null && loadedIndex.isEmpty,
    );
    final sort = view.sort;
    List<String> factsOf(AozoraWork work) {
      final length = index.lengthOf(work.id);
      final rank = index.rankOf(work.id);
      return [
        if (sort == AozoraSort.popular) rank == null ? '順位なし' : '2022年 $rank位',
        if (length != null) aozoraLengthLabel(length),
      ];
    }

    // 表紙には、作品名と作者のほかは1つだけ。くわしくは一覧表示で見せる
    BookCaption captionOf(AozoraWork work) {
      final length = index.lengthOf(work.id);
      final rank = index.rankOf(work.id);
      return BookCaption(
        showBand: view.look != AozoraLook.plain,
        note: view.look != AozoraLook.band
            ? null
            : sort == AozoraSort.popular
            ? (rank == null ? '圏外' : '$rank位')
            : length == null
            ? null
            : aozoraShortTime(length),
        mark: work.writing.startsWith('旧字')
            ? '旧字'
            : work.writing.endsWith('旧仮名')
            ? '旧仮名'
            : null,
        thickness: length == null
            ? 0
            : length >= AozoraLength.long.from
            ? 3
            : length >= AozoraLength.medium.from
            ? 2
            : length >= AozoraLength.short.from
            ? 1
            : 0,
        spoken: [
          ...factsOf(work),
          if (work.writing.isNotEmpty) work.writing,
          if (work.copyrighted) '著作権あり',
        ],
      );
    }

    bool isOwned(AozoraWork work) =>
        owned.contains(LocalLibraryStore.idForFileName(work.fileName));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            NoveltySpace.l,
            NoveltySpace.s,
            NoveltySpace.l,
            NoveltySpace.s,
          ),
          child: TextField(
            controller: _query,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              prefixIcon: const Icon(Icons.search),
              hintText: '作品名・作者・よみがな',
              suffixIcon: ListenableBuilder(
                listenable: _query,
                builder: (context, clear) =>
                    _query.text.isEmpty ? const SizedBox.shrink() : clear!,
                child: IconButton(
                  icon: const Icon(Icons.clear),
                  tooltip: '消す',
                  onPressed: () => _searchFor(''),
                ),
              ),
            ),
            onChanged: _onTyped,
            onSubmitted: _searchFor,
          ),
        ),
        Expanded(
          // 一覧を動かしたら、キーボードをしまう
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (scroll) {
              if (scroll.dragDetails != null) {
                FocusManager.instance.primaryFocus?.unfocus();
              }
              return false;
            },
            // 見せ方を変えたときだけ、溶けるように入れ替える
            child: AnimatedSwitcher(
              duration: NoveltyMotion.of(context, NoveltyMotion.base),
              layoutBuilder: (current, previous) => Stack(
                fit: StackFit.expand,
                children: [...previous, ?current],
              ),
              child: KeyedSubtree(
                key: ValueKey(view.look),
                child: view.look != AozoraLook.list
                    ? LayoutBuilder(
                        builder: (context, constraints) => GridIndexedList(
                          key: listKey,
                          header: header,
                          items: found,
                          options: GridOptions(
                            columns: aozoraColumns(
                              constraints.maxWidth,
                              MediaQuery.textScalerOf(context).scale(10) / 10,
                            ),
                            showNames: true,
                            square: false,
                          ),
                          showIndex: sort.hasIndex,
                          labelOf: sort.indexOf,
                          tileBuilder: (context, work) => _WorkCover(
                            work: work,
                            caption: captionOf(work),
                            owned: isOwned(work),
                            downloading: downloading.contains(work.id),
                            onRead: () => unawaited(_read(work)),
                            onDownload: () => unawaited(_download(work)),
                          ),
                        ),
                      )
                    : IndexedList(
                        key: listKey,
                        header: header,
                        itemCount: found.length,
                        showIndex: sort.hasIndex,
                        labelOf: (i) => sort.indexOf(found[i]),
                        itemBuilder: (context, i) {
                          final work = found[i];
                          return _WorkTile(
                            work: work,
                            facts: factsOf(work),
                            owned: isOwned(work),
                            downloading: downloading.contains(work.id),
                            onRead: () => unawaited(_read(work)),
                            onDownload: () => unawaited(_download(work)),
                          );
                        },
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // 一覧の上に置き、一緒に流れるもの
  Widget _header(
    AozoraView view, {
    required bool empty,
    required bool indexMissing,
  }) {
    final small = Theme.of(context).textTheme.bodySmall;
    final authors = [
      for (final author in _authors)
        ActionChip(
          label: Text(author),
          onPressed: () => _searchFor(author),
        ),
    ];
    const side = EdgeInsets.symmetric(horizontal: NoveltySpace.l);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (view.query.trim().isEmpty)
          // 狭い画面では1行にまとめ、横に送る
          MediaQuery.sizeOf(context).width < 600
              ? SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: side,
                  child: Row(spacing: NoveltySpace.s, children: authors),
                )
              : Padding(
                  padding: side,
                  child: Wrap(spacing: NoveltySpace.s, children: authors),
                ),
        Padding(
          padding: side,
          child: Wrap(
            spacing: NoveltySpace.s,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Builder(
                builder: (anchor) => ActionChip(
                  avatar: const Icon(Icons.swap_vert, size: 18),
                  label: Text(
                    // 今の人気と間違えないよう、いつの順位かを添える
                    view.sort == AozoraSort.popular
                        ? '人気順（2022年）'
                        : view.sort.label,
                  ),
                  tooltip: '並び替え',
                  onPressed: () => unawaited(_pickSort(anchor, view.sort)),
                ),
              ),
              Builder(
                builder: (anchor) => ActionChip(
                  avatar: const Icon(Icons.tune, size: 18),
                  label: Text(
                    view.length == AozoraLength.all ? '長さ' : view.length.label,
                  ),
                  tooltip: '文章量で絞り込む',
                  onPressed: () => unawaited(_pickLength(anchor, view.length)),
                ),
              ),
              FilterChip(
                label: const Text('新字新仮名だけ'),
                selected: _modernOnly,
                onSelected: (on) => setState(() => _modernOnly = on),
              ),
              Builder(
                builder: (anchor) => IconButton(
                  icon: Icon(_iconOf(view.look)),
                  tooltip: '見せ方',
                  onPressed: () => unawaited(_pickLook(anchor, view.look)),
                ),
              ),
              Text('${groupDigits(_found.length)}作品', style: small),
            ],
          ),
        ),
        if (indexMissing)
          Padding(
            padding: side,
            child: Text(
              '文字数と人気順位を読めませんでした。検索と読書はそのまま使えます。',
              style: small,
            ),
          ),
        if (empty)
          const NoveltyEmptyState(
            icon: Icons.search_off,
            title: '合う作品がありません',
            message: '言葉を短くするか、長さの絞り込みを外してみてください',
          ),
      ],
    );
  }
}

class _WorkTile extends StatelessWidget {
  const _WorkTile({
    required this.work,
    required this.facts,
    required this.owned,
    required this.downloading,
    required this.onRead,
    required this.onDownload,
  });

  final AozoraWork work;

  /// 順位・文字数・黙読の目安。
  final List<String> facts;
  final bool owned;
  final bool downloading;
  final VoidCallback onRead;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(work.fullTitle),
    subtitle: Text(
      [
        [
          if (work.author.isNotEmpty) work.author,
          if (work.translator.isNotEmpty) '${work.translator} 訳',
          if (work.writing.isNotEmpty) work.writing,
          if (work.copyrighted) '著作権あり',
        ].join('・'),
        if (facts.isNotEmpty) facts.join('・'),
      ].join('\n'),
    ),
    trailing: _ShelfMark(
      owned: owned,
      downloading: downloading,
      onDownload: onDownload,
    ),
    onTap: downloading ? null : onRead,
  );
}

/// カード表示の列数。
///
/// スマホは1枚150まで（ふつうの縦画面で3列、狭ければ2列）、広い画面は
/// 180まで。文字を大きくしている端末では、その分だけ1枚を広くする。
int aozoraColumns(double width, double textScale) {
  final widest = (width < 600 ? 150 : 180) * textScale.clamp(1.0, 1.6);
  return ((width - 36) / widest).ceil().clamp(2, 24);
}

/// カード表示の1作品。本棚に入れたあとと同じ装丁の表紙にする。
class _WorkCover extends StatelessWidget {
  const _WorkCover({
    required this.work,
    required this.caption,
    required this.owned,
    required this.downloading,
    required this.onRead,
    required this.onDownload,
  });

  final AozoraWork work;

  /// 帯に入れるもの。
  final BookCaption caption;
  final bool owned;
  final bool downloading;
  final VoidCallback onRead;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cover = Stack(
      children: [
        BookCover(
          title: work.fullTitle,
          author: work.author.isEmpty ? null : work.author,
          colorSeed: 'local:${work.author}',
          coverKey: CustomCovers.localKey(
            LocalLibraryStore.idForFileName(work.fileName),
          ),
          caption: caption,
          // 受け取り中に押しても、二重には受け取らない
          onTap: downloading ? () {} : onRead,
        ),
        Positioned(
          left: 0,
          top: 0,
          child: _ShelfMark(
            owned: owned,
            downloading: downloading,
            onDownload: onDownload,
            onCover: true,
          ),
        ),
      ],
    );
    if (caption.showBand) return cover;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cover,
        // 表紙の読み上げに同じことが入っている
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: downloading ? null : onRead,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: NoveltySpace.s),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    work.fullTitle,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelLarge?.copyWith(height: 1.3),
                  ),
                  Text(
                    [
                      if (work.author.isNotEmpty) work.author,
                      ?caption.mark,
                    ].join('・'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 本棚に入れるボタン。受け取り中・本棚にある印も兼ねる。
class _ShelfMark extends StatelessWidget {
  const _ShelfMark({
    required this.owned,
    required this.downloading,
    required this.onDownload,
    this.onCover = false,
  });

  final bool owned;
  final bool downloading;
  final VoidCallback onDownload;

  /// 表紙の上に置くか（どんな表紙の色でも見えるよう、丸い地を敷く）。
  final bool onCover;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = onCover ? 18.0 : 24.0;
    final mark = downloading
        ? SizedBox.square(
            dimension: size,
            child: const CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(
            owned ? Icons.check_circle : Icons.download_outlined,
            size: size,
            semanticLabel: owned ? '本棚にあります' : null,
            color: owned ? scheme.primary : null,
          );
    final face = onCover
        ? DecoratedBox(
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.9),
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(dimension: 30, child: Center(child: mark)),
          )
        : mark;
    return SizedBox.square(
      dimension: 48,
      child: AnimatedSwitcher(
        duration: NoveltyMotion.of(context, NoveltyMotion.base),
        transitionBuilder: (child, animation) => ScaleTransition(
          scale: animation,
          child: FadeTransition(opacity: animation, child: child),
        ),
        child: owned || downloading
            ? Center(key: ValueKey(owned), child: face)
            : IconButton(
                padding: EdgeInsets.zero,
                icon: face,
                tooltip: '本棚に入れる',
                onPressed: onDownload,
              ),
      ),
    );
  }
}
