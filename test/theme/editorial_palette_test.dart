import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/theme/novelty_design.dart';

double _contrast(Color a, Color b) {
  final first = a.computeLuminance();
  final second = b.computeLuminance();
  return first >= second
      ? (first + 0.05) / (second + 0.05)
      : (second + 0.05) / (first + 0.05);
}

void main() {
  test('明暗のテーマと表紙は文字のコントラストを保つ', () {
    for (final brightness in Brightness.values) {
      final scheme = noveltyEditorialScheme(brightness);
      expect(_contrast(scheme.onSurface, scheme.surface), greaterThan(4.5));
      expect(
        _contrast(scheme.onSurfaceVariant, scheme.surface),
        greaterThan(4.5),
      );
      expect(_contrast(scheme.onPrimary, scheme.primary), greaterThan(4.5));
      for (final accent in NoveltyBookPalette.accents) {
        for (final title in [
          'こころ', '吾輩は猫である', '草枕',
          for (var i = 0; i < 128; i++) '装丁試験$i',
        ]) {
          final paper = NoveltyBookPalette.paper(
            accent,
            brightness,
            title: title,
            cloth: NoveltyBookPalette.isCloth(title),
          );
          expect(
            _contrast(
              NoveltyBookPalette.ink(
                accent,
                brightness,
                cloth: NoveltyBookPalette.isCloth(title),
              ),
              paper,
            ),
            greaterThan(4.5),
          );
        }
      }
    }
  });

  test('装丁には布と紙、8種類の図案がある', () {
    final titles = [for (var i = 0; i < 128; i++) '装丁試験$i'];
    expect(titles.any(NoveltyBookPalette.isCloth), isTrue);
    expect(titles.any((title) => !NoveltyBookPalette.isCloth(title)), isTrue);
    expect(titles.map(NoveltyBookPalette.motif).toSet(), hasLength(8));
    final accent = NoveltyBookPalette.accent('作者');
    for (final title in titles.where(NoveltyBookPalette.isCloth)) {
      expect(
        NoveltyBookPalette.paper(
          accent, Brightness.light, title: title, cloth: true,
        ),
        NoveltyBookPalette.paper(
          accent, Brightness.dark, title: title, cloth: true,
        ),
      );
    }
  });

  test('装丁は作品ごとに変わり、同じ作品は毎回同じ', () {
    const author = '夏目漱石';
    final accent = NoveltyBookPalette.accent(author);
    final a = NoveltyBookPalette.paper(
      accent,
      Brightness.light,
      title: 'こころ',
    );
    final b = NoveltyBookPalette.paper(
      accent,
      Brightness.light,
      title: '吾輩は猫である',
    );
    expect(a, isNot(b));
    expect(
      a,
      NoveltyBookPalette.paper(accent, Brightness.light, title: 'こころ'),
    );
    expect(NoveltyBookPalette.motif('こころ'), inInclusiveRange(0, 7));
    expect(
      NoveltyBookPalette.motif('こころ'),
      NoveltyBookPalette.motif('こころ'),
    );
  });
}
