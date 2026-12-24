import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novelty/backup/local_backup_section.dart';
import 'package:novelty/database/database.dart';
import 'package:novelty/database/database_maintenance.dart';
import 'package:novelty/services/backup_service.dart';
import 'package:novelty/utils/settings_provider.dart';

/// データとストレージページ
/// データベース全体のバックアップ・復元機能を提供
class DataStoragePage extends ConsumerStatefulWidget {
  /// コンストラクタ
  const DataStoragePage({super.key, this.backupService});

  /// バックアップサービス
  final BackupService? backupService;

  @override
  ConsumerState<DataStoragePage> createState() => _DataStoragePageState();
}

class _DataStoragePageState extends ConsumerState<DataStoragePage> {
  /// バックアップサービス。
  /// インポートでDBインスタンスが差し替わるため、
  /// 使用のたびに現在のプロバイダーから生成する。
  BackupService get _backupService =>
      widget.backupService ?? BackupService(ref.read(appDatabaseProvider));

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('データとストレージ'),
      ),
      body: ListView(
        children: [
          _buildDatabaseBackupSection(),
          const Divider(),
          // フォークで足したデータ（記録・しおり・辞書など）のバックアップ
          const LocalDataBackupSection(),
          const Divider(),
          _buildDownloadSection(),
          const Divider(),
          _buildStorageSection(),
        ],
      ),
    );
  }

  /// 一括ダウンロードの間隔（フォークで追加）
  Widget _buildDownloadSection() {
    final theme = Theme.of(context);
    final settings = ref.watch(settingsProvider).value;
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(
              '読んだ話を自動で保存する',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            subtitle: Text(
              [
                '切ると、端末に残るのは自分でダウンロードした話だけになります。',
                '保存済みの話は、切っても消えません。',
              ].join(),
            ),
            value: settings?.autoSaveEpisodes ?? true,
            onChanged: settings == null
                ? null
                : (value) => unawaited(
                    ref
                        .read(settingsProvider.notifier)
                        .setAutoSaveEpisodes(enabled: value),
                  ),
          ),
          const SizedBox(height: 16),
          Text(
            'ダウンロードの間隔',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            [
              '一括ダウンロードのとき、1話ごとにこの時間をあけます。',
              '長くするほどサイトにやさしく、終わるまでに時間がかかります。',
            ].join(),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 1, label: Text('1秒')),
              ButtonSegment(value: 2, label: Text('2秒')),
              ButtonSegment(value: 3, label: Text('3秒')),
              ButtonSegment(value: 5, label: Text('5秒')),
            ],
            selected: {settings?.downloadIntervalSec ?? 1},
            emptySelectionAllowed: true,
            showSelectedIcon: false,
            onSelectionChanged: settings == null
                ? null
                : (value) {
                    if (value.isEmpty) return;
                    unawaited(
                      ref
                          .read(settingsProvider.notifier)
                          .setDownloadIntervalSec(value.first),
                    );
                  },
          ),
        ],
      ),
    );
  }

  /// データベースバックアップセクションを構築
  Widget _buildDatabaseBackupSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            'データベースのバックアップ',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
          child: Text(
            'すべてのデータ(ライブラリ、履歴、ダウンロード済み小説)をバックアップ・復元します',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).textTheme.bodySmall?.color,
            ),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.save_alt),
          title: const Text('データベースをエクスポート'),
          subtitle: const Text('すべてのデータをバックアップファイルに保存'),
          onTap: _exportDatabase,
        ),
        ListTile(
          leading: const Icon(Icons.upload_file),
          title: const Text('データベースをインポート'),
          subtitle: const Text('バックアップファイルからすべてのデータを復元'),
          onTap: _importDatabase,
        ),
      ],
    );
  }

  /// データベース全体をエクスポート
  Future<void> _exportDatabase() async {
    String? filePath;
    Object? error;
    try {
      filePath = await runWithDatabaseMaintenance(
        ref,
        label: 'データベースをエクスポートしています…',
        task: _backupService.exportDatabaseToFile,
      );
    } on Object catch (e) {
      error = e;
    }

    if (!mounted) return;

    if (error != null) {
      unawaited(_showErrorDialog('エクスポートに失敗しました', error.toString()));
      return;
    }
    if (filePath == null) {
      _showSnackBar('エクスポートをキャンセルしました');
      return;
    }

    // VACUUM INTO は接続を維持したまま整合性のあるコピーを取得
    // できるため、エクスポート後のデータベース再初期化は不要。
    await _showSuccessDialog(
      'データベースのエクスポートが完了しました',
      'バックアップファイルを保存しました:\n$filePath',
    );
  }

  /// ストレージ設定セクションを構築
  Widget _buildStorageSection() {
    final settingsAsync = ref.watch(settingsProvider);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Text(
            'ストレージ設定',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        settingsAsync.when(
          data: (settings) => const SizedBox.shrink(),
          loading: () => const ListTile(
            title: Text('読み込み中...'),
            leading: CircularProgressIndicator(),
          ),
          error: (err, stack) => ListTile(title: Text('エラー: $err')),
        ),
        // フォークで追加：ライブラリから外した作品のデータを片付ける
        ListTile(
          leading: const Icon(Icons.cleaning_services_outlined),
          title: const Text('使っていないデータを整理'),
          subtitle: Text(
            [
              'ライブラリから外した作品の情報・ダウンロード済みの話を消して、',
              'バックアップを小さくします',
            ].join(),
          ),
          onTap: () => unawaited(_cleanUpUnusedData()),
        ),
        ListTile(
          leading: const Icon(Icons.delete_sweep),
          title: const Text('キャッシュを削除'),
          subtitle: const Text('一時ファイルとキャッシュを削除します'),
          enabled: false, // TODO(L4Ph): Implement cache clearing logic
          onTap: _clearCache,
        ),
      ],
    );
  }

  /// 使っていないデータを整理する（フォークで追加）。
  Future<void> _cleanUpUnusedData() async {
    final keepHistory = await showDialog<bool>(
      context: context,
      builder: (context) => const _CleanUpDialog(),
    );
    if (keepHistory == null || !mounted) return;

    UnusedDataCleanup? result;
    Object? error;
    try {
      result = await runWithDatabaseMaintenance(
        ref,
        label: '使っていないデータを整理しています…',
        task: () => ref
            .read(appDatabaseProvider)
            .cleanUpUnusedNovels(keepHistory: keepHistory),
      );
    } on Object catch (e) {
      error = e;
    }
    if (!mounted) return;
    if (error != null || result == null) {
      unawaited(_showErrorDialog('整理に失敗しました', '$error'));
      return;
    }
    await _showSuccessDialog(
      '整理しました',
      [
        '作品：${result.novels} 件',
        'ダウンロード済みの話：${result.episodes} 話',
        if (!keepHistory) '閲覧履歴：${result.history} 件',
      ].join('\n'),
    );
  }

  /// キャッシュを削除
  Future<void> _clearCache() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('キャッシュの削除'),
        content: const Text('一時ファイルを削除しますか？\nダウンロードした小説は削除されません。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('削除'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;

    try {
      // TODO(L4Ph): Implement actual cache clearing logic here
      // For now, we simulate a delay
      await Future<void>.delayed(const Duration(seconds: 1));

      if (mounted) {
        unawaited(_showSuccessDialog('完了', 'キャッシュを削除しました'));
      }
    } on Exception catch (e) {
      if (mounted) {
        unawaited(_showErrorDialog('エラー', 'キャッシュの削除に失敗しました: $e'));
      }
    }
  }

  /// データベース全体をインポート
  Future<void> _importDatabase() async {
    // 確認ダイアログを表示
    final confirmed = await _showImportConfirmDialog();
    if (confirmed != true) {
      return;
    }

    // ステージング(バックアップファイルの読み込み)。
    // この段階ではDB接続もDBファイルも変更されない。
    ImportStagedResult? staged;
    Object? error;
    try {
      staged = await runWithDatabaseMaintenance(
        ref,
        label: 'バックアップファイルを読み込んでいます…',
        task: _backupService.stageImport,
      );
    } on Object catch (e) {
      error = e;
    }

    if (!mounted) return;

    if (error != null) {
      unawaited(_showErrorDialog('インポートに失敗しました', error.toString()));
      return;
    }
    if (staged == null || staged.cancelled) {
      _showSnackBar('インポートをキャンセルしました');
      return;
    }

    // 読み込みが完了したので、データベースを切り替える。
    // 切り替え中は画面全体がアンマウントされて再初期化されるため、
    // 結果は再初期化後にスナックバーで通知される
    // (importSwapResultProvider 経由)。
    startImportSwap(
      ref,
      payload: ImportSwapPayload(
        pendingFilePath: staged.pendingFilePath!,
        backupVersion: staged.backupVersion,
      ),
    );
  }

  /// インポート確認ダイアログを表示
  Future<bool?> _showImportConfirmDialog() async {
    return showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('データベースを復元しますか?'),
        content: const Text(
          '現在のすべてのデータが置き換えられます。\n'
          'この操作は取り消せません。\n\n'
          '続行しますか?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('キャンセル'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('復元する'),
          ),
        ],
      ),
    );
  }

  /// 成功ダイアログを表示
  Future<void> _showSuccessDialog(String title, String message) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }

  /// スナックバーを表示
  void _showSnackBar(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  /// エラーダイアログを表示
  Future<void> _showErrorDialog(String title, String message) {
    return showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('OK'),
          ),
        ],
      ),
    );
  }
}

/// 使っていないデータを整理する前の確認（フォークで追加）。
///
/// 閲覧履歴だけに残っている作品も消すかを選ぶ。閉じると null、
/// 「整理する」で「履歴の作品を残すか」を返す。
class _CleanUpDialog extends StatefulWidget {
  const _CleanUpDialog();

  @override
  State<_CleanUpDialog> createState() => _CleanUpDialogState();
}

class _CleanUpDialogState extends State<_CleanUpDialog> {
  bool _alsoHistory = false;

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('使っていないデータを整理'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            [
              'ライブラリに入っていない作品の、作品情報・目次・',
              'ダウンロード済みの話を消します。',
              'ライブラリの作品と、そのしおり・進み具合は消えません。',
            ].join(),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            value: _alsoHistory,
            onChanged: (v) => setState(() => _alsoHistory = v ?? false),
            title: const Text('閲覧履歴だけに残っている作品も消す'),
            subtitle: const Text('その作品の閲覧履歴も消えます'),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('キャンセル'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(!_alsoHistory),
          child: const Text('整理する'),
        ),
      ],
    );
  }
}
