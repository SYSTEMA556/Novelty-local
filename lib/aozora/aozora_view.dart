/// 青空文庫の一覧の見せ方（フォークで追加）。
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/aozora/aozora_catalog.dart';
import 'package:novelty/aozora/aozora_index.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 作品の見せ方。
enum AozoraLook {
  /// 一覧。
  list('一覧', '文字数や文字遣いまで見られる'),

  /// 表紙と帯。
  band('表紙・ひとこと付き', '題名と作者に、読む時間か順位を添える'),

  /// ひとことの無い帯。
  quiet('表紙・題名と作者だけ', 'いちばん静かな見た目'),

  /// 帯の無い表紙。
  plain('表紙を大きく', '帯をなくし、題名は表紙の下に');

  const AozoraLook(this.label, this.description);

  /// 表示名。
  final String label;

  /// 説明。
  final String description;
}

/// 並び順・絞り込み・見せ方・探している言葉。
@immutable
class AozoraView {
  /// コンストラクタ。
  const AozoraView({
    this.sort = AozoraSort.newest,
    this.length = AozoraLength.all,
    this.look = AozoraLook.band,
    this.query = '',
  });

  /// 並び順。
  final AozoraSort sort;

  /// 文章量の絞り込み。
  final AozoraLength length;

  /// 作品の見せ方。
  final AozoraLook look;

  /// 探している言葉。アプリを閉じるまで覚える。
  final String query;

  /// 一部を変えた写し。
  AozoraView copyWith({
    AozoraSort? sort,
    AozoraLength? length,
    AozoraLook? look,
    String? query,
  }) => AozoraView(
    sort: sort ?? this.sort,
    length: length ?? this.length,
    look: look ?? this.look,
    query: query ?? this.query,
  );
}

/// 青空文庫の一覧の見せ方。並び順・文章量・見せ方は、次に起動したときも覚えている。
final aozoraViewProvider = NotifierProvider<AozoraViewNotifier, AozoraView>(
  AozoraViewNotifier.new,
);

/// [aozoraViewProvider] の中身。
class AozoraViewNotifier extends Notifier<AozoraView> {
  /// 並び順の保存先。
  static const sortKey = 'aozora_sort';

  /// 文章量の保存先。
  static const lengthKey = 'aozora_length';

  /// 見せ方の保存先。
  static const lookKey = 'aozora_look';

  // 読み終える前に本人が選んだら、保存してあった値で上書きしない
  bool _touched = false;

  @override
  AozoraView build() {
    unawaited(_load());
    return const AozoraView();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!ref.mounted || _touched) return;
      state = state.copyWith(
        sort: AozoraSort.values.asNameMap()[prefs.getString(sortKey)],
        length: AozoraLength.values.asNameMap()[prefs.getString(lengthKey)],
        look: AozoraLook.values.asNameMap()[prefs.getString(lookKey)],
      );
    } on Object catch (e) {
      debugPrint('青空文庫の並び順を読めませんでした: $e');
    }
  }

  Future<void> _save(String key, String value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, value);
    } on Object catch (e) {
      debugPrint('青空文庫の並び順を保存できませんでした: $e');
    }
  }

  /// 並び順を変える。
  void setSort(AozoraSort sort) {
    _touched = true;
    state = state.copyWith(sort: sort);
    unawaited(_save(sortKey, sort.name));
  }

  /// 文章量を変える。
  void setLength(AozoraLength length) {
    _touched = true;
    state = state.copyWith(length: length);
    unawaited(_save(lengthKey, length.name));
  }

  /// 見せ方を変える。
  void setLook(AozoraLook look) {
    _touched = true;
    state = state.copyWith(look: look);
    unawaited(_save(lookKey, look.name));
  }

  /// 探す言葉を変える。
  void setQuery(String query) => state = state.copyWith(query: query);
}
