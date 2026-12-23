import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/listening_sheet.dart';
import 'package:novelty/read_aloud/ui/reading_dictionary_sheet.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/utils/settings_provider.dart';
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

/// 読み上げ中に画面下に出す操作ボタン。
class ReadAloudBar extends StatelessWidget {
  /// コンストラクタ。
  const ReadAloudBar({required this.controller, super.key});

  /// 読み上げの操作対象。
  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final total = controller.document.segments.length;
    final position = total == 0 ? 0.0 : (controller.index + 1) / total;
    final direction = controller.acting > 0
        ? controller.currentDirection
        : null;
    return Material(
      elevation: 6,
      shadowColor: Colors.black38,
      borderRadius: BorderRadius.circular(24),
      color: scheme.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // 本全体のうち、どこまで読み上げたか
          LinearProgressIndicator(
            value: position,
            minHeight: 3,
            backgroundColor: scheme.primary.withValues(alpha: 0.12),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 8, 0),
            child: Row(
              children: [
                // 今の文をどう演じているか（演技を切っているときは出さない）
                if (direction != null) ...[
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      direction.emotion == SpeechEmotion.neutral
                          ? direction.role.label
                          : '${direction.role.label}・'
                                '${direction.emotion.label}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: scheme.onSecondaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                ],
                // VOICEVOX が使えず端末の声で読んでいるときは知らせる
                Expanded(
                  child: ValueListenableBuilder<String?>(
                    valueListenable: VoicevoxEngine.lastError,
                    builder: (context, error, _) => error == null
                        ? const SizedBox.shrink()
                        : Text(
                            'VOICEVOX 失敗→端末の声',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: scheme.error,
                            ),
                          ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => unawaited(
                    showListeningSheet(context, controller),
                  ),
                  icon: const Icon(Icons.expand_less),
                  label: Text(
                    '${controller.index + 1} / $total 文',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                ),
                const SizedBox(width: 8),
              ],
            ),
          ),
          // 操作は親指の届く真ん中に、再生を大きく
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                // 読み間違いを直す辞書（今の文を見ながら登録できる）
                IconButton(
                  icon: const Icon(Icons.spellcheck),
                  tooltip: '読み方の辞書',
                  onPressed: () => unawaited(
                    showReadingDictionarySheet(context, controller: controller),
                  ),
                ),
                IconButton(
                  iconSize: 30,
                  icon: const Icon(Icons.skip_previous_rounded),
                  tooltip: '前の文',
                  onPressed: () => unawaited(controller.previous()),
                ),
                SizedBox(
                  width: 56,
                  height: 56,
                  child: IconButton.filled(
                    iconSize: 32,
                    icon: Icon(
                      controller.isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    tooltip: controller.isPlaying ? '一時停止' : '再開',
                    onPressed: () => unawaited(
                      controller.isPlaying
                          ? controller.pause()
                          : controller.resume(),
                    ),
                  ),
                ),
                IconButton(
                  iconSize: 30,
                  icon: const Icon(Icons.skip_next_rounded),
                  tooltip: '次の文',
                  onPressed: () => unawaited(controller.next()),
                ),
                IconButton(
                  icon: const Icon(Icons.stop_rounded),
                  tooltip: '停止',
                  onPressed: () => unawaited(controller.stop()),
                ),
              ],
            ),
          ),
        ],
      ),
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
