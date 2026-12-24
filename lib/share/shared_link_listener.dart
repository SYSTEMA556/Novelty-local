import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novelty/covers/cover_sheet.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/router/router.dart';
import 'package:novelty/share/novel_link.dart';
import 'package:novelty/utils/settings_provider.dart';

/// ほかのアプリの「共有」で渡された作品を開く（Android。フォークで追加）。
/// 絵を渡されたら、表紙を探していた本の表紙にする。
///
/// 渡されたものは Android 側（MainActivity）が預かっていて、起動したときと、
/// 新しく届いたときに取りに行く。
class SharedLinkListener extends ConsumerStatefulWidget {
  /// コンストラクタ。
  const SharedLinkListener({required this.child, super.key});

  /// ラップする子ウィジェット。
  final Widget child;

  @override
  ConsumerState<SharedLinkListener> createState() => _SharedLinkListenerState();
}

class _SharedLinkListenerState extends ConsumerState<SharedLinkListener> {
  static const _channel = MethodChannel('novelty/share');

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'arrived') await _take();
    });
    unawaited(_take());
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _take() async {
    final Map<String, String?>? shared;
    try {
      shared = await _channel.invokeMapMethod<String, String?>('take');
    } on MissingPluginException {
      return; // Android 以外
    }
    if (shared == null || !mounted) return;
    if (shared['image'] case final path?) {
      await _useAsCover(File(path));
      return;
    }
    final text = shared['text'];
    if (text == null) return;
    final link = NovelLink.find(text);
    if (link == null) {
      // 表紙を探している途中に、画像ではなくページの URL を共有した
      final searching = await CustomCovers.searching();
      if (!mounted) return;
      _say(
        searching == null
            ? 'なろう・カクヨムの作品の URL が見つかりませんでした'
            : '表紙にするには、画像を長押しして「画像を共有」を選んでください',
      );
      return;
    }
    if (link.source.isAdult) {
      final settings = await ref.read(settingsProvider.future);
      if (!mounted) return;
      if (!settings.adultSitesEnabled) {
        _say('成人向けの作品です。「もっと」で成人向けサイトを使う設定にすると開けます');
        return;
      }
    }
    // 話を開くときも作品の画面を先に積み、戻るボタンで目次へ行けるようにする
    unawaited(
      NovelDetailRoute(
        source: link.source.name,
        workId: link.workId,
      ).push<void>(context),
    );
    if (link.episode case final episode? when episode > 0) {
      unawaited(
        NovelEpisodeRoute(
          source: link.source.name,
          workId: link.workId,
          episode: episode,
        ).push<void>(context),
      );
    }
  }

  // 共有された絵を、「ブラウザーで探す」を押した本の表紙にする
  Future<void> _useAsCover(File file) async {
    try {
      final target = await CustomCovers.searching();
      if (!mounted) return;
      if (target == null) {
        _say('先に、表紙を変えたい本の「表紙を変える」→「ブラウザーで探す」を押してください');
        return;
      }
      final bytes = await file.readAsBytes();
      if (!mounted) return;
      final saved = await confirmSharedCover(
        context,
        target: target,
        bytes: bytes,
      );
      if (saved && mounted) _say('『${target.title}』の表紙を変えました');
    } on FormatException catch (e) {
      if (mounted) _say(e.message);
    } on Object catch (e) {
      debugPrint('共有された絵を表紙にできませんでした: $e');
      if (mounted) _say('絵を読み込めませんでした');
    } finally {
      try {
        if (file.existsSync()) file.deleteSync();
      } on FileSystemException {
        // 一時ファイルなので、消せなくても困らない
      }
    }
  }

  void _say(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => widget.child;
}
