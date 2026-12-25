import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:novelty/koneri_guide/koneri_guide.dart';
import 'package:novelty/router/router.dart';
import 'package:novelty/theme/novelty_design.dart';

/// アプリのルートを切り替えるシェル。
class ScaffoldPage extends StatelessWidget {
  /// コンストラクタ。
  const ScaffoldPage({required this.child, super.key});

  /// 選択中のページ。
  final Widget child;

  @override
  Widget build(BuildContext context) => ShoonAdaptiveShell(
    selectedIndex: _calculateSelectedIndex(context),
    onSelected: (index) => _onItemTapped(index, context),
    child: child,
  );

  static int _calculateSelectedIndex(BuildContext context) {
    final location = GoRouterState.of(context).uri.toString();
    if (location.startsWith('/explore')) return 1;
    if (location.startsWith('/history')) return 2;
    if (location.startsWith('/more')) return 3;
    return 0;
  }

  void _onItemTapped(int index, BuildContext context) {
    switch (index) {
      case 0:
        const LibraryRoute().go(context);
      case 1:
        const ExploreRoute().go(context);
      case 2:
        const HistoryRoute().go(context);
      case 3:
        const MoreRoute().go(context);
    }
  }
}

/// 狭い画面では下部、広い画面では左側にナビゲーションを置く。
///
/// 両方で同じ子ツリーを維持して、回転や窓のサイズ変更で検索・タブの状態を失わない。
class ShoonAdaptiveShell extends StatefulWidget {
  /// コンストラクタ。
  const ShoonAdaptiveShell({
    required this.selectedIndex,
    required this.onSelected,
    required this.child,
    super.key,
  });

  /// 現在選んでいる項目。
  final int selectedIndex;

  /// 項目を選択したとき。
  final ValueChanged<int> onSelected;

  /// ページ本体。
  final Widget child;

  @override
  State<ShoonAdaptiveShell> createState() => _ShoonAdaptiveShellState();
}

class _ShoonAdaptiveShellState extends State<ShoonAdaptiveShell> {
  static const List<(IconData, IconData, String)> _items = [
    (Icons.auto_stories_outlined, Icons.auto_stories, 'ライブラリ'),
    (Icons.explore_outlined, Icons.explore, '見つける'),
    (Icons.history, Icons.history, '履歴'),
    (Icons.more_horiz, Icons.more_horiz, 'もっと'),
  ];
  final GlobalKey _exploreTarget = GlobalKey();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      body: LayoutBuilder(
        builder: (context, constraints) {
          final wide =
              constraints.maxWidth >= 900 && constraints.maxHeight >= 420;
          return Flex(
            direction: wide ? Axis.horizontal : Axis.vertical,
            // 本体が常に最初の子になるよう、広い場合だけ並べる向きを反転する。
            textDirection: wide ? TextDirection.rtl : TextDirection.ltr,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: MediaQuery.removePadding(
                  context: context,
                  removeBottom: !wide,
                  child: widget.child,
                ),
              ),
              KoneriGuideAnchor(
                step: KoneriGuideStep.library,
                enabled: widget.selectedIndex == 0,
                navigationItems: wide ? null : _items.length,
                targetKey: wide ? _exploreTarget : null,
                onNext: () => widget.onSelected(1),
                child: wide
                    ? _sidebar(context)
                    : BottomNavigationBar(
                        items: [
                          for (final (icon, active, label) in _items)
                            BottomNavigationBarItem(
                              icon: Icon(icon),
                              activeIcon: Icon(active),
                              label: label,
                            ),
                        ],
                        currentIndex: widget.selectedIndex,
                        selectedItemColor: scheme.primary,
                        unselectedItemColor: scheme.onSurfaceVariant,
                        backgroundColor: scheme.surfaceContainerLow,
                        elevation: 0,
                        onTap: widget.onSelected,
                        type: BottomNavigationBarType.fixed,
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _sidebar(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return SizedBox(
      key: const ValueKey('shoon-sidebar'),
      width: scale > 1.4 ? 252 : 208,
      child: Material(
        color: scheme.surfaceContainerLow,
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border(right: BorderSide(color: scheme.outlineVariant)),
          ),
          child: SafeArea(
            child: ListView(
              padding: const EdgeInsets.all(NoveltySpace.m),
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: NoveltySpace.s,
                    vertical: NoveltySpace.xl,
                  ),
                  child: Text(
                    '書音コネリ',
                    style: theme.appBarTheme.titleTextStyle?.copyWith(
                      color: scheme.primary,
                    ),
                  ),
                ),
                const Divider(),
                const SizedBox(height: NoveltySpace.m),
                for (final (index, (icon, active, label)) in _items.indexed)
                  Padding(
                    key: index == 1 ? _exploreTarget : null,
                    padding: const EdgeInsets.only(bottom: NoveltySpace.xs),
                    child: ListTile(
                      leading: Icon(
                        index == widget.selectedIndex ? active : icon,
                      ),
                      title: Text(label),
                      selected: index == widget.selectedIndex,
                      selectedColor: scheme.onPrimaryContainer,
                      selectedTileColor: scheme.primaryContainer,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(NoveltyRadius.s),
                      ),
                      onTap: () => widget.onSelected(index),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
