import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/aozora/aozora_catalog.dart';
import 'package:novelty/aozora/aozora_providers.dart';
import 'package:novelty/koneri_secrets/koneri_loading.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/local_library/ui/local_work_reader_page.dart';
import 'package:novelty/theme/novelty_design.dart';

/// 青空文庫の画面を開く（フォークで追加）。
Future<void> openAozoraPage(BuildContext context) => Navigator.of(context).push(
  MaterialPageRoute<void>(builder: (_) => const AozoraPage()),
);

/// 「見つける」などに置く、青空文庫への入り口。
class AozoraEntryTile extends StatelessWidget {
  /// コンストラクタ。
  const AozoraEntryTile({super.key});

  @override
  Widget build(BuildContext context) => ListTile(
    leading: const Icon(Icons.auto_stories_outlined),
    title: const Text('青空文庫から探す'),
    subtitle: const Text('夏目漱石や太宰治などの名作を、無料で本棚へ'),
    trailing: const Icon(Icons.chevron_right),
    onTap: () => unawaited(openAozoraPage(context)),
  );
}

/// 青空文庫の作品を探して、読む・本棚に入れる画面。
class AozoraPage extends ConsumerStatefulWidget {
  /// コンストラクタ。
  const AozoraPage({super.key});

  @override
  ConsumerState<AozoraPage> createState() => _AozoraPageState();
}

class _AozoraPageState extends ConsumerState<AozoraPage> {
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
  bool _refreshing = false;

  // 同じ条件では探し直さない（受け取り中の印が変わるだけで描き直すため）
  (AozoraCatalog, String, bool)? _searched;
  List<AozoraWork> _found = const [];

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<AozoraWork> _search(AozoraCatalog catalog) {
    final condition = (catalog, _query.text, _modernOnly);
    if (_searched != condition) {
      _searched = condition;
      _found = catalog.search(_query.text, modernOnly: _modernOnly);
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

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      await ref.read(aozoraCatalogProvider.notifier).refresh();
      _notify('作品の一覧を新しくしました');
    } on Object catch (e) {
      debugPrint('青空文庫の一覧を新しくできませんでした: $e');
      _notify(aozoraErrorMessage(e));
    }
    if (mounted) setState(() => _refreshing = false);
  }

  @override
  Widget build(BuildContext context) {
    final catalog = ref.watch(aozoraCatalogProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('青空文庫'),
        actions: [
          if (catalog.hasValue)
            IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: '作品の一覧を新しくする',
              onPressed: _refreshing ? null : () => unawaited(_refresh()),
            ),
        ],
      ),
      body: switch (catalog) {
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
      },
    );
  }

  Widget _list(AozoraCatalog catalog) {
    final theme = Theme.of(context);
    final found = _search(catalog);
    final downloading = ref.watch(aozoraDownloadsProvider);
    final owned = {
      for (final w in ref.watch(localWorksProvider).value ?? <LocalWork>[])
        w.id,
    };
    final blank = _query.text.trim().isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_refreshing) const LinearProgressIndicator(),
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
          child: CustomScrollView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(
                  horizontal: NoveltySpace.l,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (blank)
                        Wrap(
                          spacing: NoveltySpace.s,
                          children: [
                            for (final author in _authors)
                              ActionChip(
                                label: Text(author),
                                onPressed: () => _searchFor(author),
                              ),
                          ],
                        ),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              blank
                                  ? '新しく公開された順・${found.length}作品'
                                  : '${found.length}作品',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                          FilterChip(
                            label: const Text('新字新仮名だけ'),
                            selected: _modernOnly,
                            onSelected: (on) =>
                                setState(() => _modernOnly = on),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (found.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: NoveltyEmptyState(
                    icon: Icons.search_off,
                    title: '合う作品がありません',
                    message: '言葉を短くするか、よみがなで試してください',
                  ),
                )
              else
                SliverList.builder(
                  itemCount: found.length,
                  itemBuilder: (context, i) {
                    final work = found[i];
                    return _WorkTile(
                      work: work,
                      owned: owned.contains(
                        LocalLibraryStore.idForFileName(work.fileName),
                      ),
                      downloading: downloading.contains(work.id),
                      onRead: () => unawaited(_read(work)),
                      onDownload: () => unawaited(_download(work)),
                    );
                  },
                ),
            ],
          ),
        ),
      ],
    );
  }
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
    trailing: SizedBox.square(
      dimension: 48,
      child: downloading
          ? const Padding(
              padding: EdgeInsets.all(12),
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : owned
          ? Icon(
              Icons.check_circle,
              semanticLabel: '本棚にあります',
              color: Theme.of(context).colorScheme.primary,
            )
          : IconButton(
              icon: const Icon(Icons.download_outlined),
              tooltip: '本棚に入れる',
              onPressed: onDownload,
            ),
    ),
    onTap: downloading ? null : onRead,
  );
}
