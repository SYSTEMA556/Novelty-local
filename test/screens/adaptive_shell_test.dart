import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/koneri_guide/koneri_guide.dart';
import 'package:novelty/screens/scaffold_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets('画面幅を変えても本棚の状態と選択操作を保つ', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(393, 852);
    addTearDown(tester.view.reset);
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: ShoonAdaptiveShell(
          selectedIndex: 0,
          onSelected: (index) => selected = index,
          child: const Scaffold(body: TextField()),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), '検索中の本');
    FocusManager.instance.primaryFocus?.unfocus();
    expect(find.byType(BottomNavigationBar), findsOneWidget);

    tester.view.physicalSize = const Size(1280, 800);
    await tester.pumpAndSettle();
    expect(find.byType(BottomNavigationBar), findsNothing);
    expect(find.byKey(const ValueKey('shoon-sidebar')), findsOneWidget);
    expect(find.text('検索中の本'), findsOneWidget);
    await tester.tap(find.text('履歴'));
    expect(selected, 2);

    tester.view.physicalSize = const Size(393, 852);
    await tester.pumpAndSettle();
    expect(find.byType(BottomNavigationBar), findsOneWidget);
    expect(find.text('検索中の本'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('初回案内は広い画面から狭い画面に変えても実際の項目を照らす', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1280, 800);
    addTearDown(tester.view.reset);
    var selected = 0;
    await tester.pumpWidget(
      MaterialApp(
        builder: (_, child) => KoneriGuideHost(child: child!),
        home: ShoonAdaptiveShell(
          selectedIndex: 0,
          onSelected: (index) => selected = index,
          child: const Text('本棚'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final spot = find.byKey(const ValueKey('guide-spot'));
    expect(spot, findsOneWidget);
    expect(
      tester.getRect(spot).contains(tester.getCenter(find.text('見つける'))),
      isTrue,
    );
    tester.view.physicalSize = const Size(393, 852);
    await tester.pumpAndSettle();
    expect(
      tester.getRect(spot).contains(tester.getCenter(find.text('見つける'))),
      isTrue,
    );
    await tester.tap(find.text('次へ'));
    await tester.pumpAndSettle();
    expect(selected, 1);
    expect(tester.takeException(), isNull);
  });
}
