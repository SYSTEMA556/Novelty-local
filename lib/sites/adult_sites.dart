/// 成人向けのサイトを、設定に合わせて出し入れする（フォークで追加）。
///
/// 最初は切ってあり、「もっと」で年齢確認を通した人にだけ出す。
/// 切っている間は、すでに本棚や履歴に入っているものも画面に出さない
/// （消しはしないので、入れ直せば戻る）。
library;

import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/settings_provider.dart';

const List<NovelSource> _generalSources = [
  NovelSource.narou,
  NovelSource.kakuyomu,
];

/// 画面に出してよいサイトの一覧。
final Provider<List<NovelSource>> visibleSourcesProvider = Provider((ref) {
  final adult =
      ref.watch(settingsProvider.select((s) => s.value?.adultSitesEnabled)) ??
      false;
  return adult ? NovelSource.values : _generalSources;
});
