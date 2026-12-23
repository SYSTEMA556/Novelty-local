/// 「データとストレージ」に置く、Novelty-local のデータのバックアップ（フォークで追加）。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/backup/novelty_local_backup.dart';
import 'package:novelty/bookmarks/web_pins.dart';
import 'package:novelty/local_library/data/local_library_providers.dart';
import 'package:novelty/read_aloud/playlist/read_aloud_playlist.dart';
import 'package:novelty/read_aloud/pronunciation/reading_dictionary.dart';
import 'package:novelty/reader/web_reading_positions.dart';
import 'package:novelty/reading_records/reading_journal.dart';

/// 読書の記録・ローカルの本棚の情報・しおり・辞書のバックアップ。
class LocalDataBackupSection extends ConsumerWidget {
  /// コンストラクタ。
  const LocalDataBackupSection({super.key});

  Future<void> _export(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await exportLocalBackup();
      if (path == null) return;
      messenger.showSnackBar(SnackBar(content: Text('保存しました：$path')));
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('保存できませんでした：$e')));
    }
  }

  Future<void> _import(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('読書のデータを戻しますか？'),
        content: const Text(
          '読書の記録・しおり・読書位置・辞書・作者のルールなどが、'
          'バックアップの内容に置き換わります。\n\n'
          '本文は入っていません。新しい端末では、先に元のファイルやフォルダを'
          '取り込んでから戻すと、手で直した作品名や作者もつながります。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('やめる'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('ファイルを選ぶ'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final summary = await importLocalBackup();
      if (summary == null) return;
      // 読み込み済みのデータを捨てて、戻したファイルから読み直す
      ref
        ..invalidate(localLibraryStoreProvider)
        ..invalidate(localWorksProvider)
        ..invalidate(readingPositionsProvider)
        ..invalidate(metaRulesProvider)
        ..invalidate(authorProfilesProvider)
        ..invalidate(localTextOptionsProvider)
        ..invalidate(readAloudPlaylistProvider)
        ..invalidate(readingJournalProvider)
        ..invalidate(webPinsProvider)
        ..invalidate(webReadingPositionsProvider);
      await ReadingDictionary.shared.loadShared();
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            [
              '${summary.files} 個のデータを戻しました',
              if (summary.mergedWorks > 0)
                '（作品名などの手直し ${summary.mergedWorks} 件）',
              if (summary.castFailed) '。配役だけ保存できず、以前の設定を維持しました。',
            ].join(),
          ),
        ),
      );
    } on FormatException catch (e) {
      messenger.showSnackBar(SnackBar(content: Text(e.message)));
    } on Object catch (e) {
      messenger.showSnackBar(SnackBar(content: Text('戻せませんでした：$e')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            '読書のデータのバックアップ',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            [
              '読了・評価・メモ・タグ、しおり、読書位置、読みの辞書、',
              'ローカルの本棚の情報（作者のルール・手直し・連続再生リスト）を',
              '1つの zip に保存します。上のデータベースとは別です。本文は入りません。',
            ].join(),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.textTheme.bodySmall?.color,
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.archive_outlined),
          title: const Text('読書のデータを保存'),
          subtitle: const Text('novelty-local_日付.zip を作ります'),
          onTap: () => unawaited(_export(context)),
        ),
        ListTile(
          leading: const Icon(Icons.unarchive_outlined),
          title: const Text('読書のデータを戻す'),
          subtitle: const Text('保存した zip から戻します'),
          onTap: () => unawaited(_import(context, ref)),
        ),
      ],
    );
  }
}
