/// ライブラリの「記録」タブ（フォークで追加）。
///
/// 読み終えた冊数のスタンプカード、月ごとの冊数、タグの一覧、
/// 最近読み終えた本を並べる。読み終えたかどうかは、自分で印を付けたものだけを数える。
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/meta/work_title.dart';
import 'package:novelty/local_library/ui/local_work_reader_page.dart';
import 'package:novelty/reading_records/reading_journal.dart';
import 'package:novelty/reading_records/ui/book_record_sheet.dart';
import 'package:novelty/router/router.dart';
import 'package:novelty/sites/adult_sites.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/font_family.dart';
import 'package:novelty/widgets/book_cover.dart';

/// 記録に出す1冊（ローカルか Web か）。
@immutable
class RecordBook {
  /// コンストラクタ。
  const RecordBook({
    required this.key,
    required this.title,
    required this.entry,
    this.work,
    this.source,
    this.workId,
  });

  /// 記録の鍵。
  final String key;

  /// 題名。
  final String title;

  /// 記録。
  final JournalEntry? entry;

  /// ローカル作品（Web なら null）。
  final LocalWork? work;

  /// Web 小説のサイト。
  final NovelSource? source;

  /// Web 小説の作品 ID。
  final String? workId;

  /// 付いているタグ。
  List<String> get tags =>
      work != null ? localTagsOf(work!, entry) : entry?.allTags ?? const [];

  /// 開く。
  Future<void> open(BuildContext context) async {
    final local = work;
    if (local != null) return openLocalWork(context, local);
    final s = source;
    final id = workId;
    if (s != null && id != null) {
      await NovelDetailRoute(source: s.name, workId: id).push<void>(context);
    }
  }

  /// 記録を開く。
  Future<void> openRecord(BuildContext context, WidgetRef ref) async {
    final local = work;
    if (local != null) return showLocalRecordSheet(context, ref, local);
    await showBookRecordSheet(context, recordKey: key, title: title);
  }
}

/// Web 小説の記録の鍵を読む（`web:<サイト>:<id>`）。
({NovelSource source, String workId})? parseWebKey(String key) {
  if (!key.startsWith('web:')) return null;
  final rest = key.substring(4);
  final colon = rest.indexOf(':');
  if (colon < 0) return null;
  final source = NovelSource.values
      .where((s) => s.name == rest.substring(0, colon))
      .firstOrNull;
  if (source == null) return null;
  return (source: source, workId: rest.substring(colon + 1));
}

/// 記録のある本と、ローカルの全作品を、記録に出す形にまとめる。
///
/// [sources] に無いサイトの本は入れない（成人向けを隠すため）。
List<RecordBook> recordBooks(
  List<LocalWork> works,
  Map<String, JournalEntry> journal, {
  List<NovelSource> sources = NovelSource.values,
}) {
  final books = <RecordBook>[
    for (final w in works)
      RecordBook(
        key: w.id,
        title: displayTitleOf(w.title),
        entry: journal[w.id],
        work: w,
      ),
  ];
  for (final MapEntry(:key, :value) in journal.entries) {
    final web = parseWebKey(key);
    if (web == null || !sources.contains(web.source)) continue;
    books.add(
      RecordBook(
        key: key,
        title: value.title ?? web.workId,
        entry: value,
        source: web.source,
        workId: web.workId,
      ),
    );
  }
  return books;
}

/// 記録タブ。
class ReadingRecordView extends HookConsumerWidget {
  /// コンストラクタ。
  const ReadingRecordView({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final works = ref.watch(localWorksProvider).value ?? const <LocalWork>[];
    final journal =
        ref.watch(readingJournalProvider).value ??
        const <String, JournalEntry>{};
    final sources = ref.watch(visibleSourcesProvider);
    final books = useMemoized(
      () => recordBooks(works, journal, sources: sources),
      [works, journal, sources],
    );
    final finished = useMemoized(
      () =>
          books.where((b) => b.entry?.finished ?? false).toList()..sort(
            (a, b) => b.entry!.finishedAt!.compareTo(a.entry!.finishedAt!),
          ),
      [books],
    );
    // タグ → 冊数（多い順）
    final tagCounts = useMemoized(() {
      final counts = <String, int>{};
      for (final b in books) {
        for (final t in b.tags) {
          counts[t] = (counts[t] ?? 0) + 1;
        }
      }
      return counts.entries.toList()..sort((a, b) => b.value - a.value);
    }, [books]);

    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(NoveltySpace.l),
      children: [
        _StampCard(finished: finished),
        const SizedBox(height: NoveltySpace.l),
        _MonthlyCard(finished: finished),
        const SizedBox(height: NoveltySpace.l),
        const NoveltySectionTitle('タグ'),
        if (tagCounts.isEmpty)
          const Text('本の長押し（Web 小説は詳細画面）の「記録」から付けられます')
        else
          Wrap(
            spacing: NoveltySpace.s,
            runSpacing: NoveltySpace.s,
            children: [
              for (final e in tagCounts.take(40))
                ActionChip(
                  label: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(text: '#${e.key}'),
                        TextSpan(
                          text: '  ${e.value}',
                          style: TextStyle(
                            color: theme.colorScheme.onSurfaceVariant,
                            fontFeatures: const [
                              FontFeature.tabularFigures(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  onPressed: () => unawaited(
                    Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => TaggedBooksPage(tag: e.key),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        const SizedBox(height: NoveltySpace.xl),
        const NoveltySectionTitle('最近読み終えた本'),
        if (finished.isEmpty)
          const Text('読み終えたら、記録の「読み終えた」を押してください')
        else
          for (final book in finished.take(30)) _BookTile(book: book),
      ],
    );
  }
}

class _StampCard extends StatelessWidget {
  const _StampCard({required this.finished});

  final List<RecordBook> finished;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final count = finished.length;
    final progress = stampProgress(count);
    final previous = progress.earned == 0
        ? 0
        : readingStamps[progress.earned - 1];
    final next = progress.next;
    final ratio = next == null
        ? 1.0
        : (count - previous) / (next - previous);
    final chars = [
      for (final b in finished) b.work?.charCount ?? 0,
    ].fold<int>(0, (a, b) => a + b);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Ink(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [scheme.primaryContainer, scheme.surfaceContainerLow],
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(NoveltySpace.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: NoveltySpace.m,
                runSpacing: NoveltySpace.xs,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        '$count',
                        style: theme.textTheme.displaySmall?.copyWith(
                          fontFamily: novelBodyFontFamily,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const [FontFeature.tabularFigures()],
                          color: scheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: NoveltySpace.s),
                      Flexible(
                        child: Text(
                          '冊 読み終えた',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: scheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (chars > 0)
                    Text(
                      '${(chars / 10000).toStringAsFixed(0)}万字・'
                      '${readingTimeLabel(chars, compact: true)}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: NoveltySpace.m),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: ratio.clamp(0, 1),
                  minHeight: 4,
                ),
              ),
              const SizedBox(height: NoveltySpace.xs),
              Text(
                next == null
                    ? 'すべてのスタンプを集めました'
                    : 'あと${progress.remaining}冊で $next冊のスタンプ',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: scheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: NoveltySpace.m),
              // もらったスタンプと、次の3つだけを並べる（13個並ぶと次の目標が埋もれる）
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (i, stamp) in readingStamps.indexed)
                      if (i < progress.earned + 3)
                        Padding(
                          padding: const EdgeInsets.only(
                            right: NoveltySpace.s,
                          ),
                          child: _Stamp(
                            count: stamp,
                            earned: i < progress.earned,
                            isNext: i == progress.earned,
                          ),
                        ),
                    if (progress.earned + 3 < readingStamps.length)
                      Text(
                        '…${readingStamps.last}冊まで',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onPrimaryContainer.withValues(
                            alpha: 0.7,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Stamp extends StatelessWidget {
  const _Stamp({
    required this.count,
    required this.earned,
    this.isNext = false,
  });

  final int count;
  final bool earned;

  // 次にもらえるスタンプ（目標として目立たせる）
  final bool isNext;

  // 冊数が増えるほど色を変える（銅・銀・真鍮・臙脂）。
  Color get _color {
    if (count >= 300) return const Color(0xFF71404D);
    if (count >= 100) return const Color(0xFF8A672E);
    if (count >= 30) return const Color(0xFF626C72);
    return const Color(0xFF95613F);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: earned ? '$count冊を読み終えた' : '$count冊で もらえます',
      child: AnimatedContainer(
        duration: MediaQuery.of(context).disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 260),
        // これより大きいと、右の「…500冊まで」がスマホの幅に収まらない
        width: 42,
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: earned ? _color : scheme.surface.withValues(alpha: 0.5),
          border: Border.all(
            color: earned
                ? const Color(0xFFF2DCB0)
                : isNext
                ? scheme.primary
                : scheme.outlineVariant,
            width: isNext ? 2.5 : 2,
          ),
          boxShadow: earned
              ? [
                  BoxShadow(
                    color: _color.withValues(alpha: 0.22),
                    blurRadius: 5,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Padding(
          padding: const EdgeInsets.all(5),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '$count',
              style: TextStyle(
                fontFamily: novelBodyFontFamily,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
                color: earned
                    ? Colors.white
                    : isNext
                    ? scheme.primary
                    : scheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _MonthlyCard extends StatelessWidget {
  const _MonthlyCard({required this.finished});

  final List<RecordBook> finished;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final now = DateTime.now();
    // 直近6か月の冊数（古い月から）
    final months = [
      for (var i = 5; i >= 0; i--) DateTime(now.year, now.month - i),
    ];
    final counts = [
      for (final m in months)
        finished.where((b) {
          final d = b.entry!.finishedAt!;
          return d.year == m.year && d.month == m.month;
        }).length,
    ];
    final most = math.max(1, counts.reduce(math.max));
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(NoveltySpace.l),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    '月ごとの冊数',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: NoveltySpace.s),
                Text(
                  '今月 ${counts.last}冊',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: NoveltySpace.m),
            SizedBox(
              height: 110 +
                  (MediaQuery.textScalerOf(context).scale(12) - 12)
                      .clamp(0.0, 40.0) * 2,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  for (var i = 0; i < months.length; i++)
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(
                            '${counts[i]}',
                            style: theme.textTheme.labelSmall,
                          ),
                          const SizedBox(height: 2),
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 400),
                            height: 70 * counts[i] / most + 2,
                            margin: const EdgeInsets.symmetric(horizontal: 8),
                            decoration: BoxDecoration(
                              color: i == months.length - 1
                                  ? scheme.primary
                                  : scheme.primary.withValues(alpha: 0.4),
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ),
                          const SizedBox(height: NoveltySpace.xs),
                          Text(
                            '${months[i].month}月',
                            style: theme.textTheme.labelSmall,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookTile extends ConsumerWidget {
  const _BookTile({required this.book});

  final RecordBook book;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final entry = book.entry;
    final rating = entry?.rating;
    final memo = entry?.memo.trim() ?? '';
    final date = entry?.finishedAt;
    final local = book.work;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: BookSpine(
        title: book.title,
        colorSeed: local != null ? 'local:${local.author ?? ''}' : book.key,
        coverKey: local != null ? CustomCovers.localKey(book.key) : book.key,
        size: 0.85,
      ),
      title: Text(book.title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        [
          if (date != null) '${date.year}/${date.month}/${date.day}',
          if (rating != null) '★' * rating,
          if (memo.isNotEmpty) memo.replaceAll('\n', ' '),
        ].join('　'),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: IconButton(
        tooltip: '記録',
        icon: const Icon(Icons.edit_note),
        onPressed: () => unawaited(book.openRecord(context, ref)),
      ),
      onTap: () => unawaited(book.open(context)),
    );
  }
}

/// タグの付いた本の一覧。
class TaggedBooksPage extends ConsumerWidget {
  /// コンストラクタ。
  const TaggedBooksPage({required this.tag, super.key});

  /// タグ。
  final String tag;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final works = ref.watch(localWorksProvider).value ?? const <LocalWork>[];
    final journal =
        ref.watch(readingJournalProvider).value ??
        const <String, JournalEntry>{};
    final sources = ref.watch(visibleSourcesProvider);
    final books = [
      for (final b in recordBooks(works, journal, sources: sources))
        if (b.tags.contains(tag)) b,
    ]..sort((a, b) => a.title.compareTo(b.title));
    return Scaffold(
      appBar: AppBar(title: Text('#$tag（${books.length}）')),
      body: ListView.builder(
        padding: const EdgeInsets.symmetric(horizontal: NoveltySpace.l),
        itemCount: books.length,
        itemBuilder: (context, i) => _BookTile(book: books[i]),
      ),
    );
  }
}
