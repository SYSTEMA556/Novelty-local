import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/app_version.dart';

void main() {
  test('画面に出す版は、pubspec.yaml と同じ', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    final version = RegExp(
      r'^version:\s*([0-9.]+)\+',
      multiLine: true,
    ).firstMatch(pubspec)!.group(1);
    expect(appVersion, version);
  });
}
