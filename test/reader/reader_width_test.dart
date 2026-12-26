import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/reader/reader_navigation.dart';
import 'package:novelty/reader/reader_width.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:novelty/widgets/novel_content.dart';
import 'package:tategaki/tategaki.dart';

void main() {
  const base = AppSettings(
    themeMode: ThemeMode.system,
    fontSize: 16,
    lineHeight: 1.5,
    isVertical: false,
    isIncognito: false,
    isPageFlip: false,
    isRubyEnabled: true,
  );
  final contents = <NovelContentElement>[
    PlainText('春の図書室に、柔らかい光が差し込んでいた。'),
  ];

  test('幅の割合は30〜100％、狭い窓では最低限の幅を確保する', () {
    expect(readerBodyWidth(1200, 65), 780);
    expect(readerBodyWidth(1200, 0), 360);
    expect(readerBodyWidth(1200, 200), 1200);
    expect(readerBodyWidth(400, 30), 240);
    expect(readerBodyWidth(200, 30), 200);
  });

  for (final (vertical, paged) in const [
    (false, false),
    (true, false),
    (true, true),
  ]) {
    testWidgets('Windowsの本文幅を中央に揃える ($vertical, $paged)', (
      tester,
    ) async {
      tester.view
        ..devicePixelRatio = 1
        ..physicalSize = const Size(1200, 800);
      addTearDown(tester.view.reset);
      var menuTaps = 0;

      Future<void> show(int width, TargetPlatform platform) =>
          tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(platform: platform),
              home: Scaffold(
                body: NovelContentBody(
                  workId: 'test',
                  episode: 1,
                  settings: AsyncData(
                    base.copyWith(
                      isVertical: vertical,
                      isPageFlip: paged,
                      readerWidthPercent: width,
                    ),
                  ),
                  content: AsyncData(contents),
                  onMenuTap: () => menuTaps++,
                ),
              ),
            ),
          );

      await show(65, TargetPlatform.windows);
      await tester.pumpAndSettle();
      final viewport = find.byKey(const ValueKey('reader-width-viewport'));
      expect(tester.getRect(viewport), const Rect.fromLTWH(210, 0, 780, 800));
      if (paged) {
        expect(
          tester
              .widget<TategakiTextPaged>(find.byType(TategakiTextPaged))
              .width,
          780,
        );
      } else if (vertical) {
        expect(tester.getRect(find.byType(TategakiText)).width, 748);
      } else {
        expect(tester.getSize(find.byType(SingleChildScrollView)).width, 780);
      }

      // 本文外のタップでも操作バーは従来通り開ける。
      await tester.tapAt(const Offset(100, 300));
      await tester.pump();
      expect(menuTaps, 1);

      await show(100, TargetPlatform.windows);
      await tester.pumpAndSettle();
      expect(tester.getSize(viewport).width, 1200);

      await show(30, TargetPlatform.android);
      await tester.pumpAndSettle();
      expect(viewport, findsNothing);
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('横書きの幅変更後もおおよその読書位置を保つ', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1200, 600);
    addTearDown(tester.view.reset);
    final navigation = ReaderNavigation();
    addTearDown(navigation.dispose);
    final longContents = <NovelContentElement>[
      PlainText(List.filled(500, '春の図書室で本を読む。').join()),
    ];
    Future<void> show(int width) => tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.windows),
        home: Scaffold(
          body: NovelContentBody(
            workId: 'horizontal',
            episode: 1,
            settings: AsyncData(base.copyWith(readerWidthPercent: width)),
            content: AsyncData(longContents),
            navigation: navigation,
          ),
        ),
      ),
    );
    await show(100);
    await tester.pumpAndSettle();
    expect(
      navigation.horizontalController.position.maxScrollExtent,
      greaterThan(0),
    );
    navigation.seek(0.6, isVertical: false);
    await tester.pump();
    await show(40);
    await tester.pumpAndSettle();
    expect(navigation.progress.value, closeTo(0.6, 0.02));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('ページめくり中の幅変更で先頭に戻らない', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1200, 600);
    addTearDown(tester.view.reset);
    final navigation = ReaderNavigation();
    addTearDown(navigation.dispose);
    final longContents = <NovelContentElement>[
      PlainText(List.filled(180, '春の図書室で新しい本を読んでいた。').join()),
    ];

    Future<void> show(int width) => tester.pumpWidget(
      MaterialApp(
        theme: ThemeData(platform: TargetPlatform.windows),
        home: Scaffold(
          body: NovelContentBody(
            workId: 'long',
            episode: 1,
            settings: AsyncData(
              base.copyWith(
                isVertical: true,
                isPageFlip: true,
                readerWidthPercent: width,
              ),
            ),
            content: AsyncData(longContents),
            navigation: navigation,
          ),
        ),
      ),
    );
    await show(100);
    await tester.pumpAndSettle();
    final oldCount = navigation.pageCount.value;
    expect(oldCount, greaterThan(1));
    navigation.jumpToPage(1);
    await tester.pumpAndSettle();
    await show(30);
    await tester.pumpAndSettle();
    expect(navigation.pageCount.value, greaterThan(oldCount));
    expect(navigation.currentPage.value, greaterThan(1));
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
