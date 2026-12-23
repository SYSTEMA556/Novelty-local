import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/utils/request_pacer.dart';

void main() {
  test('最初は待たず、2回目からは間隔をあける', () async {
    final pacer = RequestPacer(const Duration(milliseconds: 80));
    final watch = Stopwatch()..start();
    await pacer.wait();
    expect(watch.elapsedMilliseconds, lessThan(60));
    await pacer.wait();
    await pacer.wait();
    expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(150));
  });

  test('前の通信から間隔より長くたっていれば待たない', () async {
    final pacer = RequestPacer(const Duration(milliseconds: 30));
    await pacer.wait();
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final watch = Stopwatch()..start();
    await pacer.wait();
    expect(watch.elapsedMilliseconds, lessThan(25));
  });
}
