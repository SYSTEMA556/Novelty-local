import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/widgets/book_cover.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// [width]×[height] の無地の PNG。
Future<Uint8List> _png(int width, int height) async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawColor(Colors.teal, BlendMode.src);
  final image = await recorder.endRecording().toImage(width, height);
  final data = await image.toByteData(format: ui.ImageByteFormat.png);
  return data!.buffer.asUint8List();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('covers');
    final original = CustomCovers.directoryOf;
    CustomCovers.directoryOf = () async => dir;
    await CustomCovers.load();
    addTearDown(() {
      CustomCovers.directoryOf = original;
      CustomCovers.files.value = const {};
      dir.deleteSync(recursive: true);
    });
  });

  test('保存した絵は、起動し直しても同じ本に付いている', () async {
    await CustomCovers.save('local:a', await _png(20, 30));
    CustomCovers.files.value = const {};

    await CustomCovers.load();

    expect(CustomCovers.of('local:a')?.existsSync(), isTrue);
    expect(CustomCovers.of('local:b'), isNull);
    expect(CustomCovers.of(null), isNull);
  });

  test('変えると前の絵は消え、戻すと何も残らない', () async {
    await CustomCovers.save('local:a', await _png(20, 30));
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await CustomCovers.save('local:a', await _png(30, 40));
    expect(dir.listSync(), hasLength(1));

    await CustomCovers.remove('local:a');
    expect(CustomCovers.of('local:a'), isNull);
    expect(dir.listSync(), isEmpty);
  });

  test('絵でないものは断り、今の表紙はそのまま', () async {
    await CustomCovers.save('local:a', await _png(20, 30));
    final before = CustomCovers.of('local:a')!.path;

    await expectLater(
      CustomCovers.save('local:a', Uint8List.fromList([1, 2, 3])),
      throwsFormatException,
    );
    expect(CustomCovers.of('local:a')!.path, before);
  });

  test('探しに行った本を覚え、済んだら忘れる', () async {
    expect(await CustomCovers.searching(), isNull);
    await CustomCovers.startSearch(
      const CoverTarget(coverKey: 'local:a', title: 'こころ'),
    );
    final target = await CustomCovers.searching();
    expect(target?.coverKey, 'local:a');
    expect(target?.title, 'こころ');

    await CustomCovers.finishSearch();
    expect(await CustomCovers.searching(), isNull);
  });

  test('探すページには題名と作者を入れる', () {
    final uri = CustomCovers.searchUri('こころ', author: '夏目漱石');
    expect(uri.host, 'www.google.com');
    expect(uri.queryParameters['q'], 'こころ 夏目漱石 表紙');
  });

  testWidgets('選んだ絵があれば絵を、無ければ描いた表紙を出す', (tester) async {
    Future<void> show(String? key) => tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 120,
            child: BookCover(
              title: 'こころ',
              colorSeed: 'x',
              coverKey: key,
              onTap: () {},
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(
      () async => CustomCovers.save('local:a', await _png(20, 30)),
    );

    await show('local:b');
    expect(find.byType(Image), findsNothing);

    await show('local:a');
    expect(find.byType(Image), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
