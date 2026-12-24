import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/covers/cover_batch.dart';
import 'package:novelty/covers/cover_errors.dart';
import 'package:novelty/covers/cover_sheet.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/meta/author_profiles.dart';
import 'package:novelty/reading_records/reading_journal.dart';
import 'package:novelty/reading_records/ui/reading_record_tab.dart';
import 'package:novelty/sites/adult_sites.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/widgets/book_cover.dart';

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
  CoverRun? _run;
  int _limit = CoverBatch.limits.first;
  bool _auto = false;

  @override
  void initState() {
    super.initState();
    unawaited(_loadSkipped());
    unawaited(_loadOptions());
  }

  Future<void> _loadOptions() async {
    final options = await CoverBatch.options();
    if (!mounted) return;
    setState(() {
      _limit = options.limit;
      _auto = options.auto;
    });
  }

  void _setOptions({int? limit, bool? auto}) {
    setState(() {
      _limit = limit ?? _limit;
      _auto = auto ?? _auto;
    });
    unawaited(CoverBatch.saveOptions(limit: _limit, auto: _auto));
  }

  Future<void> _loadSkipped() async {
    final skipped = await CoverBatch.skipped();
    if (mounted) setState(() => _skipped = skipped);
  }

  Future<void> _start(List<CoverJob> jobs) async {
    setState(() {
      _busy = true;
      _message = null;
      _run = null;
    });
    CoverRun? run;
    String? message;
    try {
      run = await CoverBatch.run(jobs.take(_limit).toList(), auto: _auto);
      message = [
        if (run.saved.isEmpty)
          '表紙は変えていません。'
        else
          '${run.saved.length}冊の表紙を変えました。',
        if (run.left > 0) '${run.left}冊はまだ探していません。',
      ].join();
    } on Object catch (e) {
      debugPrint('表紙をまとめて選べませんでした: $e');
      message = '画像検索を開けませんでした。';
    }
    await _loadSkipped();
    if (!mounted) return;
    setState(() {
      _busy = false;
      _message = message;
      _run = run;
    });
  }

  Future<void> _undo(CoverRun run) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('今回の表紙をはずしますか？'),
        content: Text('${run.saved.length}冊が、アプリの描く表紙に戻ります。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('やめる'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('はずす'),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    for (final job in run.saved) {
      for (final coverKey in job.coverKeys) {
        await CustomCovers.remove(coverKey);
      }
    }
    if (!mounted) return;
    setState(() {
      _run = null;
      _message = '今回の表紙をはずしました。';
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
                      _auto
                          ? '検索の1枚目を、自動で表紙にします。'
                                '違う本の絵が付くこともあるので、あとで直せます。'
                          : '絵を1回押すと、次の本の検索が自動で開きます。'
                                '途中でやめても、選んだ分は残ります。',
                      style: dim,
                    ),
                  ],
                ),
              ),
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: NoveltySpace.xl,
                ),
                title: const Text('おまかせ'),
                subtitle: const Text('1冊に10秒ずつ、ゆっくり進めます'),
                value: _auto,
                onChanged: _busy ? null : (on) => _setOptions(auto: on),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: NoveltySpace.xl,
                ),
                child: Wrap(
                  spacing: NoveltySpace.s,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text('一度に'),
                    for (final limit in CoverBatch.limits)
                      ChoiceChip(
                        label: Text('$limit冊'),
                        showCheckmark: false,
                        selected: limit == _limit,
                        onSelected: _busy
                            ? null
                            : (_) => _setOptions(limit: limit),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: NoveltySpace.s),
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
              if (_run case final run?) ..._result(run, dim),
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

  // 付けた表紙の一覧（押すと直せる）と、付けられなかった理由
  List<Widget> _result(CoverRun run, TextStyle? dim) {
    const side = EdgeInsets.fromLTRB(
      NoveltySpace.xl,
      NoveltySpace.s,
      NoveltySpace.xl,
      0,
    );
    return [
      if (run.stopped case final code?)
        Padding(
          padding: side,
          child: Text('途中でやめました：${coverErrorMessage(code)}'),
        ),
      if (run.saved.isNotEmpty) ...[
        Padding(
          padding: side,
          child: Text('違う絵が付いた本は、押すと直せます。', style: dim),
        ),
        SizedBox(
          height: 112,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: side,
            itemCount: run.saved.length,
            separatorBuilder: (_, _) => const SizedBox(width: NoveltySpace.s),
            itemBuilder: (context, i) {
              final CoverJob(:query, :coverKeys) = run.saved[i];
              return BookCover(
                dense: true,
                title: query.title,
                author: query.author,
                colorSeed: query.author ?? query.title,
                coverKey: coverKeys.first,
                onTap: () => unawaited(
                  showCoverSheet(
                    context,
                    coverKey: coverKeys.first,
                    title: query.title,
                    author: query.author,
                    colorSeed: query.author ?? query.title,
                  ),
                ),
              );
            },
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: NoveltySpace.m),
            child: TextButton(
              onPressed: () => unawaited(_undo(run)),
              child: const Text('今回の表紙を全部はずす'),
            ),
          ),
        ),
      ],
      for (final MapEntry(key: code, value: titles) in run.failed.entries)
        Padding(
          padding: side,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('${titles.length}冊：${coverErrorMessage(code)}'),
              Text(
                titles.join('、'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: dim,
              ),
            ],
          ),
        ),
    ];
  }

  String _countLabel(int count) {
    if (count == 0) return '表紙を選んでいない本はありません';
    final now = math.min(count, _limit);
    final seconds = now * CoverBatch.autoInterval.inSeconds;
    return [
      '表紙がまだの本 $count冊',
      if (now < count) '今回は$now冊',
      if (_auto) '約${(seconds / 60).ceil()}分',
    ].join('・');
  }

  Widget _orderTile(CoverBatchOrder order, List<CoverJob> jobs) => ListTile(
    leading: Icon(switch (order) {
      CoverBatchOrder.recentlyRead => Icons.history,
      CoverBatchOrder.topRated => Icons.star_outline,
      CoverBatchOrder.recentlyAdded => Icons.library_add_outlined,
    }),
    title: Text(order.label),
    subtitle: Text(_countLabel(jobs.length)),
    enabled: !_busy && jobs.isNotEmpty,
    onTap: () => unawaited(_start(jobs)),
  );
}
