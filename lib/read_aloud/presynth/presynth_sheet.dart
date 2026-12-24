import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/read_aloud/presynth/presynth.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:permission_handler/permission_handler.dart';

/// 「先に声を作っておく」の画面を開く（再生中の画面から）。
Future<void> showPresynthSheet(
  BuildContext context,
  ReadAloudController controller,
) async {
  final fontFamily = Theme.of(context).textTheme.bodyMedium?.fontFamily;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: NoveltyStage.surface,
    builder: (_) => Theme(
      data: NoveltyStage.theme(fontFamily: fontFamily),
      child: _PresynthSheet(controller),
    ),
  );
}

class _PresynthSheet extends ConsumerStatefulWidget {
  const _PresynthSheet(this.controller);

  final ReadAloudController controller;

  @override
  ConsumerState<_PresynthSheet> createState() => _PresynthSheetState();
}

class _PresynthSheetState extends ConsumerState<_PresynthSheet> {
  static const _lengths = [30, 60, 120, 240];
  static const _limits = [300, 1000, 4096, 8192, 16384];

  int _minutes = 60;
  bool _onlyCharging = true;
  bool _collecting = false;

  // うまくいかなかったときの知らせ（下の画面に出すと、このシートに隠れる）
  String? _message;

  @override
  void initState() {
    super.initState();
    unawaited(Presynth.refresh());
  }

  static String _lengthLabel(int minutes) =>
      minutes < 60 ? '$minutes分' : '${minutes ~/ 60}時間';

  Future<void> _start(AppSettings? settings) async {
    final c = widget.controller;
    final limitMb = settings?.ttsCacheMb ?? 300;
    setState(() {
      _collecting = true;
      _message = null;
    });
    String? message;
    try {
      if (Presynth.useService) {
        // 進み具合の通知を出すため。断られても、声づくりはできる
        try {
          await Permission.notification.request();
        } on Object catch (e) {
          debugPrint('通知の許可を尋ねられませんでした: $e');
        }
      }
      await VoicevoxBridge.configure(
        performance: settings?.ttsPerformance ?? 1,
        cacheMb: limitMb,
      );
      await VoicevoxEngine.ensurePrepared();
      final plan = await PresynthPlan.collect(
        c.planAhead(),
        seconds: _minutes * 60,
      );
      if (plan.requests.isEmpty) {
        message = 'この先に、VOICEVOX で読む文がありません。';
      } else {
        await Presynth.start(
          plan,
          title: c.mediaTitle ?? '読み上げ',
          onlyCharging: _onlyCharging,
          limitMb: limitMb,
        );
        if (plan.interrupted) {
          message = '続きの話を読み込めなかったので、読み込めた所まで作ります。';
        }
      }
    } on Object catch (e) {
      message = '始められませんでした：${describeVoicevoxError(e)}';
    }
    if (!mounted) return;
    setState(() {
      _collecting = false;
      _message = message;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dim = theme.textTheme.bodySmall?.copyWith(
      color: NoveltyStage.textDim,
      height: 1.6,
    );
    final settings = ref.watch(settingsProvider).value;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
        child: ValueListenableBuilder(
          valueListenable: Presynth.status,
          builder: (context, status, _) => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                '先に声を作っておく',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: NoveltySpace.s),
              Text(
                [
                  'いま開いている所から先の声を、まとめて作って端末に残します。',
                  '聴くときは鳴らすだけなので、待たずに、熱くならずに聴けます。',
                ].join(),
                style: dim,
              ),
              const SizedBox(height: NoveltySpace.l),
              if (status.state != PresynthState.idle) ...[
                _Progress(status: status),
                const SizedBox(height: NoveltySpace.l),
              ],
              if (status.state.active)
                OutlinedButton.icon(
                  icon: const Icon(Icons.stop_rounded),
                  label: const Text('やめる（できた分は残る）'),
                  onPressed: () => unawaited(Presynth.stop()),
                )
              else
                ..._form(dim, settings),
              if (_message case final message?) ...[
                const SizedBox(height: NoveltySpace.m),
                Text(
                  message,
                  style: dim?.copyWith(color: NoveltyStage.accent),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _form(TextStyle? dim, AppSettings? settings) {
    final limitMb = settings?.ttsCacheMb ?? 300;
    final need = Presynth.megabytesOf(_minutes);
    final fits = need <= limitMb * Presynth.usableShare;
    final larger = _limits
        .where((mb) => need <= mb * Presynth.usableShare)
        .firstOrNull;
    return [
      Wrap(
        spacing: NoveltySpace.s,
        runSpacing: NoveltySpace.s,
        children: [
          for (final minutes in _lengths)
            ChoiceChip(
              label: Text('${_lengthLabel(minutes)}ぶん'),
              selected: _minutes == minutes,
              onSelected: _collecting
                  ? null
                  : (_) => setState(() => _minutes = minutes),
            ),
        ],
      ),
      const SizedBox(height: NoveltySpace.m),
      Text('およそ $need MB（作った声の保存の上限は $limitMb MB）', style: dim),
      if (!fits) ...[
        Text(
          'このままだと、上限に届いた所で止まります。',
          style: dim?.copyWith(color: NoveltyStage.accent),
        ),
        if (larger != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton(
              onPressed: () => unawaited(
                ref.read(settingsProvider.notifier).setTtsCacheMb(larger),
              ),
              child: Text('上限を $larger MB に上げる'),
            ),
          ),
      ],
      if (Presynth.useService)
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('充電中だけ作る'),
          subtitle: const Text('電源を抜くと休み、つなぐと続きから作ります'),
          value: _onlyCharging,
          onChanged: _collecting
              ? null
              : (value) => setState(() => _onlyCharging = value),
        )
      else
        Padding(
          padding: const EdgeInsets.only(top: NoveltySpace.s),
          child: Text('アプリを開いている間に作ります。', style: dim),
        ),
      const SizedBox(height: NoveltySpace.m),
      FilledButton.icon(
        icon: _collecting
            ? const SizedBox.square(
                dimension: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.nights_stay_outlined),
        label: Text(_collecting ? '本文を集めています' : '作り始める'),
        onPressed: _collecting ? null : () => unawaited(_start(settings)),
      ),
      const SizedBox(height: NoveltySpace.m),
      Text(
        [
          'いまの声・速さ・配役・読み方の辞書で作ります。',
          'あとから変えると、その文は聴くときに作り直します。',
          'Web 小説は、続きの話も端末に保存します。',
        ].join(),
        style: dim,
      ),
    ];
  }
}

/// 進み具合。
class _Progress extends StatelessWidget {
  const _Progress({required this.status});

  final PresynthStatus status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          status.title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyLarge,
        ),
        const SizedBox(height: NoveltySpace.s),
        ClipRRect(
          borderRadius: BorderRadius.circular(999),
          child: LinearProgressIndicator(
            minHeight: 6,
            value: status.total == 0 ? 0 : status.done / status.total,
          ),
        ),
        const SizedBox(height: NoveltySpace.s),
        Text(
          '${status.done} / ${status.total} 文　${status.state.label}',
          style: theme.textTheme.bodySmall?.copyWith(
            color: NoveltyStage.textDim,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
