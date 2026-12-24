import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/covers/cover_batch.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/meta/author_profiles.dart';
import 'package:novelty/reading_records/reading_journal.dart';
import 'package:novelty/reading_records/ui/reading_record_tab.dart';
import 'package:novelty/sites/adult_sites.dart';
import 'package:novelty/theme/novelty_design.dart';

/// 「表紙をまとめて選ぶ」の画面を開く（フォークで追加）。
Future<void> showCoverBatchSheet(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _CoverBatchSheet(),
    );

class _CoverBatchSheet extends ConsumerStatefulWidget {
  const _CoverBatchSheet();

  @override
  ConsumerState<_CoverBatchSheet> createState() => _CoverBatchSheetState();
}

class _CoverBatchSheetState extends ConsumerState<_CoverBatchSheet> {
  Set<String> _skipped = const {};
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSkipped());
  }

  Future<void> _loadSkipped() async {
    final skipped = await CoverBatch.skipped();
    if (mounted) setState(() => _skipped = skipped);
  }

  Future<void> _run(List<CoverJob> jobs) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    String message;
    try {
      final saved = await CoverBatch.run(
        jobs.take(CoverBatch.maxBooks).toList(),
      );
      message = saved == 0 ? '表紙は変えていません。' : '$saved冊の表紙を変えました。';
    } on Object catch (e) {
      debugPrint('表紙をまとめて選べませんでした: $e');
      message = '画像検索を開けませんでした。';
    }
    await _loadSkipped();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
    });
  }

  // 本棚のローカル作品と、記録のある Web 小説
  List<CoverBook> _books() {
    final works = ref.watch(localWorksProvider).value ?? const <LocalWork>[];
    final positions =
        ref.watch(readingPositionsProvider).value ??
        const <String, ReadingPosition>{};
    final journal =
        ref.watch(readingJournalProvider).value ??
        const <String, JournalEntry>{};
    final profiles =
        ref.watch(authorProfilesProvider).value ?? AuthorProfiles.empty;
    // 成人向けは、設定で切ってある間は出さない
    final sources = ref.watch(visibleSourcesProvider);
    DateTime? later(DateTime? a, DateTime? b) =>
        a == null || (b != null && b.isAfter(a)) ? b : a;
    return [
      for (final book in recordBooks(works, journal, sources: sources))
        CoverBook(
          coverKey: book.work != null
              ? CustomCovers.localKey(book.key)
              : book.key,
          title: book.title,
          author: profiles.effectiveName(book.work?.author),
          readAt: later(
            positions[book.key]?.updatedAt,
            book.entry?.finishedAt,
          ),
          rating: book.entry?.rating,
          addedAt: book.work?.addedAt,
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dim = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.6,
    );
    final books = _books();
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: NoveltySpace.l),
        child: ValueListenableBuilder(
          valueListenable: CustomCovers.files,
          builder: (context, _, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: NoveltySpace.xl,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '表紙をまとめて選ぶ',
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: NoveltySpace.s),
                    Text(
                      '絵を1回押すと、次の本の検索が自動で開きます。'
                      '途中でやめても、選んだ分は残ります。',
                      style: dim,
                    ),
                    Text(
                      '一度に選べるのは${CoverBatch.maxBooks}冊までです。',
                      style: dim,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: NoveltySpace.m),
              for (final order in CoverBatchOrder.values)
                _orderTile(
                  order,
                  CoverBatch.jobsOf(books, order, skipped: _skipped),
                ),
              if (_skipped.isNotEmpty)
                Align(
                  alignment: Alignment.centerLeft,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: NoveltySpace.m,
                    ),
                    child: TextButton(
                      onPressed: _busy
                          ? null
                          : () async {
                              await CoverBatch.clearSkipped();
                              await _loadSkipped();
                            },
                      child: const Text('とばした本も、もう一度出す'),
                    ),
                  ),
                ),
              if (_message case final message?)
                Padding(
                  padding: const EdgeInsets.fromLTRB(
                    NoveltySpace.xl,
                    NoveltySpace.s,
                    NoveltySpace.xl,
                    0,
                  ),
                  child: Text(message),
                ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NoveltySpace.xl,
                  NoveltySpace.m,
                  NoveltySpace.xl,
                  0,
                ),
                child: Text(
                  '題名と作者名をBingの画像検索に送ります。'
                  '選んだ絵は、この端末の中だけに保存します。',
                  style: dim,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _orderTile(CoverBatchOrder order, List<CoverJob> jobs) => ListTile(
    leading: Icon(switch (order) {
      CoverBatchOrder.recentlyRead => Icons.history,
      CoverBatchOrder.topRated => Icons.star_outline,
      CoverBatchOrder.recentlyAdded => Icons.library_add_outlined,
    }),
    title: Text(order.label),
    subtitle: Text(
      jobs.isEmpty
          ? '表紙を選んでいない本はありません'
          : jobs.length > CoverBatch.maxBooks
          ? '表紙がまだの本 ${jobs.length}冊（今回は${CoverBatch.maxBooks}冊）'
          : '表紙がまだの本 ${jobs.length}冊',
    ),
    enabled: !_busy && jobs.isNotEmpty,
    onTap: () => unawaited(_run(jobs)),
  );
}
