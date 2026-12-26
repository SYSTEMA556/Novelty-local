/// 作品の見せ方（一覧・表紙）と、その選択（フォークで追加）。
///
/// 青空文庫・手持ちの本・Web小説で、同じ見せ方をそれぞれ選べる。
library;

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:novelty/widgets/choice_picker.dart';
import 'package:novelty/widgets/cover_title_size.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 作品の見せ方。
enum ShelfLook {
  /// 一覧。
  list('一覧', 'くわしい情報まで見られる', Icons.view_list),

  /// 表紙と帯。
  band('表紙・ひとこと付き', '題名と作者に、時間や話数を添える', Icons.grid_view),

  /// ひとことの無い帯。
  quiet('表紙・題名と作者だけ', 'いちばん静かな見た目', Icons.crop_portrait),

  /// 帯の無い表紙。
  plain('表紙を大きく', '帯をなくし、題名は表紙の下に', Icons.image_outlined),

  /// あらすじの入ったカード（ランキングだけ）。
  story('カード・あらすじ付き', 'どんな話かを読んで選べる', Icons.view_agenda_outlined);

  const ShelfLook(this.label, this.description, this.icon);

  /// 表示名。
  final String label;

  /// 説明。
  final String description;

  /// アイコン。
  final IconData icon;

  /// 表紙を並べる見せ方か。
  bool get isCover => this == band || this == quiet || this == plain;

  /// 本のある場所なら、どこでも選べる見せ方。
  static const List<ShelfLook> books = [list, band, quiet, plain];
}

/// 見せ方を選んでもらう。閉じただけなら null。
Future<ShelfLook?> pickShelfLook(
  BuildContext anchor,
  ShelfLook current, {
  List<ShelfLook> looks = ShelfLook.books,
}) => showChoicePicker<ShelfLook>(
  anchor,
  title: '見せ方',
  selected: current,
  footer: const CoverTitleSizePicker(),
  choices: [
    for (final look in looks)
      Choice(
        value: look,
        icon: look.icon,
        label: look.label,
        description: look.description,
      ),
  ],
);

/// 見せ方を覚えておく場所。
enum ShelfPlace {
  /// 手持ちの本。
  local('shelf_look_local', 'local_grid_enabled', ShelfLook.band),

  /// ライブラリのWeb小説。
  web('shelf_look_web', null, ShelfLook.band),

  /// 「見つける」のランキング。
  ranking('shelf_look_ranking', 'ranking_card_view', ShelfLook.story);

  const ShelfPlace(this.key, this.oldKey, this.oldLook);

  /// 保存先。
  final String key;

  /// 一覧⇔グリッドの2択だった頃の保存先。
  final String? oldKey;

  /// 2択でグリッドを選んでいた人に、引き継ぐ見せ方。
  final ShelfLook oldLook;

  /// 選べる見せ方。
  List<ShelfLook> get looks =>
      this == ranking ? ShelfLook.values : ShelfLook.books;
}

/// [ShelfPlace] ごとの見せ方。次に起動したときも覚えている。
// family の型の名前は、公開された入口から使えない
// ignore: specify_nonobvious_property_types
final shelfLookProvider =
    NotifierProvider.family<ShelfLookNotifier, ShelfLook, ShelfPlace>(
      ShelfLookNotifier.new,
    );

/// [shelfLookProvider] の中身。
class ShelfLookNotifier extends Notifier<ShelfLook> {
  /// コンストラクタ。
  ShelfLookNotifier(this.place);

  /// 覚えておく場所。
  final ShelfPlace place;

  // 読み終える前に本人が選んだら、保存してあった値で上書きしない
  bool _touched = false;

  @override
  ShelfLook build() {
    unawaited(_load());
    return ShelfLook.list;
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted || _touched) return;
      final saved = ShelfLook.values.asNameMap()[prefs.getString(place.key)];
      final oldKey = place.oldKey;
      if (saved != null && place.looks.contains(saved)) {
        state = saved;
      } else if (oldKey != null && (prefs.getBool(oldKey) ?? false)) {
        state = place.oldLook;
      }
    } on Object catch (e) {
      debugPrint('見せ方を読めませんでした: $e');
    }
  }

  /// 見せ方を変える。
  void select(ShelfLook look) {
    _touched = true;
    state = look;
    unawaited(_save(look));
  }

  Future<void> _save(ShelfLook look) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(place.key, look.name);
    } on Object catch (e) {
      debugPrint('見せ方を保存できませんでした: $e');
    }
  }
}

/// 見せ方を選ぶボタン。
class ShelfLookButton extends ConsumerWidget {
  /// コンストラクタ。
  const ShelfLookButton({required this.place, super.key});

  /// どこの見せ方か。
  final ShelfPlace place;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(shelfLookProvider(place));
    return IconButton(
      icon: Icon(current.icon),
      tooltip: '見せ方',
      onPressed: () async {
        final look = await pickShelfLook(context, current, looks: place.looks);
        if (look != null && context.mounted) {
          ref.read(shelfLookProvider(place).notifier).select(look);
        }
      },
    );
  }
}

/// 表紙の列数。
///
/// スマホは1枚150まで（ふつうの縦画面で3列、狭ければ2列）、広い画面は
/// 180まで。文字を大きくしている端末では、その分だけ1枚を広くする。
int shelfColumns(double width, double textScale) {
  final widest = (width < 600 ? 150 : 180) * textScale.clamp(1.0, 1.6);
  return ((width - 36) / widest).ceil().clamp(2, 24);
}

/// [look] の見せ方で描く、1冊の表紙。
class ShelfCover extends StatelessWidget {
  /// コンストラクタ。
  const ShelfCover({
    required this.look,
    required this.title,
    required this.colorSeed,
    required this.onTap,
    this.author,
    this.coverKey,
    this.note,
    this.mark,
    this.thickness = 0,
    this.spoken = const [],
    this.rank,
    this.progress,
    this.corner,
    this.onLongPress,
    super.key,
  });

  /// 見せ方。
  final ShelfLook look;

  /// 題名。
  final String title;

  /// 作者。
  final String? author;

  /// 表紙の色を決める文字列。
  final String colorSeed;

  /// 本人が選んだ絵を引く鍵。
  final String? coverKey;

  /// ひとこと付きの帯の右下に出すもの。
  final String? note;

  /// 小さな印（「旧字」「完結」など）。
  final String? mark;

  /// 本の厚み（0〜3）。
  final int thickness;

  /// 読み上げの支援機能に伝える、くわしい情報。
  final List<String> spoken;

  /// 順位。
  final int? rank;

  /// 読んだ割合（0〜1。未読なら null）。
  final double? progress;

  /// 左上に重ねる部品。
  final Widget? corner;

  /// 押したとき。
  final VoidCallback onTap;

  /// 長押ししたとき。
  final VoidCallback? onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cornerWidget = corner;
    final cover = Stack(
      children: [
        BookCover(
          title: title,
          author: author,
          colorSeed: colorSeed,
          coverKey: coverKey,
          rank: rank,
          progress: progress,
          caption: BookCaption(
            showBand: look != ShelfLook.plain,
            note: look == ShelfLook.band ? note : null,
            mark: mark,
            thickness: thickness,
            spoken: spoken,
          ),
          onTap: onTap,
          onLongPress: onLongPress,
        ),
        if (cornerWidget != null)
          Positioned(left: 0, top: 0, child: cornerWidget),
      ],
    );
    if (look != ShelfLook.plain) return cover;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        cover,
        // 表紙の読み上げに同じことが入っている
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          excludeFromSemantics: true,
          onTap: onTap,
          onLongPress: onLongPress,
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: NoveltySpace.s),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ValueListenableBuilder(
                    valueListenable: CoverTitleSize.current,
                    builder: (context, size, _) => Text(
                      title,
                      maxLines: size.scale > 1 ? 3 : 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.apply(
                        fontSizeFactor: size.scale,
                      ),
                    ),
                  ),
                  Text(
                    [?author, ?mark].join('・'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// 表紙の1行。横に並ぶ表紙の高さをそろえる。
class ShelfRow extends StatelessWidget {
  /// コンストラクタ。
  const ShelfRow({
    required this.columns,
    required this.children,
    super.key,
  });

  /// 列数。[children] が足りない分は空ける。
  final int columns;

  /// 並べる表紙。
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: NoveltySpace.m,
      vertical: NoveltySpace.s,
    ),
    child: IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (var i = 0; i < columns; i++)
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: NoveltySpace.s - 2,
                ),
                child: i < children.length
                    ? children[i]
                    : const SizedBox.shrink(),
              ),
            ),
        ],
      ),
    ),
  );
}
