import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/koneri_secrets/koneri_card.dart';
import 'package:novelty/koneri_secrets/koneri_dialog.dart';
import 'package:novelty/koneri_secrets/koneri_secrets.dart';

/// コネリちゃんの自動表示の好みをアプリ全体に伝える。
class KoneriPresentationScope extends InheritedWidget {
  /// コンストラクタ。
  const KoneriPresentationScope({
    required this.showLoadingTips,
    required super.child,
    super.key,
  });

  /// 読み込み中の小さい札を表示するか。
  final bool showLoadingTips;

  /// スコープを使わない単独画面では従来どおり表示する。
  static bool tipsEnabled(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<KoneriPresentationScope>()
          ?.showLoadingTips ??
      true;

  @override
  bool updateShouldNotify(KoneriPresentationScope oldWidget) =>
      showLoadingTips != oldWidget.showLoadingTips;
}

/// 画面いっぱいの読み込み中（フォークで追加）。
///
/// くるくるはこれまでどおりすぐ出し、長引いたときだけ下に小さい札を添える。
/// 読み込みが終われば一緒に消えるだけで、待ち時間は延ばさない。
class KoneriLoading extends StatelessWidget {
  /// コンストラクタ。
  const KoneriLoading({this.skeleton, super.key});

  /// くるくるの代わりに敷く、これから出るものの影。
  final Widget? skeleton;

  // くるくるの下に、札が入るだけの高さ
  static const double _cardSpace = 170;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final shadow = skeleton;
      if (shadow != null) {
        return Stack(
          fit: StackFit.expand,
          children: [
            shadow,
            const Center(
              child: SingleChildScrollView(
                physics: NeverScrollableScrollPhysics(),
                padding: EdgeInsets.symmetric(horizontal: 24),
                child: KoneriLoadingCard(),
              ),
            ),
          ],
        );
      }
      const spinner = Center(child: CircularProgressIndicator());
      if (!KoneriPresentationScope.tipsEnabled(context)) return spinner;
      final below = constraints.maxHeight / 2 - 40;
      if (!constraints.hasBoundedHeight || below < _cardSpace) return spinner;
      return Stack(
        children: [
          const Positioned.fill(child: spinner),
          Positioned(
            top: constraints.maxHeight / 2 + 40,
            left: 24,
            right: 24,
            height: below,
            child: const SingleChildScrollView(
              physics: NeverScrollableScrollPhysics(),
              child: Center(child: KoneriLoadingCard()),
            ),
          ),
        ],
      );
    },
  );
}

/// 読み込みが長引いたときだけ出る、小さい札。
class KoneriLoadingCard extends StatelessWidget {
  /// コンストラクタ。
  const KoneriLoadingCard({super.key});

  /// これより早く終わる読み込みには出さない。
  static const Duration delay = Duration(milliseconds: 300);

  @override
  Widget build(BuildContext context) =>
      KoneriPresentationScope.tipsEnabled(context)
      ? const _LoadingCard()
      : const SizedBox.shrink();
}

class _LoadingCard extends StatefulWidget {
  const _LoadingCard();

  @override
  State<_LoadingCard> createState() => _KoneriLoadingCardState();
}

class _KoneriLoadingCardState extends State<_LoadingCard> {
  // いま札を出している読み込み。同時に2枚は出さない
  static _KoneriLoadingCardState? _owner;

  // 続けて別の読み込みが始まったら、同じ文のままにする
  static KoneriPick? _recent;
  static DateTime _recentAt = DateTime.fromMillisecondsSinceEpoch(0);
  static const Duration _sameLoad = Duration(milliseconds: 700);

  Timer? _timer;
  KoneriPick? _pick;

  @override
  void initState() {
    super.initState();
    _timer = Timer(KoneriLoadingCard.delay, () {
      if (_owner != null || koneriDialogOpen.value) return;
      _owner = this;
      final again =
          _recent != null &&
          DateTime.now().difference(_recentAt).abs() < _sameLoad;
      setState(() => _pick = again ? _recent : KoneriSecrets.pick());
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    if (_owner == this) {
      _owner = null;
      _recent = _pick;
      _recentAt = DateTime.now();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final pick = _pick;
    if (pick == null) return const SizedBox.shrink();
    return ValueListenableBuilder(
      valueListenable: koneriDialogOpen,
      builder: (context, open, child) =>
          open ? const SizedBox.shrink() : child!,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: TweenAnimationBuilder<double>(
          tween: Tween(begin: 0, end: 1),
          duration: MediaQuery.disableAnimationsOf(context)
              ? Duration.zero
              : const Duration(milliseconds: 180),
          builder: (context, value, child) =>
              Opacity(opacity: value, child: child),
          child: KoneriCompactCard(pick: pick),
        ),
      ),
    );
  }
}
