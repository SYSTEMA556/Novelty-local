import 'package:flutter/material.dart';
import 'package:novelty/theme/novelty_design.dart';

/// [showChoicePicker] の1つの選択肢（フォークで追加）。
class Choice<T> {
  /// コンストラクタ。
  const Choice({
    required this.value,
    required this.icon,
    required this.label,
    required this.description,
  });

  /// 値。
  final T value;

  /// アイコン。
  final IconData icon;

  /// 項目名。
  final String label;

  /// 短い説明。
  final String description;
}

/// 説明つきの選択肢から1つ選ぶ（フォークで追加）。
///
/// スマホでは下から出るシート、PC では [context] の部品のすぐ下の
/// 小さな窓。閉じただけなら null。[footer] は選択肢の下に置く。
Future<T?> showChoicePicker<T extends Object>(
  BuildContext context, {
  required String title,
  required List<Choice<T>> choices,
  required T selected,
  Widget? footer,
}) {
  final desktop = switch (Theme.of(context).platform) {
    TargetPlatform.windows ||
    TargetPlatform.macOS ||
    TargetPlatform.linux => true,
    _ => false,
  };
  if (!desktop) {
    return showModalBottomSheet<T>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(
            NoveltySpace.m,
            0,
            NoveltySpace.m,
            NoveltySpace.l,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  NoveltySpace.m,
                  0,
                  NoveltySpace.m,
                  NoveltySpace.s,
                ),
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              for (final choice in choices)
                _ChoiceTile(
                  choice: choice,
                  selected: choice.value == selected,
                  onTap: () => Navigator.of(context).pop(choice.value),
                ),
              ?footer,
            ],
          ),
        ),
      ),
    );
  }
  final box = context.findRenderObject()! as RenderBox;
  final overlay =
      Navigator.of(context).overlay!.context.findRenderObject()! as RenderBox;
  final below = box.localToGlobal(
    Offset(0, box.size.height + NoveltySpace.xs),
    ancestor: overlay,
  );
  return showMenu<T>(
    context: context,
    position: RelativeRect.fromRect(
      below & Size(box.size.width, 0),
      Offset.zero & overlay.size,
    ),
    constraints: const BoxConstraints(minWidth: 300, maxWidth: 360),
    items: [
      for (final choice in choices)
        PopupMenuItem<T>(
          value: choice.value,
          padding: const EdgeInsets.symmetric(horizontal: NoveltySpace.s),
          child: _ChoiceTile(
            choice: choice,
            selected: choice.value == selected,
          ),
        ),
      // 押しても閉じない
      if (footer != null)
        PopupMenuItem<T>(
          enabled: false,
          padding: EdgeInsets.zero,
          child: footer,
        ),
    ],
  );
}

class _ChoiceTile extends StatelessWidget {
  const _ChoiceTile({required this.choice, required this.selected, this.onTap});

  final Choice<Object> choice;
  final bool selected;

  /// 押したとき。null なら、外側の部品が受け取る。
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // 選んでいる項目は、薄い紫苑色
    final chosen = theme.brightness == Brightness.light
        ? const Color(0xFFE9E2F0)
        : const Color(0xFF463B54);
    return Semantics(
      selected: selected,
      child: Material(
        color: selected ? chosen : Colors.transparent,
        borderRadius: BorderRadius.circular(NoveltyRadius.m),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: NoveltySpace.m,
              vertical: NoveltySpace.s,
            ),
            child: Row(
              children: [
                Icon(choice.icon, size: 22, color: scheme.onSurfaceVariant),
                const SizedBox(width: NoveltySpace.m),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        choice.label,
                        style: theme.textTheme.bodyLarge?.copyWith(
                          fontWeight: selected ? FontWeight.w700 : null,
                        ),
                      ),
                      Text(
                        choice.description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: NoveltySpace.s),
                SizedBox(
                  width: 22,
                  child: selected
                      ? Icon(Icons.check, size: 22, color: scheme.onSurface)
                      : null,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
