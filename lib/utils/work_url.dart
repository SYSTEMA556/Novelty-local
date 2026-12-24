import 'package:novelty/sites/novel_source.dart';
import 'package:novelty/utils/ncode_utils.dart';

/// 作品ページのURLを組み立てる。
///
/// - なろう: `https://ncode.syosetu.com/{ncode}/`
/// - カクヨム: `https://kakuyomu.jp/works/{workId}`
/// - なろうR18: `https://novel18.syosetu.com/{workId}/`
String buildWorkUrl(
  NovelSource source, {
  String? ncode,
  String? workId,
}) {
  switch (source) {
    case NovelSource.narou:
      return '${source.baseUrl}/${ncode?.toNormalizedNcode() ?? ''}/';
    case NovelSource.kakuyomu:
      return '${source.baseUrl}/works/${workId ?? ''}';
    case NovelSource.novel18:
      final code = (workId ?? ncode)?.toNormalizedNcode() ?? '';
      return '${source.baseUrl}/$code/';
  }
}
