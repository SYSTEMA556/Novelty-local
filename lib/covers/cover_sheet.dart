import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:novelty/covers/cover_batch.dart';
import 'package:novelty/covers/cover_errors.dart';
import 'package:novelty/covers/cover_paste.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:url_launcher/url_launcher.dart';

/// 「表紙を変える」の画面を開く（フォークで追加）。
Future<void> showCoverSheet(
  BuildContext context, {
  required String coverKey,
  required String title,
  required String colorSeed,
  String? author,
}) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _CoverSheet(
    coverKey: coverKey,
    title: title,
    colorSeed: colorSeed,
    author: author,
  ),
);

class _CoverSheet extends StatefulWidget {
  const _CoverSheet({
    required this.coverKey,
    required this.title,
    required this.colorSeed,
    required this.author,
  });

  final String coverKey;
  final String title;
  final String colorSeed;
  final String? author;

  @override
  State<_CoverSheet> createState() => _CoverSheetState();
}

class _CoverSheetState extends State<_CoverSheet> {
  // うまくいかなかったときの知らせ
  String? _message;

  // アプリの中で画像検索を開き、押された絵を表紙にする
  Future<void> _pickFromWeb() async {
    setState(() => _message = null);
    String? message;
    try {
      final run = await CoverBatch.run([_job]);
      message = _failureOf(run);
    } on Object catch (e) {
      debugPrint('画像検索から表紙を選べませんでした: $e');
      message = '画像検索を開けませんでした。';
    }
    if (mounted && message != null) setState(() => _message = message);
  }

  // ブラウザーでコピーした絵を表紙にする（Windows）
  Future<void> _paste() async {
    setState(() => _message = null);
    String? message;
    try {
      final bytes = await copiedImage();
      if (bytes == null) {
        message = 'コピーされた絵がありません。';
      } else {
        final run = CoverRun();
        await CoverBatch.apply(run, _job, () async => bytes);
        message = _failureOf(run);
      }
    } on Object catch (e) {
      debugPrint('コピーされた絵を読めませんでした: $e');
      message = 'コピーされた絵を読めませんでした。';
    }
    if (mounted && message != null) setState(() => _message = message);
  }

  CoverJob get _job => CoverJob(
    query: (title: widget.title, author: widget.author),
    coverKeys: [widget.coverKey],
  );

  String? _failureOf(CoverRun run) => run.failed.isEmpty
      ? null
      : '${coverErrorMessage(run.failed.keys.first)}。';

  Future<void> _search() async {
    setState(() => _message = null);
    await CustomCovers.startSearch(
      CoverTarget(coverKey: widget.coverKey, title: widget.title),
    );
    final opened = await launchUrl(
      CustomCovers.searchUri(widget.title, author: widget.author),
      mode: LaunchMode.externalApplication,
    );
    if (!opened && mounted) {
      setState(() => _message = 'ブラウザーを開けませんでした。');
    }
  }

  Future<void> _pick() async {
    setState(() => _message = null);
    try {
      final result = await FilePicker.platform.pickFiles(type: FileType.image);
      final path = result?.files.singleOrNull?.path;
      if (path == null) return;
      await CustomCovers.save(
        widget.coverKey,
        await File(path).readAsBytes(),
      );
      if (mounted) Navigator.of(context).pop();
    } on FormatException catch (e) {
      if (mounted) setState(() => _message = '${e.message}。');
    } on Object catch (e) {
      debugPrint('表紙の絵を選べませんでした: $e');
      if (mounted) setState(() => _message = '絵を読み込めませんでした。');
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isAndroid = defaultTargetPlatform == TargetPlatform.android;
    final isWindows = defaultTargetPlatform == TargetPlatform.windows;
    final page = SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: NoveltySpace.l),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NoveltySpace.xl,
                NoveltySpace.s,
                NoveltySpace.xl,
                NoveltySpace.l,
              ),
              child: Row(
                children: [
                  SizedBox(
                    width: 84,
                    child: BookCover(
                      dense: true,
                      title: widget.title,
                      author: widget.author,
                      colorSeed: widget.colorSeed,
                      coverKey: widget.coverKey,
                      onTap: () {},
                    ),
                  ),
                  const SizedBox(width: NoveltySpace.l),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '表紙を変える',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: NoveltySpace.xs),
                        Text(
                          widget.title,
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (isAndroid)
              ListTile(
                leading: const Icon(Icons.travel_explore),
                title: const Text('ネットで探す'),
                subtitle: const Text('絵を1回押すだけで表紙になります'),
                onTap: () => unawaited(_pickFromWeb()),
              )
            else
              ListTile(
                leading: const Icon(Icons.travel_explore),
                title: const Text('ネットで探す'),
                subtitle: Text(
                  isWindows
                      ? '絵を右クリック →「画像をコピー」→ 下の貼り付け'
                      : '気に入った画像を保存して、下から選んでください',
                ),
                onTap: () => unawaited(_search()),
              ),
            if (isWindows)
              ListTile(
                leading: const Icon(Icons.content_paste),
                title: const Text('コピーした絵を貼り付け（Ctrl+V）'),
                onTap: () => unawaited(_paste()),
              ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('端末の画像から選ぶ'),
              onTap: () => unawaited(_pick()),
            ),
            if (isAndroid)
              ListTile(
                leading: const Icon(Icons.open_in_browser),
                title: const Text('ブラウザーで探す'),
                subtitle: const Text('画像を長押し →「画像を共有」→「表紙にする」'),
                onTap: () => unawaited(_search()),
              ),
            ValueListenableBuilder(
              valueListenable: CustomCovers.files,
              builder: (context, _, _) =>
                  CustomCovers.of(widget.coverKey) == null
                  ? const SizedBox.shrink()
                  : ListTile(
                      leading: const Icon(Icons.undo),
                      title: const Text('元の表紙に戻す'),
                      onTap: () =>
                          unawaited(CustomCovers.remove(widget.coverKey)),
                    ),
            ),
            if (_message case final message?)
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: NoveltySpace.xl,
                ),
                child: Text(
                  message,
                  style: TextStyle(color: theme.colorScheme.error),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NoveltySpace.xl,
                NoveltySpace.m,
                NoveltySpace.xl,
                0,
              ),
              child: Text(
                '選んだ絵は、この端末の中だけに保存します。'
                '表紙の絵にも著作権があるので、自分で楽しむ範囲で使ってください。',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (!isWindows) return page;
    return CallbackShortcuts(
      bindings: {coverPasteKey: () => unawaited(_paste())},
      child: Focus(autofocus: true, child: page),
    );
  }
}

/// 共有された絵を、探していた本の表紙にするか尋ねる。
///
/// 表紙にしたら true。
Future<bool> confirmSharedCover(
  BuildContext context, {
  required CoverTarget target,
  required Uint8List bytes,
}) async {
  final accepted = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('この絵を表紙にしますか？'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 140,
            child: AspectRatio(
              aspectRatio: bookCoverAspectRatio,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: Image.memory(
                  bytes,
                  fit: BoxFit.cover,
                  alignment: Alignment.topCenter,
                  cacheWidth: 560,
                  errorBuilder: (_, _, _) =>
                      const Center(child: Icon(Icons.broken_image_outlined)),
                ),
              ),
            ),
          ),
          const SizedBox(height: NoveltySpace.m),
          Text(
            target.title,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('やめる'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('表紙にする'),
        ),
      ],
    ),
  );
  if (accepted != true) return false;
  await CustomCovers.save(target.coverKey, bytes);
  await CustomCovers.finishSearch();
  return true;
}
