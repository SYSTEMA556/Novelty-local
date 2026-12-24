import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/screens/about_page.dart';

void main() {
  testWidgets('アプリ情報に書音コネリの名称と新アイコンが表示される', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AboutPage()));
    await tester.pumpAndSettle();

    expect(find.text('書音コネリ'), findsOneWidget);
    expect(find.text('Shoon Koneri'), findsOneWidget);

    final icon = tester.widget<Image>(find.byType(Image).first);
    expect(icon.image, const AssetImage('assets/app_icon/shoon.png'));
  });
}
