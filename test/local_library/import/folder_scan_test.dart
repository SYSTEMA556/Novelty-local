import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/local_library/import/folder_scan.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late Directory sourceDir;
  late LocalLibraryStore store;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('folder_scan_test');
    sourceDir = Directory(p.join(tempDir.path, 'source'))..createSync();
    store = LocalLibraryStore(Directory(p.join(tempDir.path, 'library')));
  });

  tearDown(() => tempDir.deleteSync(recursive: true));

  File write(String name, String text, {DateTime? modified}) {
    final file = File(p.join(sourceDir.path, name))
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(utf8.encode(text));
    if (modified != null) file.setLastModifiedSync(modified);
    return file;
  }

  group('planScan', () {
    ScannedFile f(String id, String sig) =>
        ScannedFile(path: '/x/$id.txt', id: id, signature: sig);

    test('新しい・書き換わった・変わらない・消えたを見分ける', () {
      final plan = planScan(
        [f('new', '1:1'), f('same', '2:2'), f('changed', '3:9')],
        {'same': '2:2', 'changed': '3:3', 'gone': '4:4'},
        {'same', 'changed', 'gone'},
      );
      expect(plan.toAdd.map((e) => e.id), ['new']);
      expect(plan.toUpdate.map((e) => e.id), ['changed']);
      expect(plan.unchanged, 1);
      expect(plan.missingIds, ['gone']);
    });

    test('目印の記録が無い取り込み済みの作品は、取り込み直さない', () {
      final plan = planScan([f('old', '1:1')], {}, {'old'});
      expect(plan.toUpdate, isEmpty);
      expect(plan.unchanged, 1);
    });
  });

  test('listFolder はサブフォルダの .txt も名前順に拾い、他は無視する', () {
    write('b.txt', 'b');
    write('sub/a.txt', 'a');
    write('memo.md', 'x');
    final files = listFolder(sourceDir.path);
    expect(files.map((e) => p.basename(e.path)), ['b.txt', 'a.txt']);
  });

  group('scanFolder', () {
    test('初回は取り込み、2回目は増えた分だけ追加する', () async {
      write('一.txt', '本文一');
      final first = await store.scanFolder(sourceDir.path);
      expect(first.added, 1);

      write('二.txt', '本文二');
      final second = await store.scanFolder(sourceDir.path);
      expect(second.added, 1);
      expect(second.skipped, 1);
      expect((await store.loadWorks()).length, 2);
      expect((await store.loadSources()).single.path, sourceDir.path);
    });

    test('書き換わったファイルは取り込み直し、しおりの ID はそのまま', () async {
      write('作品.txt', '短い', modified: DateTime(2026));
      await store.scanFolder(sourceDir.path);
      final id = (await store.loadWorks()).single.id;

      write('作品.txt', 'もっと長い本文になった', modified: DateTime(2026, 2));
      final result = await store.scanFolder(sourceDir.path);
      expect(result.updated, 1);
      final work = (await store.loadWorks()).single;
      expect(work.id, id);
      expect(work.charCount, 'もっと長い本文になった'.length);
      expect(await store.readText(id), 'もっと長い本文になった');
    });

    test('消えたファイルは本棚から外し、読書位置は残す', () async {
      final file = write('消える.txt', '本文');
      await store.scanFolder(sourceDir.path);
      final id = (await store.loadWorks()).single.id;
      await store.savePositions({
        id: ReadingPosition(
          offsets: const {},
          progress: 0.5,
          updatedAt: DateTime(2026),
        ),
      });
      file.deleteSync();
      final result = await store.scanFolder(sourceDir.path);
      expect(result.missingIds, [id]);
      expect(await store.loadWorks(), isEmpty);
      expect((await store.loadPositions()).keys, [id]);
    });

    test('本文はアプリ内に写さず、元のファイルを読む', () async {
      write('参照.txt', '元の場所の本文');
      await store.scanFolder(sourceDir.path);
      final work = (await store.loadWorks()).single;
      expect(work.sourcePath, p.join(sourceDir.path, '参照.txt'));
      expect(
        File(p.join(store.textsDir.path, '${work.id}.txt')).existsSync(),
        isFalse,
      );
      expect(await store.readText(work.id), '元の場所の本文');
    });

    test('元のファイルが消えていれば、開くときに知らせる', () async {
      final file = write('消す.txt', '本文');
      await store.scanFolder(sourceDir.path);
      final id = (await store.loadWorks()).single.id;
      file.deleteSync();
      expect(
        () => store.readText(id),
        throwsA(isA<LocalSourceMissingException>()),
      );
    });

    test('以前の版で写した作品は、再スキャンで元の場所の参照にそろえる', () async {
      write('昔の.txt', '本文');
      // 以前の版の取り込み（アプリ内に写す）
      await store.importFiles([p.join(sourceDir.path, '昔の.txt')]);
      final id = (await store.loadWorks()).single.id;
      final copy = File(p.join(store.textsDir.path, '$id.txt'));
      expect(copy.existsSync(), isTrue);

      await store.scanFolder(sourceDir.path);
      final work = (await store.loadWorks()).single;
      expect(work.id, id);
      expect(work.sourcePath, isNotNull);
      expect(copy.existsSync(), isFalse);
      expect(await store.readText(id), '本文');
    });

    test('大きなファイルは文字数を見積もり、あとで数え直す', () async {
      final text = '吾輩は猫である。' * 5000;
      write('長い.txt', text);
      await store.scanFolder(sourceDir.path);
      final estimated = (await store.loadWorks()).single;
      expect(estimated.charCountEstimated, isTrue);
      // 見積もりは実際の1割以内
      expect(
        (estimated.charCount - text.length).abs(),
        lessThan(text.length ~/ 10),
      );
      await store.countEstimatedChars();
      final counted = (await store.loadWorks()).single;
      expect(counted.charCountEstimated, isFalse);
      expect(counted.charCount, text.length);
    });

    test('見つからないフォルダは知らせる', () async {
      final result = await store.scanFolder(p.join(tempDir.path, 'nothing'));
      expect(result.missingFolders, hasLength(1));
    });

    test('フォルダを忘れても作品は残る', () async {
      write('作品.txt', '本文');
      await store.scanFolder(sourceDir.path);
      await store.forgetSource(sourceDir.path);
      expect(await store.loadSources(), isEmpty);
      expect(await store.loadWorks(), hasLength(1));
    });
  });

  group('UTF-8 以外の文字コード', encodingTests);
}

// 「車の物語。」の Shift_JIS
const _sjisBytes = [142, 212, 130, 204, 149, 168, 140, 234, 129, 66];

void encodingTests() {
  late Directory tempDir;
  late Directory sourceDir;
  late LocalLibraryStore store;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('encoding_test');
    sourceDir = Directory(p.join(tempDir.path, 'source'))..createSync();
    store = LocalLibraryStore(Directory(p.join(tempDir.path, 'library')));
  });

  tearDown(() => tempDir.deleteSync(recursive: true));

  File writeSjis(String name) =>
      File(p.join(sourceDir.path, name))..writeAsBytesSync(_sjisBytes);

  test('Shift_JIS のファイルも取り込め、元のファイルはそのまま', () async {
    final file = writeSjis('古い.txt');
    final result = await store.scanFolder(sourceDir.path);
    expect(result.added, 1);
    expect(result.nonUtf8, 1);
    expect(result.converted, 0);
    final id = (await store.loadWorks()).single.id;
    expect(await store.readText(id), '車の物語。');
    expect(file.readAsBytesSync(), _sjisBytes);
  });

  test('設定を入れると、元のファイルを UTF-8 に書き直す', () async {
    final file = writeSjis('古い.txt');
    await store.saveTextOptions(
      const LocalTextOptions(convertSourceToUtf8: true),
    );
    final result = await store.scanFolder(sourceDir.path);
    expect(result.converted, 1);
    expect(utf8.decode(file.readAsBytesSync()), '車の物語。');
    // 書き直したことで「書き換わった」とは扱わない
    final again = await store.scanFolder(sourceDir.path);
    expect(again.updated, 0);
    expect(again.added, 0);
  });

  test('取り込み済みのフォルダをあとからまとめて書き直せる', () async {
    final file = writeSjis('古い.txt');
    await store.scanFolder(sourceDir.path);
    final result = await store.convertSourcesToUtf8();
    expect(result.converted, 1);
    expect(utf8.decode(file.readAsBytesSync()), '車の物語。');
    expect((await store.scanFolder(sourceDir.path)).updated, 0);
  });

  test('読めない文字があるファイルは書き直さない', () {
    final file = File(p.join(sourceDir.path, 'a.txt'))
      ..writeAsBytesSync([..._sjisBytes, 0x80]);
    final result = readSourceText(file.path, convertSource: true);
    expect(result.nonUtf8, isTrue);
    expect(result.converted, isFalse);
    expect(file.readAsBytesSync(), [..._sjisBytes, 0x80]);
  });
}
