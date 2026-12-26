import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/aozora/aozora_catalog.dart';
import 'package:novelty/aozora/aozora_providers.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/koneri_secrets/koneri_loading.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/local_library/ui/local_library_view.dart';
import 'package:novelty/local_library/ui/local_work_reader_page.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:novelty/widgets/card_view_button.dart';
import 'package:novelty/widgets/indexed_list.dart';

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
      actions: const [CardViewButton(), AozoraRefreshButton()],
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
  AozoraSort _sort = AozoraSort.newest;

  // 同じ条件では探し直さない（受け取り中の印が変わるだけで描き直すため）
  (AozoraCatalog, String, bool, AozoraSort)? _searched;
  List<AozoraWork> _found = const [];

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<AozoraWork> _search(AozoraCatalog catalog) {
    final condition = (catalog, _query.text, _modernOnly, _sort);
    if (_searched != condition) {
      _searched = condition;
      _found = _sort.apply(
        catalog.search(_query.text, modernOnly: _modernOnly),
      );
    }
    return _found;
  }

  void _searchFor(String text) => setState(() => _query.text = text);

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
      _ => const KoneriLoading(),
    };
  }

  Widget _list(AozoraCatalog catalog) {
    final found = _search(catalog);
    final downloading = ref.watch(aozoraDownloadsProvider);
    final owned = {
      for (final w in ref.watch(localWorksProvider).value ?? <LocalWork>[])
        w.id,
    };
    final blank = _query.text.trim().isEmpty;
    final cardView =
        ref.watch(settingsProvider.select((s) => s.value?.rankingCardView)) ??
        false;
    // 条件を変えたら、一番上から見せる
    final listKey = ValueKey((_query.text, _modernOnly, _sort));
    final header = _header(blank: blank, empty: found.isEmpty);
    // 文字の索引が意味を持つのは、よみがな順のときだけ
    final showIndex = _sort != AozoraSort.newest;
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
              suffixIcon: blank
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: '消す',
                      onPressed: () => _searchFor(''),
                    ),
            ),
            onChanged: (_) => setState(() {}),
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
            child: cardView
                ? LayoutBuilder(
                    builder: (context, constraints) => GridIndexedList(
                      key: listKey,
                      header: header,
                      items: found,
                      options: GridOptions(
                        // スマホで3列。広い画面では表紙の大きさを保って増やす
                        columns: (constraints.maxWidth / 130).round().clamp(
                          2,
                          8,
                        ),
                        showNames: true,
                        square: false,
                      ),
                      showIndex: showIndex,
                      labelOf: _sort.indexOf,
                      tileBuilder: (context, work) => _WorkCover(
                        work: work,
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
                    showIndex: showIndex,
                    labelOf: (i) => _sort.indexOf(found[i]),
                    itemBuilder: (context, i) {
                      final work = found[i];
                      return _WorkTile(
                        work: work,
                        owned: isOwned(work),
                        downloading: downloading.contains(work.id),
                        onRead: () => unawaited(_read(work)),
                        onDownload: () => unawaited(_download(work)),
                      );
                    },
                  ),
          ),
        ),
      ],
    );
  }

  // 一覧の上に置き、一緒に流れるもの
  Widget _header({required bool blank, required bool empty}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: NoveltySpace.l),
        child: Wrap(
          spacing: NoveltySpace.s,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (blank)
              for (final author in _authors)
                ActionChip(
                  label: Text(author),
                  onPressed: () => _searchFor(author),
                ),
          ],
        ),
      ),
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: NoveltySpace.l),
        child: Wrap(
          spacing: NoveltySpace.s,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            PopupMenuButton<AozoraSort>(
              tooltip: '並び替え',
              initialValue: _sort,
              onSelected: (sort) => setState(() => _sort = sort),
              itemBuilder: (_) => [
                for (final sort in AozoraSort.values)
                  PopupMenuItem(value: sort, child: Text(sort.label)),
              ],
              child: Chip(
                avatar: const Icon(Icons.swap_vert, size: 18),
                label: Text(_sort.label),
              ),
            ),
            FilterChip(
              label: const Text('新字新仮名だけ'),
              selected: _modernOnly,
              onSelected: (on) => setState(() => _modernOnly = on),
            ),
            Text(
              '${_found.length}作品',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
      if (empty)
        const NoveltyEmptyState(
          icon: Icons.search_off,
          title: '合う作品がありません',
          message: '言葉を短くするか、よみがなで試してください',
        ),
    ],
  );
}

class _WorkTile extends StatelessWidget {
  const _WorkTile({
    required this.work,
    required this.owned,
    required this.downloading,
    required this.onRead,
    required this.onDownload,
  });

  final AozoraWork work;
  final bool owned;
  final bool downloading;
  final VoidCallback onRead;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) => ListTile(
    title: Text(work.fullTitle),
    subtitle: Text(
      [
        if (work.author.isNotEmpty) work.author,
        if (work.translator.isNotEmpty) '${work.translator} 訳',
        if (work.writing.isNotEmpty) work.writing,
        if (work.copyrighted) '著作権あり',
      ].join('・'),
    ),
    trailing: _ShelfMark(
      owned: owned,
      downloading: downloading,
      onDownload: onDownload,
    ),
    onTap: downloading ? null : onRead,
  );
}

/// カード表示の1作品。本棚に入れたあとと同じ装丁の表紙にする。
class _WorkCover extends StatelessWidget {
  const _WorkCover({
    required this.work,
    required this.owned,
    required this.downloading,
    required this.onRead,
    required this.onDownload,
  });

  final AozoraWork work;
  final bool owned;
  final bool downloading;
  final VoidCallback onRead;
  final VoidCallback onDownload;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      BookCover(
        title: work.fullTitle,
        author: work.author.isEmpty ? null : work.author,
        colorSeed: 'local:${work.author}',
        coverKey: CustomCovers.localKey(
          LocalLibraryStore.idForFileName(work.fileName),
        ),
        details: [
          if (work.writing.isNotEmpty) work.writing,
          if (work.copyrighted) '著作権あり',
        ].join('・'),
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
      child: owned || downloading
          ? Center(child: face)
          : IconButton(
              padding: EdgeInsets.zero,
              icon: face,
              tooltip: '本棚に入れる',
              onPressed: onDownload,
            ),
    );
  }
}
