import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/local_library/data/local_library_models.dart';
import 'package:novelty/local_library/data/local_library_store.dart';
import 'package:novelty/local_library/meta/meta_rules.dart';
import 'package:path/path.dart' as p;

void main() {
  late Directory tempDir;
  late Directory sourceDir;
  late LocalLibraryStore store;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('local_library_test');
    sourceDir = Directory(p.join(tempDir.path, 'source'))..createSync();
    store = LocalLibraryStore(Directory(p.join(tempDir.path, 'library')));
  });

  tearDown(() {
    tempDir.deleteSync(recursive: true);
  });

  String writeSource(String name, List<int> bytes) {
    final file = File(p.join(sourceDir.path, name))..writeAsBytesSync(bytes);
    return file.path;
  }

  test('SQLite索引は既存本棚から復元され削除も反映する', () async {
    final path = writeSource('作品.txt', utf8.encode('ある日のこと。'));
    await store.importFiles([path]);
    final work = (await store.loadWorks()).single;
    expect(await store.findWork(work.id), work);
    expect(File(p.join(store.rootDir.path, 'index.json.sqlite')).existsSync(),
        isTrue);
    await store.deleteWorks({work.id});
    expect(await store.findWork(work.id), isNull);
  });

  group('idForFileName', () {
    test('同じファイル名なら同じID、異なれば異なるIDになる', () {
      final a1 = LocalLibraryStore.idForFileName('作品A.txt');
      final a2 = LocalLibraryStore.idForFileName('作品A.txt');
      final b = LocalLibraryStore.idForFileName('作品B.txt');
      expect(a1, a2);
      expect(a1, isNot(b));
      expect(a1, hasLength(16));
    });
  });

  group('importFiles', () {
    test('テキストを取り込み、一覧と本文を保存する', () async {
      final path = writeSource('吾輩は猫である.txt', utf8.encode('名前はまだ無い。'));

      final result = await store.importFiles([path]);

      expect(result.added, 1);
      expect(result.skipped, 0);
      expect(result.failedFiles, isEmpty);

      final works = await store.loadWorks();
      expect(works, hasLength(1));
      expect(works.single.title, '吾輩は猫である');
      expect(works.single.charCount, 8);
      expect(await store.readText(works.single.id), '名前はまだ無い。');
    });

    test('BOM付きUTF-8はBOMを除いて保存する', () async {
      final path = writeSource('bom.txt', [
        0xEF,
        0xBB,
        0xBF,
        ...utf8.encode('本文'),
      ]);

      await store.importFiles([path]);

      final works = await store.loadWorks();
      expect(await store.readText(works.single.id), '本文');
    });

    test('取り込み済みのファイル名は飛ばす', () async {
      final path = writeSource('a.txt', utf8.encode('一回目'));
      await store.importFiles([path]);

      final result = await store.importFiles([path]);

      expect(result.added, 0);
      expect(result.skipped, 1);
      expect(await store.loadWorks(), hasLength(1));
    });

    test('Shift_JIS も取り込み、読めないファイルは失敗として報告する', () async {
      // Shift_JIS の「猫」
      final sjis = writeSource('sjis.txt', [0x94, 0x4C]);
      // どの文字コードでも読めないバイト列（画像などの別物）
      final bad = writeSource('bad.txt', [
        for (var i = 0; i < 400; i++) [0x80, 0xFF, 0xFD][i % 3],
      ]);
      final good = writeSource('ok.txt', utf8.encode('読める'));

      final result = await store.importFiles([sjis, bad, good]);

      expect(result.added, 2);
      expect(result.nonUtf8, 1);
      expect(result.failedFiles, ['bad.txt']);
      final works = await store.loadWorks();
      final cat = works.firstWhere((w) => w.fileName == 'sjis.txt');
      expect(await store.readText(cat.id), '猫');
    });

    test('バッチをまたいでも全件取り込み、進捗を通知する', () async {
      final paths = [
        for (var i = 0; i < 25; i++) writeSource('f$i.txt', utf8.encode('$i')),
      ];
      final progress = <int>[];

      final result = await store.importFiles(
        paths,
        batchSize: 10,
        onProgress: (done, total) => progress.add(done),
      );

      expect(result.added, 25);
      // 何組かを同時に読むので、知らせる間隔はコアの数で変わる。
      // 増えていくことと、最後に全件になることだけを確かめる
      expect(progress.last, 25);
      for (var i = 1; i < progress.length; i++) {
        expect(progress[i], greaterThan(progress[i - 1]));
      }
      expect(await store.loadWorks(), hasLength(25));
    });
  });

  group('positions', () {
    test('読書位置を保存して読み戻せる', () async {
      final position = ReadingPosition(
        offsets: const {'h': 1234.5, 'vp': 3},
        progress: 0.4,
        updatedAt: DateTime.fromMillisecondsSinceEpoch(1000),
      );

      await store.savePositions({'id1': position});
      final loaded = await store.loadPositions();

      expect(loaded['id1']!.offsets, {'h': 1234.5, 'vp': 3.0});
      expect(loaded['id1']!.progress, 0.4);
      expect(loaded['id1']!.updatedAt, position.updatedAt);
    });

    test('保存前は空', () async {
      expect(await store.loadPositions(), isEmpty);
    });
  });

  group('deleteWorks', () {
    test('本文・一覧・読書位置をまとめて削除する', () async {
      final path = writeSource('消す.txt', utf8.encode('本文'));
      await store.importFiles([path]);
      final id = (await store.loadWorks()).single.id;
      await store.savePositions({
        id: ReadingPosition(
          offsets: const {},
          progress: 0.5,
          updatedAt: DateTime.now(),
        ),
      });

      await store.deleteWorks({id});

      expect(await store.loadWorks(), isEmpty);
      expect(await store.loadPositions(), isEmpty);
      expect(
        File(p.join(store.textsDir.path, '$id.txt')).existsSync(),
        isFalse,
      );
    });
  });

  group('作者の読み取り', () {
    test('取り込み時に本文冒頭とファイル名から作者を読み取る', () async {
      final a = writeSource('山田_海辺の話.txt', utf8.encode('本文'));
      final b = writeSource(
        '00001_20140101_1200_題.txt',
        utf8.encode('<div class="info">\n「題」\n作者:オーナー\n</div>\n'),
      );

      await store.importFiles([a, b]);

      final works = {for (final w in await store.loadWorks()) w.fileName: w};
      expect(works['山田_海辺の話.txt']!.author, '山田');
      expect(works['山田_海辺の話.txt']!.title, '海辺の話');
      expect(works['00001_20140101_1200_題.txt']!.author, 'オーナー');
      expect(works['00001_20140101_1200_題.txt']!.title, '題');
    });

    test('作者機能より前に取り込んだ作品は、読み込み時に読み取り直す', () async {
      final path = writeSource('山田_海辺の話.txt', utf8.encode('本文'));
      await store.importFiles([path]);
      // 旧形式（author・metaVersion なし）の一覧に書き戻す
      final old = (await store.loadWorks()).single;
      final legacy = old.toJson()
        ..remove('author')
        ..remove('metaVersion')
        ..['title'] = '山田_海辺の話';
      File(
        p.join(store.rootDir.path, 'index.json'),
      ).writeAsStringSync(jsonEncode([legacy]));

      final migrated = (await store.loadWorks()).single;

      expect(migrated.author, '山田');
      expect(migrated.title, '海辺の話');
      expect(migrated.metaVersion, LocalWork.currentMetaVersion);
      // 2回目以降は保存済みの結果を使う
      final raw = File(
        p.join(store.rootDir.path, 'index.json'),
      ).readAsStringSync();
      expect(raw, contains('"metaVersion":${LocalWork.currentMetaVersion}'));
    });
  });

  group('ルールと手修正', () {
    test('ルールは未保存なら初期設定、保存すれば読み戻せる', () async {
      expect(await store.loadRules(), MetaRuleSet.defaults);
      final custom = MetaRuleSet.defaults.copyWith(
        rules: [
          const MetaRule.builtin(BuiltinRule.nameDash),
          const MetaRule.builtin(BuiltinRule.nameUnderscore, enabled: false),
        ],
      );

      await store.saveRules(custom);

      expect(await store.loadRules(), MetaRuleSet.fromJson(custom.toJson()));
    });

    test('ルール変更後の再判定で作者が変わる', () async {
      final path = writeSource('A_B-C.txt', utf8.encode('本文'));
      await store.importFiles([path]);
      expect((await store.loadWorks()).single.author, 'A');

      await store.saveRules(
        MetaRuleSet.defaults.copyWith(
          rules: [const MetaRule.builtin(BuiltinRule.nameDash)],
        ),
      );
      final changed = await store.redetectAll();

      expect(changed, 1);
      final work = (await store.loadWorks()).single;
      expect(work.author, 'A_B');
      expect(work.title, 'C');
    });

    test('手で修正した作品は再判定しない。取り消せば自動判定に戻る', () async {
      final path = writeSource('山田_題.txt', utf8.encode('本文'));
      await store.importFiles([path]);
      final id = (await store.loadWorks()).single.id;

      await store.editWorkMeta(id, title: '正しい題', author: '正しい作者');
      await store.redetectAll();

      var work = (await store.loadWorks()).single;
      expect(work.title, '正しい題');
      expect(work.author, '正しい作者');
      expect(work.manualMeta, isTrue);

      await store.resetWorkMeta(id);

      work = (await store.loadWorks()).single;
      expect(work.title, '題');
      expect(work.author, '山田');
      expect(work.manualMeta, isFalse);
    });

    test('作者欄を空にすると作者不明になる', () async {
      final path = writeSource('山田_題.txt', utf8.encode('本文'));
      await store.importFiles([path]);
      final id = (await store.loadWorks()).single.id;

      await store.editWorkMeta(id, title: '題', author: '  ');

      expect((await store.loadWorks()).single.author, isNull);
    });
  });
}
