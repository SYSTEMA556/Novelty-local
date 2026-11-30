/// 本の記録のシート（読了・評価・メモ・タグ。フォークで追加）。
///
/// ローカル作品は長押しのメニューから、Web 小説は作品の詳細画面から開く。
/// 書いたものは reading_journal.dart に保存する。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/local_library/meta/work_title.dart';
import 'package:novelty/reading_records/book_tags.dart';
import 'package:novelty/reading_records/reading_journal.dart';
import 'package:novelty/theme/novelty_design.dart';

/// ローカル作品の、自動のタグも含めたタグ。
List<String> localTagsOf(LocalWork work, JournalEntry? entry) {
  final hidden = entry?.hiddenTags ?? const <String>[];
  final manual = entry?.tags ?? const <String>[];
  return [
    for (final t in {...fileTagsOf(work), ...?entry?.autoTags})
      if (!hidden.contains(t) && !manual.contains(t)) t,
    ...manual,
  ];
}

/// ローカル作品の記録を開く。
///
/// 本文からのタグの推測がまだなら、ここで冒頭を読んで推測する。
Future<void> showLocalRecordSheet(
  BuildContext context,
  WidgetRef ref,
  LocalWork work,
) async {
  final journal = ref.read(readingJournalProvider.notifier);
  final entry = (await ref.read(readingJournalProvider.future))[work.id];
  if (entry?.contentGuessed != true) {
    try {
      final store = await ref.read(localLibraryStoreProvider.future);
      final head = await store.readHead(work.id);
      await journal.setAutoTags({
        work.id: guessContentTags(head),
      }, contentGuessed: true);
    } on Object {
      // 本文が読めなくても記録は書ける
    }
  }
  if (!context.mounted) return;
  final progress = ref.read(readingPositionsProvider).value?[work.id]?.progress;
  await showBookRecordSheet(
    context,
    recordKey: work.id,
    title: displayTitleOf(work.title),
    subtitle: [
      readingTimeLabel(work.charCount),
      if (progress != null && progress > 0.01 && progress < 0.99)
        '残り${readingTimeLabel((work.charCount * (1 - progress)).round())}',
    ].join('・'),
    tagsOf: (entry) => localTagsOf(work, entry),
  );
}

/// 本の記録のシートを開く。
///
/// [tagsOf] は記録から「本に付いているタグ」を作る（ローカルは自動のタグも足す）。
/// [suggestions] はタグの候補（Web 小説のキーワードなど）。
Future<void> showBookRecordSheet(
  BuildContext context, {
  required String recordKey,
  required String title,
  String? subtitle,
  List<String> Function(JournalEntry? entry)? tagsOf,
  List<String> suggestions = const [],
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _RecordSheet(
      recordKey: recordKey,
      title: title,
      subtitle: subtitle,
      tagsOf: tagsOf ?? (entry) => entry?.allTags ?? const [],
      suggestions: suggestions,
    ),
  );
}

class _RecordSheet extends HookConsumerWidget {
  const _RecordSheet({
    required this.recordKey,
    required this.title,
    required this.subtitle,
    required this.tagsOf,
    required this.suggestions,
  });

  final String recordKey;
  final String title;
  final String? subtitle;
  final List<String> Function(JournalEntry? entry) tagsOf;
  final List<String> suggestions;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final all = ref.watch(readingJournalProvider).value ?? const {};
    final entry = all[recordKey];
    final journal = ref.read(readingJournalProvider.notifier);
    final memo = useTextEditingController(text: entry?.memo ?? '');
    // メモは打ち終わってから少しして保存する（閉じたときにも保存する）
    final timer = useRef<Timer?>(null);
    void saveMemo() {
      timer.value?.cancel();
      if (memo.text != (entry?.memo ?? '')) {
        unawaited(journal.setMemo(recordKey, memo.text));
      }
    }

    useEffect(() => saveMemo, const []);
    final tags = tagsOf(entry);
    final rating = entry?.rating ?? 0;
    final finishedAt = entry?.finishedAt;

    // ほかの本に付けたタグも候補にする
    final known = <String>{
      ...suggestions,
      for (final e in all.values) ...e.tags,
      ...contentTagKeywords.keys,
    }..removeAll(tags);

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(
          NoveltySpace.xl,
          0,
          NoveltySpace.xl,
          NoveltySpace.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleLarge),
            if (subtitle case final s? when s.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: NoveltySpace.xs),
                child: Text(
                  s,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: NoveltySpace.l),
            // 読了と評価
            Row(
              children: [
                FilterChip(
                  avatar: Icon(
                    finishedAt != null
                        ? Icons.verified
                        : Icons.check_circle_outline,
                    size: 18,
                  ),
                  label: Text(
                    finishedAt != null
                        ? '読了 ${finishedAt.year}/${finishedAt.month}/'
                              '${finishedAt.day}'
                        : '読み終えた',
                  ),
                  selected: finishedAt != null,
                  showCheckmark: false,
                  onSelected: (value) => unawaited(
                    journal.setFinished(recordKey, finished: value),
                  ),
                ),
                const Spacer(),
                for (var i = 1; i <= 5; i++)
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: '$i',
                    // 同じ星をもう一度押すと評価を消す
                    onPressed: () => unawaited(
                      journal.rate(recordKey, rating == i ? 0 : i),
                    ),
                    icon: Icon(
                      i <= rating
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: i <= rating
                          ? const Color(0xFFFFB300)
                          : scheme.outline,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: NoveltySpace.l),
            Text('タグ', style: theme.textTheme.titleSmall),
            const SizedBox(height: NoveltySpace.s),
            Wrap(
              spacing: NoveltySpace.s,
              runSpacing: NoveltySpace.s,
              children: [
                for (final tag in tags)
                  InputChip(
                    label: Text(tag),
                    onDeleted: () =>
                        unawaited(journal.removeTag(recordKey, tag)),
                  ),
                ActionChip(
                  avatar: const Icon(Icons.add, size: 18),
                  label: const Text('タグを付ける'),
                  onPressed: () => unawaited(
                    _addTag(context, journal, recordKey, known.toList()),
                  ),
                ),
              ],
            ),
            const SizedBox(height: NoveltySpace.l),
            Text('メモ', style: theme.textTheme.titleSmall),
            const SizedBox(height: NoveltySpace.s),
            TextField(
              controller: memo,
              minLines: 3,
              maxLines: 8,
              decoration: const InputDecoration(
                hintText: '感想や、覚えておきたいこと',
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.all(
                    Radius.circular(NoveltyRadius.m),
                  ),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (_) {
                timer.value?.cancel();
                timer.value = Timer(const Duration(seconds: 1), saveMemo);
              },
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> _addTag(
  BuildContext context,
  ReadingJournalNotifier journal,
  String key,
  List<String> known,
) async {
  final tag = await showDialog<String>(
    context: context,
    builder: (dialogContext) => _TagDialog(known: known..sort()),
  );
  if (tag != null) await journal.addTag(key, tag);
}

class _TagDialog extends HookWidget {
  const _TagDialog({required this.known});

  final List<String> known;

  @override
  Widget build(BuildContext context) {
    final text = useTextEditingController();
    useListenable(text);
    final q = text.text.trim();
    final matches = [
      for (final t in known)
        if (q.isEmpty || t.contains(q)) t,
    ].take(24);
    return AlertDialog(
      title: const Text('タグを付ける'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: text,
              autofocus: true,
              decoration: const InputDecoration(
                hintText: '例: 恋愛・泣ける・再読したい',
              ),
              onSubmitted: (v) => Navigator.pop(context, v),
            ),
            const SizedBox(height: NoveltySpace.m),
            Wrap(
              spacing: NoveltySpace.s,
              runSpacing: NoveltySpace.xs,
              children: [
                for (final t in matches)
                  ActionChip(
                    label: Text(t),
                    onPressed: () => Navigator.pop(context, t),
                  ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('やめる'),
        ),
        FilledButton(
          onPressed: q.isEmpty ? null : () => Navigator.pop(context, q),
          child: const Text('付ける'),
        ),
      ],
    );
  }
}
