import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/covers/cover_batch.dart';
import 'package:novelty/covers/cover_paste.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 1×1 の PNG。
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
  '+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

/// 1×1 の BMP（Windows で「画像をコピー」したときの形）。
final Uint8List _bmp = Uint8List.fromList([
  ...[0x42, 0x4D, 58, 0, 0, 0, 0, 0, 0, 0, 54, 0, 0, 0],
  ...[40, 0, 0, 0, 1, 0, 0, 0, 1, 0, 0, 0, 1, 0, 24, 0],
  ...List.filled(24, 0),
  ...[10, 20, 30, 0],
]);

void main() {
  const channel = MethodChannel('novelty/clipboard');
  late Directory dir;
  Object? copied;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    copied = null;
    dir = Directory.systemTemp.createTempSync('covers');
    final original = CustomCovers.directoryOf;
    CustomCovers.directoryOf = () async => dir;
    final messenger =
        TestWidgetsFlutterBinding.ensureInitialized()
            .defaultBinaryMessenger
          ..setMockMethodCallHandler(channel, (_) async => copied);
    addTearDown(() {
      messenger.setMockMethodCallHandler(channel, null);
      CustomCovers.directoryOf = original;
      CustomCovers.files.value = const {};
      dir.deleteSync(recursive: true);
    });
  });

  test('絵のファイルをコピーしたときも読む', () async {
    final file = File('${dir.path}/絵.png')..writeAsBytesSync(_png);
    copied = file.path;
    expect(await copiedImage(), _png);
    copied = null;
    expect(await copiedImage(), isNull);
  });

  testWidgets('貼るたびに次の検索を開き、同じ絵は次の本に付けない', (tester) async {
    final opened = <String?>[];
    CoverRun? run;
    CoverJob job(String key) => CoverJob(
      query: (title: '本$key', author: null),
      coverKeys: [key],
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => run = await showCoverPasteDialog(
              context,
              [job('a'), job('b'), job('c'), job('d')],
              open: (uri) async {
                opened.add(uri.queryParameters['q']);
                return true;
              },
            ),
            child: const Text('開く'),
          ),
        ),
      ),
    );
    Future<void> settle() async {
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 50));
      }
    }

    // 絵の変換にかかる時間は機械の混み具合で変わるので、出るまで待つ
    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 50 && finder.evaluate().isEmpty; i++) {
        await settle();
      }
      expect(finder, findsOneWidget);
    }

    Future<void> paste() async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyV);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await settle();
    }

    await tester.tap(find.text('開く'));
    await settle();
    expect(opened, ['本a 表紙']);

    // 何もコピーしていない
    await paste();
    expect(find.text('1 / 4'), findsOneWidget);
    await waitFor(find.textContaining('コピーされた絵がありません'));

    copied = _png;
    await paste();
    await waitFor(find.text('2 / 4'));
    expect(CustomCovers.of('a'), isNotNull);

    // 前の絵のまま、うっかりもう一度
    await paste();
    expect(find.text('2 / 4'), findsOneWidget);
    await waitFor(find.textContaining('さっきの本に貼った絵'));
    expect(CustomCovers.of('b'), isNull);

    copied = Uint8List.fromList([1, 2, 3]);
    await paste();
    await waitFor(find.textContaining('絵として開けませんでした'));

    copied = _bmp;
    await paste();
    await waitFor(find.text('3 / 4'));
    expect(CustomCovers.of('b'), isNotNull);

    await tester.tap(find.text('とばす'));
    await settle();
    await waitFor(find.text('4 / 4'));
    expect(await CoverBatch.skipped(), {'c'});
    expect(opened, ['本a 表紙', '本b 表紙', '本c 表紙', '本d 表紙']);

    await tester.tap(find.text('終わる'));
    await settle();
    expect(run!.saved.map((j) => j.query.title), ['本a', '本b']);
    expect(run!.failed, isEmpty);
    expect(run!.skipped, 1);
    expect(run!.left, 1);
  });
}
