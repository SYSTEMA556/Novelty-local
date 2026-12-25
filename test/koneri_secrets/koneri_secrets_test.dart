import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/koneri_secrets/koneri_csv.dart';
import 'package:novelty/koneri_secrets/koneri_secrets.dart';
import 'package:novelty/koneri_secrets/koneri_sync.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Server implements HttpClientAdapter {
  List<int> body = utf8.encode('ヒミツ\n新しい嘘らしい\n');
  int status = 200;
  int calls = 0;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    calls++;
    return ResponseBody.fromBytes(body, status);
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory dir;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    dir = Directory.systemTemp.createTempSync('koneri');
    final original = KoneriSecrets.fileOf;
    KoneriSecrets.fileOf = () async => File('${dir.path}/koneri/secrets.json');
    KoneriSecrets.reset();
    addTearDown(() {
      KoneriSecrets.fileOf = original;
      KoneriSecrets.random = math.Random();
      KoneriSecrets.reset();
      dir.deleteSync(recursive: true);
    });
  });

  group('抽選', () {
    test('同じ文は続かず、文と表情はどれも出る', () {
      KoneriSecrets.random = math.Random(1);
      final texts = <String>{};
      final faces = <KoneriExpression>{};
      String? last;
      for (var i = 0; i < 1000; i++) {
        final pick = KoneriSecrets.pick();
        expect(pick.text, isNot(last));
        expect(KoneriSecrets.texts[pick.number - 1], pick.text);
        texts.add(last = pick.text);
        faces.add(pick.expression);
      }
      expect(texts, KoneriSecrets.builtIn.toSet());
      expect(faces, KoneriExpression.values.toSet());
    });

    test('1件だけなら、それを出す', () async {
      await KoneriSecrets.replace(['ひとつだけ']);
      expect(KoneriSecrets.pick().text, 'ひとつだけ');
      expect(KoneriSecrets.pick().text, 'ひとつだけ');
    });

    test('手動のヒミツだけ200回に1回レア演出になる', () async {
      var rare = 0;
      for (var i = 0; i < 200; i++) {
        final pick = KoneriSecrets.pickForDialog(draw: (_) => i);
        if (pick.isRare) rare++;
        if (i == 0) {
          expect(pick.text, '何ですか、その顔は。私だって着替えくらいしますよ。');
          final data = await rootBundle.load(KoneriPick.rareAsset);
          expect(data.lengthInBytes, greaterThan(1000));
        }
      }
      expect(rare, 1);
      expect(KoneriSecrets.pick().isRare, isFalse);
    });

    test('番号は50まで丸数字、その後は普通の数字', () {
      String label(int n) => KoneriPick(
        number: n,
        text: '',
        expression: KoneriExpression.normal,
      ).numberLabel;
      expect([1, 20, 21, 35, 36, 50, 51].map(label), [
        '①',
        '⑳',
        '㉑',
        '㉟',
        '㊱',
        '㊿',
        '51',
      ]);
    });

    test('10種類の絵がすべて入っている', () async {
      for (final face in KoneriExpression.values) {
        final data = await rootBundle.load(face.asset);
        expect(data.lengthInBytes, greaterThan(1000));
      }
    });
  });

  group('CSV', () {
    test('引用符・カンマ・改行・BOM・空の行を扱う', () {
      expect(
        parseKoneriCsv(
          '\uFEFFヒミツ,メモ\r\n'
          '"「はい, いいえ」と""言う""らしい",x\r\n'
          '\r\n'
          '"2行の\n嘘らしい"\r\n'
          ' ,空白だけ\r\n'
          '<b>太字</b>らしい',
        ),
        ['「はい, いいえ」と"言う"らしい', '2行の\n嘘らしい', '<b>太字</b>らしい'],
      );
    });

    test('見出しが違う・空・壊れているものは受け付けない', () {
      for (final bad in [
        '',
        'ヒミツ\n',
        'ヒミツ\n\n  \n',
        '<!DOCTYPE html><html>ログイン</html>',
        'ヒミツ\n"閉じていない',
      ]) {
        expect(() => parseKoneriCsv(bad), throwsFormatException, reason: bad);
      }
    });

    test('多すぎる件数と、長すぎる文は落とす', () {
      final texts = parseKoneriCsv(
        ['ヒミツ', 'あ' * 501, for (var i = 0; i < 1200; i++) '嘘$i'].join('\n'),
      );
      expect(texts, hasLength(koneriMaxSecrets));
      expect(texts.first, '嘘0');
    });
  });

  group('同期', () {
    late _Server server;
    late DateTime now;
    late KoneriSync sync;

    setUp(() {
      server = _Server();
      now = DateTime(2026, 12, 24, 12);
      sync = KoneriSync(
        url: 'https://example.com/pub?output=csv',
        dio: Dio()..httpClientAdapter = server,
        now: () => now,
      );
    });

    test('新しい文を受け取り、6時間たつまで取りに行かない', () async {
      expect(await sync.syncIfDue(), isTrue);
      expect(KoneriSecrets.texts, ['新しい嘘らしい']);
      now = now.add(const Duration(hours: 5));
      expect(await sync.syncIfDue(), isFalse);
      expect(server.calls, 1);
      now = now.add(const Duration(hours: 1));
      expect(await sync.syncIfDue(), isTrue);
      expect(server.calls, 2);

      // 次に起動したときも使える
      KoneriSecrets.reset();
      await KoneriSecrets.load();
      expect(KoneriSecrets.texts, ['新しい嘘らしい']);
    });

    test('同時に呼んでも、取りに行くのは1本', () async {
      await Future.wait([sync.syncIfDue(), sync.syncIfDue()]);
      expect(server.calls, 1);
    });

    test('失敗したら前の一覧を保ち、間をあけて試す', () async {
      await sync.syncIfDue();
      now = now.add(const Duration(hours: 7));
      for (final (status, body) in [
        (500, 'ヒミツ\n別の嘘'),
        (200, '<html>ログインしてください</html>'),
        (200, 'ヒミツ\n'),
        (200, 'ヒミツ\n${'あ' * (400 * 1024)}'),
      ]) {
        server
          ..status = status
          ..body = utf8.encode(body);
        final calls = server.calls;
        expect(await sync.syncIfDue(), isFalse);
        expect(server.calls, calls + 1);
        expect(KoneriSecrets.texts, ['新しい嘘らしい']);
        // すぐには繰り返さない
        expect(await sync.syncIfDue(), isFalse);
        expect(server.calls, calls + 1);
        now = now.add(const Duration(hours: 6));
      }
    });

    test('場所が決まっていなければ何もしない', () async {
      final none = KoneriSync(url: '', dio: Dio()..httpClientAdapter = server);
      expect(await none.syncIfDue(), isFalse);
      expect(server.calls, 0);
    });
  });

  test('保存した一覧が壊れていても、最初の分で動く', () async {
    final file = await KoneriSecrets.fileOf();
    file
      ..createSync(recursive: true)
      ..writeAsStringSync('[1, 2');
    await KoneriSecrets.load();
    expect(KoneriSecrets.texts, KoneriSecrets.builtIn);
  });

  test('読み取り専用の公開 URL だけを使う', () {
    final url = Uri.parse(koneriSecretsUrl);
    expect(url.scheme, 'https');
    expect(url.path, startsWith('/spreadsheets/d/e/'));
    expect(url.path, endsWith('/pub'));
    expect(url.queryParameters['output'], 'csv');
  });

  test('最初の分は、引き継ぎの表と同じ', () {
    expect(
      parseKoneriCsv(
        File('docs/collab/koneri-secrets/secrets.tsv').readAsStringSync(),
      ),
      KoneriSecrets.builtIn,
    );
  });
}

