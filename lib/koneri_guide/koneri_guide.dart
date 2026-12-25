import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:novelty/koneri_secrets/koneri_secrets.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 案内の現在地。最後まで進むかスキップすると再表示しない。
enum KoneriGuideStep {
  /// 見つけるへの案内。
  library(
    'はじめまして、コネリです。手持ちのTXTやEPUBは「ライブラリ」の「ローカル」から登録できます。'
    '新しい本は「見つける」から探しましょう。',
  ),

  /// サイト切り替えと本の追加。
  explore(
    'ここで、なろう・カクヨム・青空文庫を切り替えられます。「次へ」で見本の本を開きます。',
  ),

  /// 読み上げ。
  reader('本文の真ん中を押すと、上のバーに読み上げボタンが出ます。読み始める位置も選べますよ。'),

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

  void _pause() {
    if (!_disposed) value = null;
  }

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
    this.actionLabel,
    this.onDismiss,
    this.navigationItems,
    this.targetKey,
    this.enabled = true,
    super.key,
  });

  /// この場所を案内する段階。
  final KoneriGuideStep step;

  /// 元の操作部品。
  final Widget child;

  /// 次へ進んだ時の画面移動（必要な場合のみ）。
  final VoidCallback? onNext;

  /// 見本の読書画面で使う実行ボタンの文言。
  final String? actionLabel;

  /// スキップまたは戻る操作で案内を閉じたときの後処理。
  final VoidCallback? onDismiss;

  /// 下部ナビゲーション全体を囲む場合の項目数。
  final int? navigationItems;

  /// 広い画面のナビゲーションなど、特定の操作部品を直接照らす。
  final GlobalKey? targetKey;

  /// 表示中のタブで案内を開始できるか。
  final bool enabled;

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
    if (widget.enabled &&
        guide != null &&
        guide.value == widget.step &&
        active &&
        !_scheduled &&
        !guide._showing) {
      _scheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scheduled = false;
        if (!mounted ||
            !widget.enabled ||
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
        unawaited(_show(guide));
      });
    }
    return widget.child;
  }

  Rect? _measure() {
    if (!mounted) return null;
    final target = widget.targetKey;
    final targetContext = target?.currentContext;
    if (target != null && targetContext == null) return null;
    final box = (targetContext ?? context).findRenderObject();
    if (box is! RenderBox || !box.attached || !box.hasSize) return null;
    final rect = box.localToGlobal(Offset.zero) & box.size;
    final count = widget.navigationItems;
    if (count == null) return rect;
    final width = rect.width / count;
    final index = Directionality.of(context) == TextDirection.rtl
        ? count - 2
        : 1;
    return Rect.fromLTWH(
      rect.left + width * index,
      rect.top,
      width,
      rect.height - MediaQuery.viewPaddingOf(context).bottom,
    );
  }

  Future<void> _show(KoneriGuideController guide) async {
    final target = _measure();
    if (target == null) return;
    guide._showing = true;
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
            _GuideOverlay(
              step: step,
              target: target,
              measure: _measure,
              actionLabel: widget.actionLabel,
            ),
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
    if (next == null) {
      // 戻る操作では保存済みの段階を維持し、今回の案内だけを閉じる。
      guide._pause();
      if (mounted) widget.onDismiss?.call();
    } else if (next) {
      await guide.advance();
      if (mounted) onNext?.call();
    } else {
      await guide.skip();
      if (mounted) widget.onDismiss?.call();
    }
  }
}

class _GuideOverlay extends StatefulWidget {
  const _GuideOverlay({
    required this.step,
    required this.target,
    required this.measure,
    required this.actionLabel,
  });

  final KoneriGuideStep step;
  final Rect target;
  final Rect? Function() measure;
  final String? actionLabel;

  @override
  State<_GuideOverlay> createState() => _GuideOverlayState();
}

class _GuideOverlayState extends State<_GuideOverlay> {
  late Rect target = widget.target;
  KoneriGuideStep get step => widget.step;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 回転やウィンドウ変更後、背面のレイアウトが確定してから測り直す。
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final rect = widget.measure();
      if (rect != null && rect != target) setState(() => target = rect);
    });
  }

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      type: MaterialType.transparency,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final screen = Offset.zero & constraints.biggest;
          final padding = switch (step) {
            KoneriGuideStep.library => 0.0,
            KoneriGuideStep.explore => 2.0,
            _ => 6.0,
          };
          final hole = target.inflate(padding).intersect(screen);
          final highlight = hole.isEmpty ? Rect.zero : hole;
          return Stack(
            fit: StackFit.expand,
            children: [
              CustomPaint(painter: _Spotlight(highlight)),
              if (!highlight.isEmpty)
                Positioned.fromRect(
                  rect: highlight,
                  child: Semantics(
                    key: const ValueKey('guide-spot'),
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
                                widget.actionLabel ??
                                    (step == KoneriGuideStep.reader
                                        ? '完了'
                                        : '次へ'),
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
