/// ブラウザーでコピーした絵を、順に貼り付けて表紙にする（フォークで追加）。
///
/// Windows 用。検索はいつものブラウザーで開き、絵は本人がコピーする。
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:novelty/covers/cover_batch.dart';
import 'package:novelty/covers/cover_errors.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:url_launcher/url_launcher.dart';

const _channel = MethodChannel('novelty/clipboard');

/// 貼り付けのキー。
const coverPasteKey = SingleActivator(LogicalKeyboardKey.keyV, control: true);

/// コピーされている絵（絵のファイルをコピーしたときも読む。無ければ null）。
Future<Uint8List?> copiedImage() async {
  final copied = await _channel.invokeMethod<Object>('image');
  return switch (copied) {
    final Uint8List bytes => bytes,
    final String path => File(path).readAsBytes(),
    _ => null,
  };
}

/// [jobs] の検索をブラウザーで順に開き、貼り付けられた絵を表紙にする。
///
/// [open] は検索のページの開き方（テストでは差し替える）。
Future<CoverRun> showCoverPasteDialog(
  BuildContext context,
  List<CoverJob> jobs, {
  Future<bool> Function(Uri uri) open = _openBrowser,
}) async {
  final run = CoverRun()..left = jobs.length;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CoverPasteDialog(jobs: jobs, run: run, open: open),
  );
  return run;
}

Future<bool> _openBrowser(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

class _CoverPasteDialog extends StatefulWidget {
  const _CoverPasteDialog({
    required this.jobs,
    required this.run,
    required this.open,
  });

  final List<CoverJob> jobs;
  final CoverRun run;
  final Future<bool> Function(Uri uri) open;

  @override
  State<_CoverPasteDialog> createState() => _CoverPasteDialogState();
}

class _CoverPasteDialogState extends State<_CoverPasteDialog> {
  int _index = 0;
  bool _busy = false;
  String? _message;

  // 前の本に貼った絵。続けて貼り付けを押しても、次の本に付けない
  Uint8List? _last;

  CoverJob get _job => widget.jobs[_index];

  @override
  void initState() {
    super.initState();
    unawaited(_search());
  }

  Future<void> _search() async {
    final query = _job.query;
    var opened = false;
    try {
      opened = await widget.open(
        CustomCovers.searchUri(query.title, author: query.author),
      );
    } on Object catch (e) {
      debugPrint('ブラウザーを開けませんでした: $e');
    }
    if (!opened && mounted) {
      setState(() => _message = 'ブラウザーを開けませんでした。');
    }
  }

  Future<void> _paste() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    final message = await _apply();
    if (!mounted) return;
    setState(() => _busy = false);
    if (message == null) {
      _next();
    } else {
      setState(() => _message = message);
    }
  }

  // うまくいけば null、だめなら知らせ
  Future<String?> _apply() async {
    Uint8List? bytes;
    try {
      bytes = await copiedImage();
    } on Object catch (e) {
      debugPrint('コピーされた絵を読めませんでした: $e');
    }
    if (bytes == null) {
      return 'コピーされた絵がありません。絵を右クリックして「画像をコピー」を選んでください。';
    }
    if (listEquals(bytes, _last)) {
      return 'さっきの本に貼った絵のままです。この本の絵をコピーしてください。';
    }
    // 失敗は、この場で別の絵を貼り直せるので、結果には残さない
    final trial = CoverRun();
    final image = bytes;
    if (!await CoverBatch.apply(trial, _job, () async => image)) {
      return '${coverErrorMessage(trial.failed.keys.first)}。';
    }
    widget.run.saved.add(_job);
    _last = bytes;
    return null;
  }

  Future<void> _skip() async {
    if (_busy) return;
    setState(() => _busy = true);
    await CoverBatch.skip(widget.run, _job);
    if (!mounted) return;
    setState(() => _busy = false);
    _next();
  }

  void _next() {
    widget.run.left--;
    if (_index + 1 >= widget.jobs.length) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _index++;
      _message = null;
    });
    unawaited(_search());
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dim = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
      height: 1.6,
    );
    final query = _job.query;
    return CallbackShortcuts(
      bindings: {coverPasteKey: () => unawaited(_paste())},
      child: Focus(
        autofocus: true,
        child: AlertDialog(
          title: Text('${_index + 1} / ${widget.jobs.length}'),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    query.title,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (query.author case final author?)
                    Text(author, style: dim),
                  const SizedBox(height: NoveltySpace.m),
                  Text(
                    'ブラウザーで絵を右クリックし、「画像をコピー」を選びます。'
                    'ここに戻って貼り付けると、次の本の検索が開きます。',
                    style: dim,
                  ),
                  const SizedBox(height: NoveltySpace.m),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      icon: const Icon(Icons.content_paste),
                      label: const Text('絵を貼り付け（Ctrl+V）'),
                      onPressed: _busy ? null : () => unawaited(_paste()),
                    ),
                  ),
                  if (_message case final message?)
                    Padding(
                      padding: const EdgeInsets.only(top: NoveltySpace.s),
                      child: Text(
                        message,
                        style: TextStyle(color: theme.colorScheme.error),
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => unawaited(_search()),
              child: const Text('検索を開き直す'),
            ),
            TextButton(
              onPressed: _busy ? null : () => unawaited(_skip()),
              child: const Text('とばす'),
            ),
            TextButton(
              onPressed: _busy ? null : () => Navigator.of(context).pop(),
              child: const Text('終わる'),
            ),
          ],
        ),
      ),
    );
  }
}
