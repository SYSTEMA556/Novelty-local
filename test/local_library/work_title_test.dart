import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/local_library/local_library_models.dart';
import 'package:novelty/local_library/work_title.dart';

void main() {
  LocalWork work(String id, String title, String? author) => LocalWork(
    id: id,
    title: title,
    fileName: '$id.txt',
    charCount: 1,
    addedAt: DateTime.fromMillisecondsSinceEpoch(0),
    author: author,
  );

  group('displayTitleOf', () {
    test('ファイルの説明のかっこを外す', () {
      expect(
        displayTitleOf('三島由紀夫の世界 (青空文庫対応txt 表紙付)(校正08-04-25)'),
        '三島由紀夫の世界',
      );
      expect(displayTitleOf('金閣寺 (ルビ無しtxt) (2)'), '金閣寺');
      expect(displayTitleOf('悪霊がいっぱい（校正済み）'), '悪霊がいっぱい');
    });

    test('作品名の一部のかっこや巻数は残す', () {
      expect(
        displayTitleOf('(悪霊シリーズ第1巻)悪霊がいっぱい'),
        '(悪霊シリーズ第1巻)悪霊がいっぱい',
      );
      expect(displayTitleOf('ドグラ・マグラ(上)'), 'ドグラ・マグラ(上)');
      // 空白の無い番号はコピーの印とは限らないので残す
      expect(displayTitleOf('第三部(2)'), '第三部(2)');
    });

    test('全部が飾りなら元のまま', () {
      expect(displayTitleOf('(青空文庫txt)'), '(青空文庫txt)');
    });
  });

  group('groupWorkVersions', () {
    test('同じ作者の同じ作品の版違いを1つにまとめ、並びは保つ', () {
      final works = [
        work('a', '悪霊がいっぱい (3)', '小野不由美'),
        work('b', '別の本', '小野不由美'),
        work('c', '悪霊がいっぱい（校正08-01-01）', '小野不由美'),
        work('d', '悪霊がいっぱい', '別の人'),
      ];
      final grouped = groupWorkVersions(works);
      expect(grouped.heads.map((w) => w.id), ['a', 'b', 'd']);
      expect(grouped.versions['a']!.map((w) => w.id), ['a', 'c']);
      expect(grouped.versions.containsKey('b'), isFalse);
    });

    test('読みかけの版があれば、それを代表にする', () {
      final works = [
        work('a', '金閣寺', '三島由紀夫'),
        work('b', '金閣寺 (2)', '三島由紀夫'),
      ];
      final grouped = groupWorkVersions(works, readIds: {'b'});
      expect(grouped.heads.single.id, 'b');
      expect(grouped.versions['b'], hasLength(2));
    });
  });
}
