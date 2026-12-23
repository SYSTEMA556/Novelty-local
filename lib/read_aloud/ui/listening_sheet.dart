import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/voice_cast.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_models.dart';

/// 本文から開く朗読プレイヤー。
Future<void> showListeningSheet(
  BuildContext context,
  ReadAloudController controller,
) async {
  await VoicevoxModels.refresh();
  if (!context.mounted) return;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _Player(controller),
  );
}

class _Player extends StatefulWidget {
  const _Player(this.controller);
  final ReadAloudController controller;

  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _assign(String scope, String name, String? voice) async {
    if (name.trim().isEmpty) return;
    await VoiceCast.assign(scope, name.trim(), voice);
    if (mounted) setState(_name.clear);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    final scope = c.dictionaryScope;
    final theme = Theme.of(context);
    final voices = voicevoxCharacters.where(
      (v) => VoicevoxModels.installed.value?.contains(v.model) ?? false,
    );
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(c.mediaTitle ?? '朗読', style: theme.textTheme.titleLarge),
            ListenableBuilder(
              listenable: c,
              builder: (context, _) => Column(
                children: [
                  const SizedBox(height: 16),
                  Card.filled(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        c.currentSegment?.text ?? '',
                        style: theme.textTheme.titleMedium?.copyWith(
                          height: 1.7,
                        ),
                      ),
                    ),
                  ),
                  Slider(
                    value: c.index.toDouble(),
                    max: (c.document.segments.length - 1).clamp(1, 1 << 31)
                        .toDouble(),
                    onChanged: c.document.segments.length < 2
                        ? null
                        : (v) => c.seekToSegment(v.round()),
                  ),
                  Text('残り約${c.remainingMinutes}分 ・ ${c.index + 1}文目'),
                  const SizedBox(height: 12),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      IconButton(
                        tooltip: '約30秒戻る',
                        icon: const Icon(Icons.replay_30),
                        onPressed: () => unawaited(c.seekBySeconds(-30)),
                      ),
                      IconButton.filled(
                        iconSize: 36,
                        tooltip: c.isPlaying ? '一時停止' : '再開',
                        icon: Icon(
                          c.isPlaying ? Icons.pause : Icons.play_arrow,
                        ),
                        onPressed: () => unawaited(
                          c.isPlaying ? c.pause() : c.resume(),
                        ),
                      ),
                      IconButton(
                        tooltip: '約30秒進む',
                        icon: const Icon(Icons.forward_30),
                        onPressed: () => unawaited(c.seekBySeconds(30)),
                      ),
                    ],
                  ),
                  Wrap(
                    spacing: 8,
                    children: [
                      for (final rate in [0.8, 1.0, 1.2, 1.5, 2.0])
                        ChoiceChip(
                          label: Text('$rate倍'),
                          selected: c.speed == rate,
                          onSelected: (_) => c.changeSpeed(rate),
                        ),
                    ],
                  ),
                  PopupMenuButton<int>(
                    onSelected: c.setSleepMinutes,
                    itemBuilder: (_) => [
                      for (final m in [0, 15, 30, 45, 60, 90])
                        PopupMenuItem(
                          value: m,
                          child: Text(m == 0 ? '解除' : '$m分後'),
                        ),
                    ],
                    child: ListTile(
                      leading: const Icon(Icons.bedtime_outlined),
                      title: Text(c.sleepLabel),
                    ),
                  ),
                ],
              ),
            ),
            if (scope != null && voices.isNotEmpty) ...[
              const Divider(),
              Text('この作品の配役', style: theme.textTheme.titleMedium),
              const Text('花子「…」や「…」と花子が、のように名前がある台詞に適用します。'),
              for (final entry in VoiceCast.forWork(scope).entries)
                ListTile(
                  title: Text(entry.key),
                  subtitle: Text(
                    voicevoxCharacterOf(entry.value)?.name ?? '未設定',
                  ),
                  trailing: IconButton(
                    tooltip: '解除',
                    icon: const Icon(Icons.close),
                    onPressed: () => unawaited(_assign(scope, entry.key, null)),
                  ),
                ),
              TextField(
                controller: _name,
                decoration: InputDecoration(
                  labelText: '本文の登場人物名',
                  suffixIcon: PopupMenuButton<String>(
                    tooltip: '声を選んで登録',
                    icon: const Icon(Icons.record_voice_over),
                    onSelected: (v) => unawaited(_assign(scope, _name.text, v)),
                    itemBuilder: (_) => [
                      for (final v in voices)
                        PopupMenuItem(value: v.voice, child: Text(v.name)),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
