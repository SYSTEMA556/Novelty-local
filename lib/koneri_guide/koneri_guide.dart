import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:novelty/koneri_secrets/koneri_secrets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 案内の現在地。最後まで進むかスキップすると再表示しない。
enum KoneriGuideStep {
  /// 見つけるへの案内。
  library('はじめまして、コネリです。まずは気になる本を探しましょう。'),

  /// サイト切り替えと本の追加。
  explore(
    'ここで小説サイトを切り替えられます。気になる作品をライブラリに追加して、開いてみましょう。',
  ),

  /// 読み上げ。
  reader('ここから音声で楽しめます。読み始める位置も選べますよ。'),

  /// 案内終了。
  done('');

  const KoneriGuideStep(this.message);

  /// コネリさんの案内文。
  final String message;
}

/// 端末内に案内の進み具合だけを保存する。
class KoneriGuideController extends ValueNotifier<KoneriGuideStep?> {
  /// コンストラクタ。
  KoneriGuideController() : super(null);

  static const _key = 'koneri.guide.v1.step';
  SharedPreferences? _prefs;
  bool _disposed = false;
  bool _showing = false;

  /// 初回起動か保存済みの状態かを確認する。
  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed) return;
      _prefs = prefs;
      final saved = prefs.getString(_key);
      value = saved == null
          ? KoneriGuideStep.library
          : KoneriGuideStep.values.firstWhere(
              (step) => step.name == saved,
              orElse: () => KoneriGuideStep.done,
            );
    } on Object catch (error) {
      // 設定を読めないときは案内より本来の機能を優先する。
      debugPrint('コネリさんの案内を読み込めませんでした: $error');
      if (!_disposed) value = KoneriGuideStep.done;
    }
  }

  /// 次の段階を保存する。
  Future<void> advance() => _setStep(switch (value) {
    KoneriGuideStep.library => KoneriGuideStep.explore,
    KoneriGuideStep.explore => KoneriGuideStep.reader,
    _ => KoneriGuideStep.done,
  });

  /// 途中でも案内を終える。
  Future<void> skip() => _setStep(KoneriGuideStep.done);

  /// 設定から初めに戻す。
  Future<void> restart() => _setStep(KoneriGuideStep.library);

  Future<void> _setStep(KoneriGuideStep step) async {
    if (_disposed) return;
    value = step;
    try {
      await _prefs?.setString(_key, step.name);
    } on Object catch (error) {
      debugPrint('コネリさんの案内を保存できませんでした: $error');
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// ルート間で案内状態を共有する。
class KoneriGuideHost extends StatefulWidget {
  /// コンストラクタ。
  const KoneriGuideHost({required this.child, super.key});

  /// いつものアプリ画面。
  final Widget child;

  /// 案内が有効なアプリ画面からだけ状態を参照する。
  static KoneriGuideController? maybeOf(BuildContext context) => context
      .dependOnInheritedWidgetOfExactType<_GuideScope>()
      ?.notifier;

  @override
  State<KoneriGuideHost> createState() => _KoneriGuideHostState();
}

class _KoneriGuideHostState extends State<KoneriGuideHost> {
  final _guide = KoneriGuideController();

  @override
  void initState() {
    super.initState();
    unawaited(_guide.load());
  }

  @override
  void dispose() {
    _guide.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) =>
      _GuideScope(notifier: _guide, child: widget.child);
}

class _GuideScope extends InheritedNotifier<KoneriGuideController> {
  const _GuideScope({required super.notifier, required super.child});
}

/// 普段は何も描き足さず、該当の段階だけ本物の操作場所に案内を重ねる。
class KoneriGuideAnchor extends StatefulWidget {
  /// コンストラクタ。
  const KoneriGuideAnchor({
    required this.step,
    required this.child,
    this.onNext,
    super.key,
  });

  /// この場所を案内する段階。
  final KoneriGuideStep step;

  /// 元の操作部品。
  final Widget child;

  /// 次へ進んだ時の画面移動（必要な場合のみ）。
  final VoidCallback? onNext;

  @override
  State<KoneriGuideAnchor> createState() => _KoneriGuideAnchorState();
}

class _KoneriGuideAnchorState extends State<KoneriGuideAnchor> {
  bool _scheduled = false;

  @override
  Widget build(BuildContext context) {
    final guide = KoneriGuideHost.maybeOf(context);
    final active =
        TickerMode.valuesOf(context).enabled &&
        (ModalRoute.of(context)?.isCurrent ?? false);
    if (guide != null &&
        guide.value == widget.step &&
        active &&
        !_scheduled &&
        !guide._showing) {
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scheduled = false;
        if (!mounted ||
            guide.value != widget.step ||
            guide._showing ||
            !TickerMode.valuesOf(context).enabled ||
            !(ModalRoute.of(context)?.isCurrent ?? false)) {
          return;
        }
        final box = context.findRenderObject();
        if (box is! RenderBox || !box.hasSize || box.size.isEmpty) return;
        final bounds = Offset.zero & MediaQuery.sizeOf(context);
        final target = box.localToGlobal(Offset.zero) & box.size;
        if (!bounds.overlaps(target)) return;
        unawaited(_show(guide, box));
      });
    }
    return widget.child;
  }

  Future<void> _show(KoneriGuideController guide, RenderBox box) async {
    guide._showing = true;
    final target = box.localToGlobal(Offset.zero) & box.size;
    final step = widget.step;
    final onNext = widget.onNext;
    final still = MediaQuery.disableAnimationsOf(context);
    final bool? next;
    try {
      next = await showGeneralDialog<bool>(
        context: context,
        barrierColor: Colors.transparent,
        transitionDuration: still
            ? Duration.zero
            : const Duration(milliseconds: 150),
        pageBuilder: (context, _, _) =>
            _GuideOverlay(step: step, target: target),
        transitionBuilder: (_, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      );
    } on Object catch (error) {
      debugPrint('コネリさんの案内を表示できませんでした: $error');
      return;
    } finally {
      guide._showing = false;
    }
    if (guide.value != step) return;
    if (next ?? false) {
      await guide.advance();
      if (mounted) onNext?.call();
    } else {
      await guide.skip();
    }
  }
}

class _GuideOverlay extends StatelessWidget {
  const _GuideOverlay({required this.step, required this.target});

  final KoneriGuideStep step;
  final Rect target;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final screen = Offset.zero & constraints.biggest;
          final hole = target.inflate(8).intersect(screen);
          final highlight = hole.isEmpty ? Rect.zero : hole;
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _Spotlight(highlight)),
              if (!highlight.isEmpty)
                Positioned.fromRect(
                  rect: highlight,
                  child: Semantics(
                    button: true,
                    label: '案内を進める',
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.of(context).pop(true),
                    ),
                  ),
                ),
              CustomSingleChildLayout(
                delegate: _CardPosition(highlight, media.viewPadding),
                child: Material(
                  color: scheme.surfaceContainerLowest,
                  elevation: 6,
                  borderRadius: BorderRadius.circular(16),
                  clipBehavior: Clip.antiAlias,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Flexible(
                          child: SingleChildScrollView(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.asset(
                                    KoneriExpression.normal.asset,
                                    width: 64,
                                    height: 64,
                                    cacheWidth: 128,
                                    excludeFromSemantics: true,
                                    errorBuilder: (_, _, _) =>
                                        const SizedBox(width: 64, height: 64),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    step.message,
                                    style: Theme.of(context)
                                        .textTheme
                                        .bodyMedium
                                        ?.copyWith(height: 1.5),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                        const Divider(),
                        Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          children: [
                            Text('${step.index + 1} / 3'),
                            TextButton(
                              onPressed: () => Navigator.of(context).pop(false),
                              child: const Text('スキップ'),
                            ),
                            FilledButton(
                              onPressed: () => Navigator.of(context).pop(true),
                              child: Text(
                                step == KoneriGuideStep.reader ? '完了' : '次へ',
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _Spotlight extends CustomPainter {
  const _Spotlight(this.hole);

  final Rect hole;

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size);
    if (!hole.isEmpty) {
      path.addRRect(RRect.fromRectAndRadius(hole, const Radius.circular(12)));
    }
    canvas.drawPath(path, Paint()..color = const Color(0x80000000));
  }

  @override
  bool shouldRepaint(_Spotlight oldDelegate) => hole != oldDelegate.hole;
}

class _CardPosition extends SingleChildLayoutDelegate {
  const _CardPosition(this.hole, this.insets);

  final Rect hole;
  final EdgeInsets insets;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final fullHeight = math.max<double>(
      0,
      constraints.maxHeight - insets.vertical - 32,
    );
    final sideHeight = math.max<double>(
      hole.top - insets.top - 28,
      constraints.maxHeight - insets.bottom - hole.bottom - 28,
    );
    return BoxConstraints(
      maxWidth: math.min<double>(
        440,
        math.max<double>(0, constraints.maxWidth - 32),
      ),
      maxHeight: sideHeight >= 220
          ? math.min<double>(fullHeight, sideHeight)
          : fullHeight,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final top = insets.top + 16;
    final bottom = math.max(top, size.height - insets.bottom - 16);
    final above = hole.top - 12 - childSize.height;
    final below = hole.bottom + 12;
    final y = above >= top
        ? above
        : below + childSize.height <= bottom
        ? below
        : ((size.height - childSize.height) / 2).clamp(
            top,
            math.max(top, bottom - childSize.height),
          ).toDouble();
    return Offset((size.width - childSize.width) / 2, y);
  }

  @override
  bool shouldRelayout(_CardPosition oldDelegate) =>
      hole != oldDelegate.hole || insets != oldDelegate.insets;
}
