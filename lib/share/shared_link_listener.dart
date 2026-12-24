import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novelty/router/router.dart';
import 'package:novelty/share/novel_link.dart';
import 'package:novelty/utils/settings_provider.dart';

/// ほかのアプリの「共有」で渡された作品を開く（Android。フォークで追加）。
///
/// 文字は Android 側（MainActivity）が預かっていて、起動したときと、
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
    final String? text;
    try {
      text = await _channel.invokeMethod<String>('take');
    } on MissingPluginException {
      return; // Android 以外
    }
    if (text == null || !mounted) return;
    final link = NovelLink.find(text);
    if (link == null) {
      _say('なろう・カクヨムの作品の URL が見つかりませんでした');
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

  void _say(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  @override
  Widget build(BuildContext context) => widget.child;
}
