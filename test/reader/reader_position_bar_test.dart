import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/reader/reader_navigation.dart';
import 'package:novelty/reader/reader_position_bar.dart';

void main() {
  testWidgets('本文を押さずに操作バーを開閉できる', (tester) async {
    final navigation = ReaderNavigation();
    addTearDown(navigation.dispose);
    var visible = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ReaderPositionBar(
              navigation: navigation,
              isVertical: true,
              isPageFlip: false,
              controlsVisible: visible,
              onToggleControls: () => setState(() => visible = !visible),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.byTooltip('読書の操作を表示'));
    await tester.pump();
    expect(visible, isTrue);
    await tester.tap(find.byTooltip('読書の操作を隠す'));
    await tester.pump();
    expect(visible, isFalse);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('狭い画面と文字拡大でも位置と操作のボタンを表示する', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 480)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final navigation = ReaderNavigation()..progress.value = 0.42;
    addTearDown(navigation.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 480),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: ReaderPositionBar(
              navigation: navigation,
              isVertical: false,
              isPageFlip: false,
              onToggleControls: () {},
            ),
          ),
        ),
      ),
    );
    expect(find.text('42%'), findsOneWidget);
    expect(find.byTooltip('読書の操作を表示'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
