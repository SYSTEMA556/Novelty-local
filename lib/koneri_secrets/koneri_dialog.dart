import 'dart:async';

import 'package:flutter/material.dart';
import 'package:novelty/koneri_secrets/koneri_card.dart';
import 'package:novelty/koneri_secrets/koneri_secrets.dart';

/// 大きい札を出しているか（出ている間は、読み込み中の小さい札を引っ込める）。
final ValueNotifier<bool> koneriDialogOpen = ValueNotifier(false);

/// 「コネリちゃんのヒミツ」を出す（フォークで追加）。
///
/// 端末の中の文だけを使うので、すぐに出る。もう出ているときは何もしない。
Future<void> showKoneriSecret(BuildContext context) async {
  if (koneriDialogOpen.value) return;
  koneriDialogOpen.value = true;
  try {
    await Navigator.of(context, rootNavigator: true).push(
      _KoneriRoute(
        // 出している間に描き直しや同期があっても、中身は変えない
        pick: KoneriSecrets.pickForDialog(),
        still: MediaQuery.disableAnimationsOf(context),
      ),
    );
  } finally {
    koneriDialogOpen.value = false;
  }
}

class _KoneriRoute extends RawDialogRoute<void> {
  _KoneriRoute({required KoneriPick pick, required this.still})
    : super(
        barrierColor: const Color(0xB3000000),
        barrierLabel: '閉じる',
        transitionDuration: still
            ? Duration.zero
            : const Duration(milliseconds: 180),
        pageBuilder: (context, _, _) => SafeArea(
          minimum: const EdgeInsets.all(16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: Semantics(
                scopesRoute: true,
                namesRoute: true,
                explicitChildNodes: true,
                label: 'コネリちゃんのヒミツ',
                child: KoneriSecretCard(
                  pick: pick,
                  onClose: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ),
        ),
        transitionBuilder: (context, animation, _, child) {
          final curve = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOut,
          );
          return FadeTransition(
            opacity: curve,
            child: ScaleTransition(
              scale: Tween<double>(begin: 0.96, end: 1).animate(curve),
              child: child,
            ),
          );
        },
      );

  final bool still;

  @override
  Duration get reverseTransitionDuration =>
      still ? Duration.zero : const Duration(milliseconds: 120);
}

/// コネリちゃんのボタン（フォークで追加）。
class KoneriButton extends StatefulWidget {
  /// コンストラクタ。
  const KoneriButton({this.child, super.key});

  /// 見た目（なければ、小さな丸い顔）。
  final Widget? child;

  @override
  State<KoneriButton> createState() => _KoneriButtonState();
}

class _KoneriButtonState extends State<KoneriButton> {
  bool _pressed = false;

  void _press({required bool down}) {
    if (_pressed != down) setState(() => _pressed = down);
  }

  @override
  Widget build(BuildContext context) => Tooltip(
    message: 'コネリちゃんのヒミツ',
    excludeFromSemantics: true,
    child: Semantics(
      button: true,
      label: 'コネリちゃんのヒミツ',
      excludeSemantics: true,
      onTap: () => unawaited(showKoneriSecret(context)),
      child: InkResponse(
        radius: 26,
        onTapDown: (_) => _press(down: true),
        onTapCancel: () => _press(down: false),
        onTap: () {
          _press(down: false);
          unawaited(showKoneriSecret(context));
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Center(
            widthFactor: 1,
            heightFactor: 1,
            child: AnimatedScale(
              scale: _pressed ? 0.96 : 1,
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 100),
              child: widget.child ?? const _Face(),
            ),
          ),
        ),
      ),
    ),
  );
}

class _Face extends StatelessWidget {
  const _Face();

  @override
  Widget build(BuildContext context) => Container(
    width: 34,
    height: 34,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: KoneriColors.green,
      border: Border.all(color: KoneriColors.gold, width: 1.5),
    ),
    clipBehavior: Clip.antiAlias,
    child: ClipOval(
      child: Transform.scale(
        scale: 1.12,
        child: Image.asset(
          KoneriExpression.normal.asset,
          cacheWidth: 128,
          fit: BoxFit.cover,
        ),
      ),
    ),
  );
}

