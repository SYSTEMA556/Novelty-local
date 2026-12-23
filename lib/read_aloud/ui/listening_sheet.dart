import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/voice_cast.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_models.dart';

/// 本文から開く朗読プレイヤー。
Future<void> showListeningSheet(
  BuildContext context,
  ReadAloudController controller, {
  Future<void> Function() refresh = VoicevoxModels.refresh,
}) async {
  await refresh();
  if (!context.mounted || controller.isClosed) return;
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
  double? _preview;

  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.closed.then((_) {
      if (!mounted) return;
      final route = ModalRoute.of(context);
      if (route != null && route.isActive) {
        Navigator.of(context).removeRoute(route);
      }
    }));
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _assign(String scope, String name, String? voice) async {
    if (name.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('先に登場人物名を入力してください')),
      );
      return;
    }
    await VoiceCast.assign(scope, name.trim(), voice);
    if (mounted) setState(_name.clear);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    if (c.isClosed) return const SizedBox.shrink();
    final scope = c.dictionaryScope;
    final theme = Theme.of(context);
    final large = MediaQuery.textScalerOf(context).scale(16) >= 20;
    final cast = scope == null
        ? const <String, String>{}
        : VoiceCast.forWork(scope);
    final installed = VoicevoxModels.installed.value;
    final voices = {
      for (final v in voicevoxCharacters)
        if (installed?.contains(v.model) ?? false) v.voice: v.name,
    };
    return SafeArea(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24, 0, 24, 24 + MediaQuery.viewInsetsOf(context).bottom,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              c.mediaTitle ?? '朗読',
              style: theme.textTheme.titleLarge,
              maxLines: large ? 1 : 2,
              overflow: TextOverflow.ellipsis,
            ),
            ListenableBuilder(
              listenable: c,
              builder: (context, _) => Column(
                children: [
                  const SizedBox(height: 16),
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
                  Card.filled(
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        _preview == null
                            ? c.currentSegment?.text ?? ''
                            : c.document.segments[_preview!.round()].text,
                        maxLines: large ? 2 : 5,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          height: 1.7,
                        ),
                      ),
                    ),
                  ),
                  Slider(
                    value: _preview ?? c.index.toDouble(),
                    max: (c.document.segments.length - 1).clamp(1, 1 << 31)
                        .toDouble(),
                    onChanged: c.document.segments.length < 2
                        ? null
                        : (v) => setState(() => _preview = v),
                    onChangeEnd: (v) {
                      setState(() => _preview = null);
                      if (!c.isClosed) c.seekToSegment(v.round());
                    },
                  ),
                  Text('残り約${c.remainingMinutes}分 ・ ${c.index + 1}文目'),
                  const SizedBox(height: 12),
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
                ],
              ),
            ),
            if (scope != null && (voices.isNotEmpty || cast.isNotEmpty)) ...[
              const Divider(),
              Text('この作品の配役', style: theme.textTheme.titleMedium),
              if (voices.isNotEmpty)
                const Text('名前の入力後、右のアイコンで声を選択。登録済みの名前をタップすると入力欄に入ります。')
              else
                const Text('音声を利用できません。設定で音声モデルを確認してください。'),
              for (final entry in cast.entries)
                ListTile(
                  title: Text(entry.key),
                  subtitle: Text(
                    voices[entry.value] ?? '利用できない声のため代替音声を使用',
                  ),
                  onTap: voices.isEmpty
                      ? null
                      : () => _name.text = entry.key,
                  trailing: IconButton(
                    tooltip: '解除',
                    icon: const Icon(Icons.close),
                    onPressed: () => unawaited(_assign(scope, entry.key, null)),
                  ),
                ),
              if (voices.isNotEmpty)
                TextField(
                  controller: _name,
                  decoration: InputDecoration(
                    labelText: '本文の登場人物名',
                    suffixIcon: PopupMenuButton<String>(
                      tooltip: '声を選んで登録',
                      icon: const Icon(Icons.record_voice_over),
                      onSelected: (v) =>
                          unawaited(_assign(scope, _name.text, v)),
                      itemBuilder: (_) => [
                        for (final v in voices.entries)
                          PopupMenuItem(value: v.key, child: Text(v.value)),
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
