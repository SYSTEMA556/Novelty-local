import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/backup/novelty_local_backup.dart';
import 'package:novelty/read_aloud/voice_cast.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  late Directory from;
  late Directory to;

  void write(Directory root, String name, Object json) {
    File(p.join(root.path, name))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(jsonEncode(json));
  }

  Object? read(Directory root, String name) {
    final file = File(p.join(root.path, name));
    return file.existsSync() ? jsonDecode(file.readAsStringSync()) : null;
  }

  setUp(() {
    from = Directory.systemTemp.createTempSync('backup_from');
    to = Directory.systemTemp.createTempSync('backup_to');
  });

  tearDown(() {
    from.deleteSync(recursive: true);
    to.deleteSync(recursive: true);
  });

  test('作品別の配役を復元し、旧形式では上書きしない', () {
    const cast = '{"book":{"霊夢":"voicevox:test"}}';
    final bytes = buildLocalBackup(from, cast: cast);
    expect(restoreLocalBackup(to, bytes).cast, cast);
    expect(restoreLocalBackup(to, buildLocalBackup(from)).cast, isNull);
  });

  test('配役の形式が壊れていたら読書位置を上書きする前に止める', () {
    const path = 'local_library/positions.json';
    write(from, path, {'book': 1});
    write(to, path, {'book': 99});
    for (final cast in ['[]', '{"book":1}', '{"book":{"霊夢":false}}']) {
      final bytes = buildLocalBackup(from, cast: cast);
      expect(() => restoreLocalBackup(to, bytes), throwsFormatException);
      expect(read(to, path), {'book': 99});
    }
  });

  test('復元した配役を永続化し旧版の復元では維持する', () async {
    SharedPreferences.setMockInitialValues({});
    addTearDown(() => VoiceCast.restore('{}'));
    const raw = '{"book":{"霊夢":"voicevox:metan"}}';
    final bytes = buildLocalBackup(from, cast: raw);
    await VoiceCast.restore(restoreLocalBackup(to, bytes).cast);
    final legacy = restoreLocalBackup(to, buildLocalBackup(from));
    await VoiceCast.restore(legacy.cast);
    expect(VoiceCast.forWork('book')['霊夢'], 'voicevox:metan');
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('reader.cast.v1'), raw);
  });

  test('記録・しおり・設定を保存して戻せる。本文と端末の許可は入れない', () {
    write(from, 'reader/reading_journal.json', {
      'w1': {'rating': 5, 'updatedAt': 0},
    });
    write(from, 'local_library/positions.json', {'w1': <String, Object>{}});
    write(from, 'local_library/sources.json', ['content://tree']);
    File(p.join(from.path, 'local_library', 'texts', 'w1.txt'))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync('本文');

    final bytes = buildLocalBackup(from);
    final names = ZipDecoder().decodeBytes(bytes).map((f) => f.name).toSet();
    expect(names, contains('reader/reading_journal.json'));
    expect(names, isNot(contains('local_library/sources.json')));
    expect(names.any((n) => n.contains('texts')), isFalse);

    final summary = restoreLocalBackup(to, bytes);
    expect(summary.files, 2);
    expect(read(to, 'reader/reading_journal.json'), {
      'w1': {'rating': 5, 'updatedAt': 0},
    });
    expect(read(to, 'local_library/sources.json'), isNull);
  });

  test('本棚の一覧は置き換えず、手で直した作品名・作者・読み仮名だけ写す', () {
    write(from, 'local_library/index.json', [
      {'id': 'a', 'title': '直した題', 'author': '直した人', 'manualMeta': true},
      {'id': 'b', 'title': 'b', 'titleReading': 'びー'},
      {'id': 'gone', 'title': '今は無い', 'manualMeta': true},
    ]);
    write(to, 'local_library/index.json', [
      {'id': 'a', 'title': '元の題', 'author': null, 'manualMeta': false},
      {'id': 'b', 'title': 'b'},
      {'id': 'c', 'title': 'c'},
    ]);
    final summary = restoreLocalBackup(to, buildLocalBackup(from));
    expect(summary.mergedWorks, 2);
    final index = (read(to, 'local_library/index.json')! as List)
        .cast<Map<String, dynamic>>();
    expect(index.map((w) => w['id']), ['a', 'b', 'c']);
    expect(index[0]['title'], '直した題');
    expect(index[0]['author'], '直した人');
    expect(index[1]['titleReading'], 'びー');
  });

  test('選んだ表紙の絵も保存し、戻すと同じ本の今の絵と入れ替わる', () {
    final mark = 'a' * 40;
    final other = 'b' * 40;
    File cover(Directory root, String name) =>
        File(p.join(root.path, 'covers', name));
    cover(from, '${mark}_1.img')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync([1, 2, 3]);
    cover(from, 'memo.txt').writeAsStringSync('関係ないファイル');
    cover(to, '${mark}_9.img')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync([9]);
    cover(to, '${other}_5.img').writeAsBytesSync([5]);

    restoreLocalBackup(to, buildLocalBackup(from));

    expect(cover(to, '${mark}_1.img').readAsBytesSync(), [1, 2, 3]);
    expect(cover(to, '${mark}_9.img').existsSync(), isFalse);
    expect(cover(to, '${other}_5.img').existsSync(), isTrue);
    expect(cover(to, 'memo.txt').existsSync(), isFalse);
  });

  test('ほかの zip は受け付けない', () {
    final archive = Archive()
      ..addFile(ArchiveFile('reader/x.json', 2, utf8.encode('{}')));
    expect(
      () => restoreLocalBackup(to, ZipEncoder().encode(archive)),
      throwsFormatException,
    );
  });
}
