/// 設定やメニューの「まとまり」（フォークで追加）。
///
/// 項目を角の丸い1枚の札にまとめ、見出しを上に置く。
/// 項目の左には色付きの四角に入れたアイコンを置き、目で探しやすくする。
library;

import 'package:flutter/material.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/utils/font_family.dart';

/// 見出し付きの項目のまとまり。
class SettingsGroup extends StatelessWidget {
  /// コンストラクタ。
  const SettingsGroup({required this.children, this.title, super.key});

  /// 見出し（無ければ出さない）。
  final String? title;

  /// 項目。
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final titleText = title;
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        NoveltySpace.l,
        NoveltySpace.s,
        NoveltySpace.l,
        NoveltySpace.m,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (titleText != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                NoveltySpace.xs,
                0,
                0,
                NoveltySpace.s,
              ),
              child: Text(
                titleText,
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  fontFamily: novelBodyFontFamily,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.3,
                ),
              ),
            ),
          Card(
            margin: EdgeInsets.zero,
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 64,
                      color: theme.colorScheme.outlineVariant.withValues(
                        alpha: 0.5,
                      ),
                    ),
                  child,
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// 色付きの四角に入れたアイコン。
class SettingsIcon extends StatelessWidget {
  /// コンストラクタ。
  const SettingsIcon(this.icon, {required this.color, super.key});

  /// アイコン。
  final IconData icon;

  /// 色。
  final Color color;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 34,
      height: 34,
      decoration: BoxDecoration(
        color: color.withValues(alpha: dark ? 0.28 : 0.14),
        borderRadius: BorderRadius.circular(NoveltyRadius.s),
      ),
      child: Icon(
        icon,
        size: 20,
        color: dark ? Color.lerp(color, Colors.white, 0.45) : color,
      ),
    );
  }
}

/// まとまりの中の1項目（押すと別の画面へ）。
class SettingsTile extends StatelessWidget {
  /// コンストラクタ。
  const SettingsTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.onTap,
    this.subtitle,
    super.key,
  });

  /// アイコン。
  final IconData icon;

  /// アイコンの色。
  final Color color;

  /// 名前。
  final String title;

  /// 説明（1行）。
  final String? subtitle;

  /// 押したとき。
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final subtitleText = subtitle;
    return ListTile(
      shape: const RoundedRectangleBorder(),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: NoveltySpace.l,
      ),
      minVerticalPadding: NoveltySpace.m,
      leading: SettingsIcon(icon, color: color),
      title: Text(title),
      subtitle: subtitleText == null
          ? null
          : Text(subtitleText, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: Icon(
        Icons.chevron_right,
        color: Theme.of(context).colorScheme.outline,
      ),
      onTap: onTap,
    );
  }
}

/// まとまりの中の、入／切の項目。
class SettingsSwitchTile extends StatelessWidget {
  /// コンストラクタ。
  const SettingsSwitchTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.value,
    required this.onChanged,
    this.subtitle,
    super.key,
  });

  /// アイコン。
  final IconData icon;

  /// アイコンの色。
  final Color color;

  /// 名前。
  final String title;

  /// 説明。
  final String? subtitle;

  /// 今の値。
  final bool value;

  /// 切り替えたとき。
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) {
    final subtitleText = subtitle;
    return SwitchListTile(
      shape: const RoundedRectangleBorder(),
      contentPadding: const EdgeInsets.only(
        left: NoveltySpace.l,
        right: NoveltySpace.m,
      ),
      secondary: SettingsIcon(icon, color: color),
      title: Text(title),
      subtitle: subtitleText == null ? null : Text(subtitleText),
      value: value,
      onChanged: onChanged,
    );
  }
}
