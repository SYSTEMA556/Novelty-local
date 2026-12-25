import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/koneri_secrets/koneri_sync.dart';

void main() {
  testWidgets('起動から5秒待って一度だけ読み込む。破棄後は同期しない', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      ProviderScope(
        child: KoneriSyncHost(
          loadCache: () async {
            calls++;
            await Future<void>.delayed(const Duration(seconds: 1));
          },
          child: const SizedBox(),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 4999));
    expect(calls, 0);
    await tester.pump(const Duration(milliseconds: 1));
    expect(calls, 1);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 2));
    expect(calls, 1);
    expect(tester.takeException(), isNull);
  });
}
