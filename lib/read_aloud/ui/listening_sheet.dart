/// 本を聴くための全画面プレイヤー。
///
/// 読み上げバーの「朗読」から開く。上から順に
/// - 閉じる・再生状態・その他のメニュー
/// - 大きな表紙と、いま読んでいる文
/// - 題名・作者
/// - シークバー（文の位置）と、進み具合・残り時間
/// - 前の文・30秒戻す・再生・30秒進む・次の文
/// - 速度・スリープタイマー・配役
/// を並べる。明るいテーマでも、この画面だけは暗い舞台にする。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:novelty/read_aloud/presynth/presynth_sheet.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/reading_dictionary_sheet.dart';
import 'package:novelty/read_aloud/voice_cast.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_models.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/font_family.dart';
import 'package:novelty/widgets/book_cover.dart';

/// 選べる速さ。
const listeningSpeeds = [0.8, 1.0, 1.2, 1.5, 2.0];

/// 選べるスリープタイマー（分。0 は解除）。
const sleepTimerMinutes = [0, 15, 30, 45, 60, 90];

/// 再生中の画面を開く。
Future<void> showListeningSheet(
  BuildContext context,
  ReadAloudController controller, {
  Future<void> Function() refresh = VoicevoxModels.refresh,
}) async {
  if (!context.mounted || controller.isClosed) return;
  final fontFamily = Theme.of(context).textTheme.bodyMedium?.fontFamily;
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    constraints: const BoxConstraints(maxWidth: 1120),
    // 閉じるボタンがあるので、テーマの「つまみ」は出さない（上に黒い帯ができる）
    showDragHandle: false,
    backgroundColor: NoveltyStage.background,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(
        top: Radius.circular(NoveltyRadius.l),
      ),
    ),
    builder: (_) => Theme(
      data: NoveltyStage.theme(fontFamily: fontFamily),
      child: _Player(controller, refresh: refresh),
    ),
  );
}

/// 色を決める文字列（本棚の表紙と同じ色にする）。
String _colorSeedOf(ReadAloudController c) {
  final scope = c.dictionaryScope ?? '';
  return scope.startsWith('local')
      ? 'local:${c.mediaSubtitle ?? ''}'
      : (c.mediaTitle ?? scope);
}

/// 「2時間14分」「38分」。
String _durationLabel(int minutes) {
  if (minutes < 60) return '$minutes分';
  final hours = minutes ~/ 60;
  final rest = minutes % 60;
  return rest == 0 ? '$hours時間' : '$hours時間$rest分';
}

String _speedLabel(double speed) => '${speed.toStringAsFixed(1)}倍';

/// 再生位置と残り時間の目安。文の長さに関わらず本文の文字位置で計算する。
({double fraction, int remainingMinutes}) listeningProgress(
  SpeechDocument document,
  int index,
  double speed,
) {
  if (document.segments.isEmpty || document.length == 0) {
    return (fraction: 0.0, remainingMinutes: 0);
  }
  final safeIndex = index.clamp(0, document.segments.length - 1);
  final segment = document.segments[safeIndex];
  final fraction = (segment.start / document.length).clamp(0.0, 1.0);
  final remaining =
      ((document.length - segment.start) / charsPerSecondAt(speed / 2) / 60)
          .ceil();
  return (fraction: fraction, remainingMinutes: remaining);
}

class _Player extends StatefulWidget {
  const _Player(this.controller, {required this.refresh});

  final ReadAloudController controller;
  final Future<void> Function() refresh;

  @override
  State<_Player> createState() => _PlayerState();
}

class _PlayerState extends State<_Player> {
  // 指で動かしている間だけの位置（離したら確定する）
  double? _preview;

  // この端末で VOICEVOX の声を作れるか
  bool _canPresynth = false;
  late final Future<void> _modelsReady;

  Future<void> _refreshModels() async {
    try {
      await widget.refresh();
    } on Object catch (error) {
      // 声の一覧を調べられなくても、再生・停止は使えるようにする。
      debugPrint('音声モデルを確認できませんでした: $error');
    }
  }

  @override
  void initState() {
    super.initState();
    _modelsReady = _refreshModels();
    unawaited(
      VoicevoxBridge.isAvailable().then((available) {
        if (mounted && available) setState(() => _canPresynth = true);
      }),
    );
    // 別の話・別の作品に切り替わったら、この画面は閉じる
    unawaited(
      widget.controller.closed.then((_) {
        if (!mounted) return;
        final route = ModalRoute.of(context);
        if (route != null && route.isActive) {
          Navigator.of(context).removeRoute(route);
        }
      }),
    );
  }

  void _tap(VoidCallback action) {
    HapticFeedback.selectionClick().ignore();
    action();
  }

  Future<void> _chooseSpeed(ReadAloudController c) async {
    final chosen = await showModalBottomSheet<double>(
      context: context,
      backgroundColor: NoveltyStage.surface,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '読む速さ',
                style: Theme.of(sheetContext).textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: NoveltySpace.m),
              Wrap(
                spacing: NoveltySpace.s,
                runSpacing: NoveltySpace.s,
                children: [
                  for (final rate in listeningSpeeds)
                    ChoiceChip(
                      label: Text(_speedLabel(rate)),
                      selected: (c.speed - rate).abs() < 0.01,
                      onSelected: (_) => Navigator.of(sheetContext).pop(rate),
                    ),
                ],
              ),
              const SizedBox(height: NoveltySpace.s),
              Text(
                '次の文から変わります。この作品を読んでいる間だけの速さです。',
                style: Theme.of(sheetContext).textTheme.bodySmall?.copyWith(
                  color: NoveltyStage.textDim,
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (chosen != null && !c.isClosed) c.changeSpeed(chosen);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    if (c.isClosed) return const SizedBox.shrink();
    final seed = _colorSeedOf(c);
    return DecoratedBox(
      // 上のほうに本の色をうっすらにじませる
      decoration: BoxDecoration(
        borderRadius: const BorderRadius.vertical(
          top: Radius.circular(NoveltyRadius.l),
        ),
        gradient: NoveltyStage.spotlight(seed),
      ),
      child: SafeArea(
        top: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1120),
            child: ListenableBuilder(
              listenable: c,
              builder: (context, _) {
                final segments = c.document.segments;
                final total = segments.length;
                final last = (total - 1).clamp(1, 1 << 31).toDouble();
                final position =
                    (_preview ?? c.index.toDouble()).clamp(0.0, last);
                final shownIndex = total == 0
                    ? 0
                    : position.round().clamp(0, total - 1);
                final shownText = total == 0
                    ? ''
                    : (_preview == null
                          ? c.currentSegment?.text
                          : segments[shownIndex].text) ??
                      '';
                return LayoutBuilder(
                  builder: (context, constraints) {
                    final height = constraints.maxHeight;
                    final wide = constraints.maxWidth >= 780;
                    final textScale =
                        MediaQuery.textScalerOf(context).scale(1);
                    final book = _BookDetails(
                      controller: c,
                      colorSeed: seed,
                      coverWidth: (height * (wide ? 0.34 : 0.235) /
                              textScale)
                          .clamp(90.0, 270.0),
                      onTapCover: () => _tap(
                        () => unawaited(c.isPlaying ? c.pause() : c.resume()),
                      ),
                    );
                    final sentence = _NowReading(
                      text: shownText,
                      previewing: _preview != null,
                    );
                    final controls = _controls(
                      context,
                      position: position,
                      last: last,
                      shownIndex: shownIndex,
                    );
                    const padding = EdgeInsets.fromLTRB(
                      NoveltySpace.xl,
                      NoveltySpace.s,
                      NoveltySpace.xl,
                      NoveltySpace.xl,
                    );
                    if (wide) {
                      return Padding(
                        padding: padding,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _TopBar(controller: c),
                            Expanded(
                              child: Row(
                                key: const ValueKey('listening-wide-layout'),
                                children: [
                                  Expanded(
                                    flex: 4,
                                    child: Center(
                                      child: SingleChildScrollView(
                                        child: book,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: NoveltySpace.xl),
                                  VerticalDivider(
                                    width: 1,
                                    color: NoveltyStage.textDim.withValues(
                                      alpha: 0.18,
                                    ),
                                  ),
                                  const SizedBox(width: NoveltySpace.xl),
                                  Expanded(
                                    flex: 5,
                                    child: Center(
                                      child: SingleChildScrollView(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.stretch,
                                          children: [
                                            sentence,
                                            const SizedBox(
                                              height: NoveltySpace.xl,
                                            ),
                                            controls,
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    }
                    final about = Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [book, sentence],
                    );
                    // 小さい画面・拡大文字では操作を先に置いて、すべてをスクロールできる。
                    if (height < 620 || textScale > 1.4) {
                      return SingleChildScrollView(
                        padding: padding,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _TopBar(controller: c),
                            sentence,
                            controls,
                            book,
                          ],
                        ),
                      );
                    }
                    return Padding(
                      padding: padding,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _TopBar(controller: c),
                          Expanded(
                            child: Center(
                              child: SingleChildScrollView(child: about),
                            ),
                          ),
                          controls,
                        ],
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _controls(
    BuildContext context, {
    required double position,
    required double last,
    required int shownIndex,
  }) {
    final c = widget.controller;
    final theme = Theme.of(context);
    final total = c.document.segments.length;
    final progress = listeningProgress(c.document, shownIndex, c.speed);
    final percent = (progress.fraction * 100).floor();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 文の位置（指を離したときだけ移る）
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 4,
            activeTrackColor: NoveltyStage.accent,
            inactiveTrackColor: NoveltyStage.surfaceHigh,
            thumbColor: NoveltyStage.accent,
            overlayColor: NoveltyStage.accent.withValues(alpha: 0.16),
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 8),
          ),
          child: Slider(
            value: position,
            max: last,
            semanticFormatterCallback: (value) =>
                total == 0 ? '本文なし' : '${value.round() + 1} / $total 文',
            onChanged: total < 2 ? null : (v) => setState(() => _preview = v),
            onChangeEnd: (v) {
              setState(() => _preview = null);
              if (!c.isClosed) c.seekToSegment(v.round());
            },
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: NoveltySpace.s),
          child: DefaultTextStyle.merge(
            style: theme.textTheme.labelMedium?.copyWith(
              color: NoveltyStage.textDim,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            // 文字を大きくしても1行に収める
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                children: [
                  Text('$percent%'),
                  const SizedBox(width: NoveltySpace.xl * 2),
                  Text('${total == 0 ? 0 : shownIndex + 1} / $total 文'),
                  const SizedBox(width: NoveltySpace.xl * 2),
                  Text('残り 約${_durationLabel(progress.remainingMinutes)}'),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: NoveltySpace.l),
        _Transport(controller: c, onTap: _tap),
        const SizedBox(height: NoveltySpace.xl),
        // 速さ・スリープタイマー・配役
        Wrap(
          alignment: WrapAlignment.center,
          spacing: NoveltySpace.s,
          runSpacing: NoveltySpace.s,
          children: [
            _Pill(
              icon: Icons.speed,
              label: _speedLabel(c.speed),
              tooltip: '読む速さ',
              onPressed: () => unawaited(_chooseSpeed(c)),
            ),
            _SleepPill(controller: c),
            if (c.dictionaryScope case final scope?)
              _Pill(
                icon: Icons.theater_comedy_outlined,
                label: '配役',
                tooltip: 'この作品の配役',
                onPressed: () => unawaited(
                  showVoiceCastSheet(
                    context,
                    scope,
                    document: c.document,
                    modelsReady: _modelsReady,
                  ),
                ),
              ),
            // 声を作るのは VOICEVOX だけなので、端末の声のときは出さない
            if (_canPresynth && c.usesVoice(voicevoxVoicePrefix))
              _Pill(
                icon: Icons.nights_stay_outlined,
                label: '先に作る',
                tooltip: '先に声を作っておく',
                onPressed: () => unawaited(showPresynthSheet(context, c)),
              ),
          ],
        ),
      ],
    );
  }
}

/// 表紙・題名・作者。
class _BookDetails extends StatelessWidget {
  const _BookDetails({
    required this.controller,
    required this.colorSeed,
    required this.coverWidth,
    required this.onTapCover,
  });

  final ReadAloudController controller;
  final String colorSeed;
  final double coverWidth;
  final VoidCallback onTapCover;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final c = controller;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: NoveltySpace.l),
        Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(4),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.30),
                  blurRadius: 28,
                  offset: const Offset(0, 12),
                ),
              ],
            ),
            child: SizedBox(
              width: coverWidth,
              child: BookCover(
                title: c.mediaTitle ?? '朗読',
                author: c.mediaSubtitle,
                colorSeed: colorSeed,
                coverKey: c.dictionaryScope,
                onTap: onTapCover,
              ),
            ),
          ),
        ),
        const SizedBox(height: NoveltySpace.xl),
        Text(
          c.mediaTitle ?? '朗読',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontFamily: novelBodyFontFamily,
            fontWeight: FontWeight.w600,
            color: NoveltyStage.text,
            letterSpacing: 0.4,
            height: 1.35,
          ),
        ),
        if (c.mediaSubtitle case final subtitle?) ...[
          const SizedBox(height: NoveltySpace.xs),
          Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: NoveltyStage.textDim,
            ),
          ),
        ],
        const SizedBox(height: NoveltySpace.l),
      ],
    );
  }
}

/// 閉じる・再生状態・その他のメニュー。
class _TopBar extends StatelessWidget {
  const _TopBar({required this.controller});

  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.keyboard_arrow_down, size: 30),
          tooltip: '閉じる',
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        Expanded(
          child: Text(
            controller.isPlaying
                ? '再生中'
                : controller.isActive
                ? '一時停止中'
                : '停止中',
            textAlign: TextAlign.center,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelLarge?.copyWith(
              color: controller.isPlaying
                  ? NoveltyStage.accent
                  : NoveltyStage.textDim,
              letterSpacing: 0.8,
            ),
          ),
        ),
        PopupMenuButton<String>(
          tooltip: 'その他',
          icon: const Icon(Icons.more_vert),
          onSelected: (value) {
            switch (value) {
              case 'dictionary':
                unawaited(
                  showReadingDictionarySheet(context, controller: controller),
                );
              case 'stop':
                unawaited(controller.stop());
                unawaited(Navigator.of(context).maybePop());
            }
          },
          itemBuilder: (_) => const [
            PopupMenuItem(
              value: 'dictionary',
              child: ListTile(
                leading: Icon(Icons.spellcheck),
                title: Text('読み方の辞書'),
              ),
            ),
            PopupMenuItem(
              value: 'stop',
              child: ListTile(
                leading: Icon(Icons.stop_rounded),
                title: Text('読み上げを終える'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// いま読んでいる文（明朝で、歌詞のように出す）。
class _NowReading extends StatelessWidget {
  const _NowReading({required this.text, required this.previewing});

  final String text;
  final bool previewing;

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: MediaQuery.of(context).disableAnimations
          ? Duration.zero
          : const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(
        horizontal: NoveltySpace.l,
        vertical: NoveltySpace.m,
      ),
      decoration: BoxDecoration(
        color: previewing
            ? NoveltyStage.surfaceHigh
            : NoveltyStage.surface.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(NoveltyRadius.s),
        border: Border.all(
          color: NoveltyStage.accent.withValues(
            alpha: previewing ? 0.72 : 0.28,
          ),
        ),
      ),
      child: Text(
        text.trim(),
        textAlign: TextAlign.center,
        // 文字を大きくしても操作が押し出されすぎないよう、3行まで
        maxLines: 3,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: novelBodyFontFamily,
          fontSize: 16,
          height: 1.8,
          color: previewing ? NoveltyStage.accent : NoveltyStage.text,
        ),
      ),
    );
  }
}

/// 前の文・30秒戻す・再生・30秒進む・次の文。
class _Transport extends StatelessWidget {
  const _Transport({required this.controller, required this.onTap});

  final ReadAloudController controller;
  final void Function(VoidCallback action) onTap;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    const side = NoveltyStage.text;
    // 狭い画面でもボタンを小さくせず、必要なら折り返す。
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: NoveltySpace.xs,
          runSpacing: NoveltySpace.s,
          children: [
            IconButton(
              iconSize: 30,
              color: side,
              icon: const Icon(Icons.skip_previous_rounded),
              tooltip: '前の文',
              onPressed: () => onTap(() => unawaited(c.previous())),
            ),
            IconButton(
              iconSize: 36,
              color: side,
              icon: const Icon(Icons.replay_30),
              tooltip: '約30秒戻る',
              onPressed: () => onTap(() => unawaited(c.seekBySeconds(-30))),
            ),
            SizedBox(
              width: 76,
              height: 76,
              child: IconButton.filled(
                iconSize: 44,
                style: IconButton.styleFrom(
                  backgroundColor: NoveltyStage.accent,
                  foregroundColor: NoveltyStage.onAccent,
                  side: const BorderSide(color: Color(0xFFEBD4A1)),
                ),
                tooltip: c.isPlaying ? '一時停止' : '再開',
                icon: Icon(
                  c.isPlaying ? Icons.pause_rounded : Icons.play_arrow_rounded,
                ),
                onPressed: () => onTap(
                  () => unawaited(c.isPlaying ? c.pause() : c.resume()),
                ),
              ),
            ),
            IconButton(
              iconSize: 36,
              color: side,
              icon: const Icon(Icons.forward_30),
              tooltip: '約30秒進む',
              onPressed: () => onTap(() => unawaited(c.seekBySeconds(30))),
            ),
            IconButton(
              iconSize: 30,
              color: side,
              icon: const Icon(Icons.skip_next_rounded),
              tooltip: '次の文',
              onPressed: () => onTap(() => unawaited(c.next())),
            ),
          ],
        ),
      ),
    );
  }
}

/// 下に並べる丸い札のボタン。
class _Pill extends StatelessWidget {
  const _Pill({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onPressed,
    this.active = false,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onPressed;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: FilledButton.tonalIcon(
        style: FilledButton.styleFrom(
          backgroundColor: active
              ? NoveltyStage.accent.withValues(alpha: 0.18)
              : NoveltyStage.surfaceHigh,
          foregroundColor: active ? NoveltyStage.accent : NoveltyStage.text,
          minimumSize: const Size(0, 48),
          side: BorderSide(
            color: NoveltyStage.accent.withValues(alpha: active ? 0.52 : 0.18),
          ),
          padding: const EdgeInsets.symmetric(horizontal: NoveltySpace.m),
        ),
        icon: Icon(icon, size: 20),
        label: Text(label),
        onPressed: onPressed,
      ),
    );
  }
}

/// スリープタイマー（押すと分を選ぶ。予約中は止まる時刻を出す）。
class _SleepPill extends StatelessWidget {
  const _SleepPill({required this.controller});

  final ReadAloudController controller;

  @override
  Widget build(BuildContext context) {
    final label = controller.sleepLabel;
    final active = label != 'スリープタイマー';
    return PopupMenuButton<int>(
      tooltip: 'スリープタイマー',
      onSelected: controller.setSleepMinutes,
      itemBuilder: (_) => [
        for (final m in sleepTimerMinutes)
          PopupMenuItem(value: m, child: Text(m == 0 ? '解除' : '$m分後に止める')),
      ],
      child: IgnorePointer(
        child: _Pill(
          icon: active ? Icons.bedtime : Icons.bedtime_outlined,
          label: active ? label : 'スリープ',
          tooltip: 'スリープタイマー',
          active: active,
          onPressed: () {},
        ),
      ),
    );
  }
}

/// この作品の配役を決めるシート。
///
/// 本文で「花子「こんにちは」」のように名前のはっきりした台詞を、
/// 決めた声で読む。名前を入れて、右のアイコンで声を選ぶ。
///
/// [document] があれば、本文から見つけた話し手の名前を候補に出す。
/// [modelsReady] があれば、確認中も画面を出して完了時に一覧を更新する。
Future<void> showVoiceCastSheet(
  BuildContext context,
  String scope, {
  SpeechDocument? document,
  Future<void>? modelsReady,
}) {
  final candidates = document == null
      ? const <String>[]
      : VoiceCast.candidates(document);
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => _CastSheet(
      scope: scope,
      candidates: candidates,
      modelsReady: modelsReady,
    ),
  );
}

class _CastSheet extends StatefulWidget {
  const _CastSheet({
    required this.scope,
    required this.candidates,
    required this.modelsReady,
  });

  final String scope;
  final List<String> candidates;
  final Future<void>? modelsReady;

  @override
  State<_CastSheet> createState() => _CastSheetState();
}

class _CastSheetState extends State<_CastSheet> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _assign(String name, String? voice) async {
    if (name.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('先に登場人物名を入力してください')),
      );
      return;
    }
    await VoiceCast.assign(widget.scope, name.trim(), voice);
    if (mounted) setState(_name.clear);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<void>(
    future: widget.modelsReady,
    builder: (context, snapshot) => ValueListenableBuilder<Set<String>?>(
      valueListenable: VoicevoxModels.installed,
      builder: (context, installed, _) => _content(
        context,
        installed,
        loading: snapshot.connectionState == ConnectionState.waiting,
      ),
    ),
  );

  Widget _content(
    BuildContext context,
    Set<String>? installed, {
    required bool loading,
  }) {
    final theme = Theme.of(context);
    final cast = VoiceCast.forWork(widget.scope);
    final voices = {
      for (final v in voicevoxCharacters)
        if (installed?.contains(v.model) ?? false) v.voice: v.name,
    };
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        NoveltySpace.xl,
        0,
        NoveltySpace.xl,
        NoveltySpace.xl + MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'この作品の配役',
            style: theme.textTheme.titleLarge?.copyWith(
              fontFamily: novelBodyFontFamily,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: NoveltySpace.xs),
          Text(
            loading && installed == null
                ? '音声モデルを確認中…'
                : voices.isEmpty
                ? '音声を利用できません。設定で音声モデルを確認してください。'
                : [
                    '「花子「こんにちは」」のように名前のはっきりした台詞を、',
                    '選んだ声で読みます。登録済みの名前をタップすると入力欄に入ります。',
                  ].join(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: NoveltySpace.s),
          for (final entry in cast.entries)
            Card(
              margin: const EdgeInsets.only(bottom: NoveltySpace.s),
              child: ListTile(
                leading: CircleAvatar(
                  backgroundColor: NoveltyStage.accent.withValues(alpha: 0.14),
                  foregroundColor: NoveltyStage.accent,
                  child: const Icon(Icons.record_voice_over_outlined, size: 19),
                ),
                title: Text(entry.key),
                subtitle: Text(
                  voices[entry.value] ??
                      (loading && installed == null
                          ? '音声モデルを確認中…'
                          : '利用できない声のため代替音声を使用'),
                ),
                onTap: voices.isEmpty ? null : () => _name.text = entry.key,
                trailing: IconButton(
                  tooltip: '解除',
                  icon: const Icon(Icons.close),
                  onPressed: () => unawaited(_assign(entry.key, null)),
                ),
              ),
            ),
          if (voices.isNotEmpty && widget.candidates.isNotEmpty) ...[
            Text(
              '本文から見つけた名前',
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: NoveltySpace.xs),
            Wrap(
              spacing: NoveltySpace.s,
              runSpacing: NoveltySpace.xs,
              children: [
                for (final name in widget.candidates)
                  if (!cast.containsKey(name))
                    ActionChip(
                      label: Text(name),
                      onPressed: () => _name.text = name,
                    ),
              ],
            ),
            const SizedBox(height: NoveltySpace.s),
          ],
          if (voices.isNotEmpty)
            TextField(
              controller: _name,
              decoration: InputDecoration(
                labelText: '本文の登場人物名',
                suffixIcon: PopupMenuButton<String>(
                  tooltip: '声を選んで登録',
                  icon: const Icon(Icons.record_voice_over),
                  onSelected: (v) => unawaited(_assign(_name.text, v)),
                  itemBuilder: (_) => [
                    for (final v in voices.entries)
                      PopupMenuItem(value: v.key, child: Text(v.value)),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
