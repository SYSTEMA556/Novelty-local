import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/share/novel_link.dart';
import 'package:novelty/sites/novel_source.dart';

void main() {
  group('NovelLink.find', () {
    test('なろうの作品ページ', () {
      expect(
        NovelLink.find('https://ncode.syosetu.com/N1234AB/'),
        const NovelLink(NovelSource.narou, 'n1234ab'),
      );
    });

    test('題名のあとに URL が続く文章からも見つける', () {
      expect(
        NovelLink.find('ある作品\nhttps://ncode.syosetu.com/n1234ab/12/ #なろう'),
        const NovelLink(NovelSource.narou, 'n1234ab', episode: 12),
      );
    });

    test('なろうの作品情報ページは、話の番号を持たない', () {
      expect(
        NovelLink.find(
          'https://ncode.syosetu.com/novelview/infotop/ncode/n1234ab/',
        ),
        const NovelLink(NovelSource.narou, 'n1234ab'),
      );
    });

    test('成人向けは novel18 として返す', () {
      expect(
        NovelLink.find('https://novel18.syosetu.com/n1234ab/3/?p=1'),
        const NovelLink(NovelSource.novel18, 'n1234ab', episode: 3),
      );
    });

    test('カクヨムは作品だけ（話の ID は番号ではないので使わない）', () {
      expect(
        NovelLink.find(
          'https://kakuyomu.jp/works/16818023211929539879/episodes/123',
        ),
        const NovelLink(NovelSource.kakuyomu, '16818023211929539879'),
      );
    });

    test('知らないサイトを飛ばして、次の URL を見る', () {
      expect(
        NovelLink.find(
          'https://example.com/n1234ab/ https://ncode.syosetu.com/n5678cd/',
        ),
        const NovelLink(NovelSource.narou, 'n5678cd'),
      );
    });

    test('似た名前の別のサイトは開かない', () {
      expect(
        NovelLink.find('https://ncode.syosetu.com.example.com/n1234ab/'),
        isNull,
      );
      expect(NovelLink.find('https://syosetu.com/'), isNull);
      expect(NovelLink.find('ただの文章'), isNull);
    });
  });
}
