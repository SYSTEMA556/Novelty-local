import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/covers/custom_covers.dart';
import 'package:novelty/theme/novelty_design.dart';
import 'package:novelty/widgets/book_cover.dart';

void main() {
  testWidgets('細い表紙・長い題名・拡大文字でも表示できる', (tester) async {
    const title = 'とても長い作品名を持つ本のための装丁試験・第一巻';
    for (final brightness in Brightness.values) {
      for (final size in [42.0, 90.0, 150.0, 230.0]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: noveltyTheme(noveltyEditorialScheme(brightness)),
            home: MediaQuery(
              data: const MediaQueryData(textScaler: TextScaler.linear(2)),
              child: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: size,
                    height: size / bookCoverAspectRatio,
                    child: BookCover(
                      title: title,
                      author: '長い名前の著者です',
                      colorSeed: 'author',
                      progress: 0.35,
                      rating: 5,
                      status: '読みかけ 35%',
                      details: '120万字・20時間',
                      rank: 12,
                      onTap: () {},
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        expect(tester.takeException(), isNull);
        expect(find.byType(BookCover), findsOneWidget);
      }
    }
  });

  testWidgets('8種類の装丁を明暗・コンパクト表示で描ける', (tester) async {
    final titles = <int, String>{};
    for (var i = 0; i < 64; i++) {
      final title = '装丁試験$i';
      titles.putIfAbsent(NoveltyBookPalette.motif(title), () => title);
    }
    expect(titles, hasLength(8));
    for (final brightness in Brightness.values) {
      for (final size in [48.0, 135.0]) {
        for (final title in titles.values) {
          await tester.pumpWidget(
            MaterialApp(
              theme: noveltyTheme(noveltyEditorialScheme(brightness)),
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: size,
                    child: BookCover(
                      title: title,
                      author: '作者',
                      colorSeed: 'author',
                      dense: size < 64,
                      onTap: () {},
                    ),
                  ),
                ),
              ),
            ),
          );
          expect(tester.takeException(), isNull);
        }
      }
    }
  });

  testWidgets('狭い表紙でもタップと長押しを保つ', (tester) async {
    var taps = 0;
    var longPresses = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 64,
              child: BookCover(
                title: 'こころ',
                colorSeed: '夏目漱石',
                onTap: () => taps++,
                onLongPress: () => longPresses++,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byType(BookCover));
    await tester.longPress(find.byType(BookCover));
    expect(taps, 1);
    expect(longPresses, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('絵の表紙を付けた本だけ、帯に題名を出す', (tester) async {
    final dir = Directory.systemTemp.createTempSync('covers');
    final original = CustomCovers.directoryOf;
    CustomCovers.directoryOf = () async => dir;
    addTearDown(() {
      CustomCovers.directoryOf = original;
      CustomCovers.files.value = const {};
      dir.deleteSync(recursive: true);
    });
    Widget cover(double width) => MaterialApp(
      home: Center(
        child: SizedBox(
          width: width,
          child: BookCover(
            title: '家族八景',
            colorSeed: 'x',
            coverKey: 'local:a',
            status: '読みかけ 0%',
            rating: 5,
            details: '13.0万字・約4.3時間',
            onTap: () {},
          ),
        ),
      ),
    );

    await tester.pumpWidget(cover(150));
    expect(find.text('家族八景'), findsNothing);

    await tester.runAsync(
      () async => CustomCovers.save(
        'local:a',
        await File('assets/app_icon/shoon.png').readAsBytes(),
      ),
    );
    await tester.pump();
    expect(find.text('家族八景'), findsOneWidget);

    // 小さく並べるときは、これまでどおり絵だけ
    await tester.pumpWidget(cover(60));
    expect(find.text('家族八景'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}
