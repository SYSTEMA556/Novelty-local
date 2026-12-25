import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/listening_sheet.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

/// 画面を消さない設定を切り替える（失敗しても読書は続けられるため無視する）。
Future<void> setReaderWakelock({required bool enabled}) async {
  try {
    await WakelockPlus.toggle(enable: enabled);
  } on Object catch (e) {
    debugPrint('Failed to toggle wakelock: $e');
  }
}

/// 閲覧設定の読み上げの項目（速さ・高さ・演技・声）を [controller] に反映する。
void applyReadAloudSettings(
  ReadAloudController controller,
  AppSettings? settings,
) {
  String? voice(String? name) =>
      name == null || name.isEmpty ? null : name;
  controller.setVoice(
    rate: settings?.ttsRate ?? 0.5,
    pitch: settings?.ttsPitch ?? 1,
    acting: (settings?.ttsActing ?? 60) / 100,
    narrationVoice: voice(settings?.ttsNarrationVoice),
    dialogueVoice: voice(settings?.ttsDialogueVoice),
    // 標準は2文先、全力は最大8文先まで作り溜める（実際の深さは Android 側が決める）
    prefetchAhead: (settings?.ttsPerformance ?? 1) == 0 ? 2 : 8,
  );
  unawaited(
    VoicevoxBridge.configure(
      performance: settings?.ttsPerformance ?? 1,
      cacheMb: settings?.ttsCacheMb ?? 300,
    ),
  );
}

/// 読み上げ中に画面下に出す、小さな再生バー（Audible のミニプレイヤー）。
///
/// 表紙・題名・いま読んでいる文・30秒戻す・再生を1行に並べる。
/// バーを押すと、全画面の「再生中」画面が開く。
class ReadAloudBar extends StatelessWidget {
  /// コンストラクタ。
  const ReadAloudBar({required this.controller, super.key});

  /// 読み上げの操作対象。
  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = controller;
    final position = listeningProgress(c.document, c.index, c.speed).fraction;
    final direction = c.acting > 0 ? c.currentDirection : null;
    final scope = c.dictionaryScope ?? '';
    final seed = scope.startsWith('local')
        ? 'local:${c.mediaSubtitle ?? ''}'
        : (c.mediaTitle ?? scope);
    final bar = Theme(
      data: NoveltyStage.theme(
        fontFamily: theme.textTheme.bodyMedium?.fontFamily,
      ),
      child: Material(
        elevation: 8,
        shadowColor: Colors.black54,
        borderRadius: BorderRadius.circular(NoveltyRadius.m),
        color: NoveltyStage.surface,
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => unawaited(showListeningSheet(context, c)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 本全体のうち、どこまで読み上げたか
              LinearProgressIndicator(
                value: position,
                minHeight: 3,
                color: NoveltyStage.accent,
                backgroundColor: NoveltyStage.surfaceHigh,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 8, 4, 8),
                child: Row(
                  children: [
                    BookSpine(
                      title: c.mediaTitle ?? '朗読',
                      colorSeed: seed,
                      coverKey: c.dictionaryScope,
                    ),
                    const SizedBox(width: NoveltySpace.m),
                    Expanded(
                      child: Tooltip(
                        message: '朗読プレイヤーを開く',
                        child: _BarTitle(controller: c, role: direction),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.replay_30),
                      color: NoveltyStage.text,
                      tooltip: '約30秒戻る',
                      onPressed: () => unawaited(c.seekBySeconds(-30)),
                    ),
                    SizedBox.square(
                      dimension: 48,
                      child: IconButton.filled(
                        iconSize: 28,
                        style: IconButton.styleFrom(
                          backgroundColor: NoveltyStage.accent,
                          foregroundColor: NoveltyStage.onAccent,
                        ),
                        icon: Icon(
                          c.isPlaying
                              ? Icons.pause_rounded
                              : Icons.play_arrow_rounded,
                        ),
                        tooltip: c.isPlaying ? '一時停止' : '再開',
                        onPressed: () => unawaited(
                          c.isPlaying ? c.pause() : c.resume(),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded),
                      color: NoveltyStage.textDim,
                      tooltip: '読み上げを終える',
                      onPressed: () => unawaited(c.stop()),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640),
        child: bar,
      ),
    );
  }
}

/// 小さな再生バーの文字（題名と、いま読んでいる文・役）。
class _BarTitle extends StatelessWidget {
  const _BarTitle({required this.controller, this.role});

  final ReadAloudController controller;
  final SpeechDirection? role;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final direction = role;
    final now = controller.currentSegment?.text.trim() ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          controller.mediaTitle ?? '朗読',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.labelLarge?.copyWith(
            color: NoveltyStage.text,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            // 今の文をどう演じているか（演技を切っているときは出さない）
            if (direction != null) ...[
              Flexible(
                child: Text(
                  direction.emotion == SpeechEmotion.neutral
                      ? direction.role.label
                      : '${direction.role.label}・${direction.emotion.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: NoveltyStage.accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            Expanded(
              // VOICEVOX が使えず端末の声で読んでいるときは知らせる
              child: ValueListenableBuilder<String?>(
                valueListenable: VoicevoxEngine.lastError,
                builder: (context, error, _) => Text(
                  error == null ? now : 'VOICEVOX 失敗→端末の声',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: error == null
                        ? NoveltyStage.textDim
                        : theme.colorScheme.error,
                  ),
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// 読み上げの開始位置の選択肢。
class ReadAloudStartOption {
  /// コンストラクタ。
  const ReadAloudStartOption({
    required this.icon,
    required this.title,
    required this.segmentIndex,
    this.subtitle,
  });

  /// アイコン。
  final IconData icon;

  /// 表示名。
  final String title;

  /// 補足。
  final String? subtitle;

  /// 読み始める文の番号。
  final int segmentIndex;
}

/// どこから読み上げるかを選ぶシートを出し、選ばれた文の番号を返す。
///
/// キャンセルなら null。
Future<int?> showReadAloudStartSheet(
  BuildContext context,
  List<ReadAloudStartOption> options,
) {
  return showModalBottomSheet<int>(
    context: context,
    useSafeArea: true,
    builder: (sheetContext) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'どこから読み上げますか？',
                style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          for (final option in options)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 24),
              leading: Icon(
                option.icon,
                color: Theme.of(sheetContext).colorScheme.primary,
              ),
              title: Text(
                option.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              subtitle: option.subtitle == null ? null : Text(option.subtitle!),
              onTap: () => Navigator.pop(sheetContext, option.segmentIndex),
            ),
        ],
      ),
    ),
  );
}

/// 読み上げる文が無いことを知らせる。
void showNothingToReadAloud(BuildContext context) {
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(const SnackBar(content: Text('読み上げる文がありません')));
}

/// [document] を見ている位置（全体の割合）から読むときの文の番号。
int segmentIndexForFraction(SpeechDocument document, double fraction) =>
    document.segmentIndexAtProgress(fraction);
