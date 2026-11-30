import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/reading_records/book_tags.dart';
import 'package:novelty/reading_records/reading_journal.dart';

void main() {
  LocalWork work({
    String fileName = 'a.txt',
    int chars = 1000,
    String? author,
  }) => LocalWork(
    id: 'a',
    title: 'a',
    fileName: fileName,
    charCount: chars,
    addedAt: DateTime.fromMillisecondsSinceEpoch(0),
    author: author,
  );

  group('fileTagsOf', () {
    test('文字数で短編・中編・長編', () {
      expect(fileTagsOf(work(chars: 39999)), contains('短編'));
      expect(fileTagsOf(work(chars: 80000)), contains('中編'));
      expect(fileTagsOf(work(chars: 300000)), contains('長編'));
    });

    test('作者名の文字で日本の作家・海外の作家', () {
      expect(fileTagsOf(work(author: '北野勇作')), contains('日本の作家'));
      expect(
        fileTagsOf(work(author: 'ジェイムズ・ティプトリー・ジュニア')),
        contains('海外の作家'),
      );
      // カタカナだけの日本の筆名もあるが、漢字・ひらがなが混ざれば日本の作家
      expect(fileTagsOf(work(author: '住野よる')), contains('日本の作家'));
    });

    test('ファイル名の分類・賞・青空文庫', () {
      final tags = fileTagsOf(
        work(
          fileName:
              '(一般小説) [澁澤龍彦] 高丘親王航海記 《読売文学賞受賞作》 '
              '(青空文庫対応txt).txt',
        ),
      );
      expect(
        tags,
        containsAll(['一般小説', '受賞作', '読売文学賞', '青空文庫']),
      );
      // シリーズ名や巻数のかっこは分類にしない
      expect(
        fileTagsOf(work(fileName: '(「七瀬」三部作 １) 家族八景.txt')),
        isNot(contains('「七瀬」三部作 １')),
      );
    });
  });

  group('guessContentTags', () {
    test('言葉の多さから内容を推測する', () {
      final text = '探偵は事件の現場で刑事と話した。犯人は誰か。' * 80;
      expect(guessContentTags(text), contains('ミステリー'));
    });

    test('短すぎる・手がかりが無いときは付けない', () {
      expect(guessContentTags('短い'), isEmpty);
      expect(guessContentTags('今日は晴れていた。' * 200), isEmpty);
    });
  });

  group('JournalEntry', () {
    test('外した自動のタグは出さず、自分で付けたタグは出す', () {
      final entry = JournalEntry(
        updatedAt: DateTime(2026),
        autoTags: const ['恋愛', 'SF'],
        hiddenTags: const ['SF'],
        tags: const ['泣ける'],
      );
      expect(entry.allTags, ['恋愛', '泣ける']);
      final restored = JournalEntry.fromJson(entry.toJson());
      expect(restored.allTags, ['恋愛', '泣ける']);
    });

    test('スタンプの進み', () {
      expect(stampProgress(0), (earned: 0, next: 1, remaining: 1));
      expect(stampProgress(4), (earned: 2, next: 5, remaining: 1));
      expect(stampProgress(500).next, isNull);
    });
  });
}
