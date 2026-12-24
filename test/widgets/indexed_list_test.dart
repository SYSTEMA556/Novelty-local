import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/widgets/edge_scrollbar.dart';
import 'package:novelty/widgets/indexed_list.dart';

void main() {
  Widget app({required int count, required bool showIndex}) => MaterialApp(
    home: Scaffold(
      body: IndexedList(
        header: const SizedBox(height: 300, child: Text('見出し')),
        itemCount: count,
        showIndex: showIndex,
        labelOf: (i) => i < count / 2 ? 'あ' : 'か',
        itemBuilder: (_, i) => SizedBox(height: 60, child: Text('本$i')),
      ),
    ),
  );
  final thumb = find.descendant(
    of: find.byType(PositionedListBar),
    matching: find.byType(GestureDetector),
  );

  testWidgets('文字の無い並び順でもバーが出て、つまむと端まで動く', (tester) async {
    await tester.pumpWidget(app(count: 20000, showIndex: false));
    await tester.pumpAndSettle();
    expect(find.text('あ'), findsNothing);
    expect(thumb, findsOneWidget);
    expect(tester.getTopLeft(thumb).dy, 0);

    await tester.drag(thumb, const Offset(0, 272));
    await tester.pumpAndSettle();
    expect(find.text('見出し'), findsNothing);
    final middle = tester.getCenter(thumb).dy;
    expect(middle, closeTo(300, 40));

    await tester.drag(thumb, const Offset(0, 600));
    await tester.pumpAndSettle();
    expect(find.text('本19999'), findsOneWidget);
    expect(tester.getBottomLeft(thumb).dy, closeTo(600, 2));

    await tester.drag(thumb, const Offset(0, -700));
    await tester.pumpAndSettle();
    expect(find.text('見出し'), findsOneWidget);
  });

  testWidgets('よみがな順では、バーの代わりに文字の索引を出す', (tester) async {
    await tester.pumpWidget(app(count: 100, showIndex: true));
    await tester.pumpAndSettle();
    expect(find.text('か'), findsOneWidget);
    expect(find.byType(PositionedListBar), findsNothing);
  });

  testWidgets('全部見えているときは、バーを出さない', (tester) async {
    await tester.pumpWidget(app(count: 3, showIndex: false));
    await tester.pumpAndSettle();
    expect(thumb, findsNothing);
  });
}
