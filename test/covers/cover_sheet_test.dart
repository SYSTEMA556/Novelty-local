import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/covers/cover_picker.dart';
import 'package:novelty/covers/cover_sheet.dart';
import 'package:novelty/covers/custom_covers.dart';

/// 1×1 の PNG。
final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk'
  '+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  late Directory dir;
  const channel = MethodChannel('novelty/share');

  setUp(() {
    dir = Directory.systemTemp.createTempSync('covers');
    final original = CustomCovers.directoryOf;
    CustomCovers.directoryOf = () async => dir;
    addTearDown(() {
      CustomCovers.directoryOf = original;
      CustomCovers.files.value = const {};
      dir.deleteSync(recursive: true);
    });
  });

  test('検索のページには、題名と作者を入れる', () {
    final uri = coverPickerUri('こころ', author: '夏目漱石');
    expect(uri.host, 'www.bing.com');
    expect(uri.queryParameters['q'], 'こころ 夏目漱石 表紙');
  });

  testWidgets('画像検索で絵を選ぶと、そのまま表紙になる', (tester) async {
    final picked = File('${dir.path}/picked')..writeAsBytesSync(_png);
    final asked = <Object?>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      asked.add(call.method);
      return {
        'outcomes': [
          {'index': 0, 'path': picked.path},
        ],
      };
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showCoverSheet(
                context,
                coverKey: 'local:a',
                title: 'こころ',
                colorSeed: 'x',
              ),
              child: const Text('開く'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('開く'));
    await tester.pumpAndSettle();
    expect(find.text('元の表紙に戻す'), findsNothing);

    await tester.runAsync(() async {
      await tester.tap(find.text('ネットで探す'));
      for (var i = 0; i < 100 && CustomCovers.of('local:a') == null; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
    });
    await tester.pump();

    expect(asked, ['pickCovers']);
    expect(CustomCovers.of('local:a'), isNotNull);
    expect(picked.existsSync(), isFalse);
    expect(find.text('元の表紙に戻す'), findsOneWidget);
  });
}
