import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/ui/listening_sheet.dart';
import 'package:novelty/read_aloud/ui/read_aloud_bar.dart';
import 'package:novelty/read_aloud/voice_cast.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 読み上げを手動で進めるテスト用エンジン。
class FakeEngine implements SpeechEngine, PrefetchControl {
  int cancelled = 0;

  @override
  void cancelPrefetch() {
    cancelled++;
  }

  final spoken = <String>[];
  Completer<void>? _current;
  int stopCount = 0;

  /// 今読んでいる文を読み終えたことにする。
  Future<void> finish() async {
    _current?.complete();
    _current = null;
    await pumpEventQueue();
  }

  final applied = <(SpeechProsody, String?)>[];

  @override
  Future<void> apply(
    SpeechProsody prosody, {
    String? voice,
    SpeechDirection? direction,
  }) async {
    applied.add((prosody, voice));
  }

  final prefetched = <String>[];

  @override
  Future<void> prefetch(
    String text,
    SpeechProsody prosody, {
    String? voice,
    SpeechDirection? direction,
    int ahead = 1,
  }) async {
    prefetched.add(text);
  }

  @override
  Future<void> speak(String text) {
    spoken.add(text);
    _current = Completer<void>();
    return _current!.future;
  }

  @override
  Future<void> stop() async {
    stopCount++;
    // 実エンジンと同じく、止めると読み上げ中の speak も終わる
    _current?.complete();
    _current = null;
  }

  @override
  Future<void> dispose() async {}
}

void main() {
  late FakeEngine engine;
  late List<int> reported;
  late ReadAloudController controller;

  setUp(() {
    engine = FakeEngine();
    reported = [];
    controller = ReadAloudController(
      document: SpeechDocument.fromElements([
        PlainText('一文目。二文目。三文目。'),
      ]),
      engine: engine,
      onPositionChanged: (s) => reported.add(s.start),
    );
  });

  tearDown(() => controller.dispose());

  test('異なる長さの文でも本文の文字位置に応じて進捗を計算する', () {
    final document = SpeechDocument.fromElements([
      PlainText('短い。長い文章が何行にも続くのです。最後。'),
    ]);
    final progress = listeningProgress(document, 1, 1);
    expect(
      progress.fraction,
      closeTo(document.segments[1].start / document.length, 0.00001),
    );
    expect(progress.fraction, lessThan(0.5));
    expect(listeningProgress(document, 0, 1).fraction, 0);
    expect(
      listeningProgress(
        SpeechDocument.fromElements(const []),
        0,
        1,
      ).remainingMinutes,
      0,
    );
  });

  test('指定した文から順に最後まで読み、最後で停止する', () async {
    unawaited(controller.playFrom(1));
    await pumpEventQueue();
    expect(controller.status, ReadAloudStatus.playing);
    expect(engine.spoken, ['二文目。']);

    await engine.finish();
    expect(engine.spoken, ['二文目。', '三文目。']);
    expect(controller.index, 2);

    await engine.finish();
    expect(controller.status, ReadAloudStatus.stopped);
    expect(reported, [4, 8]);
  });

  test('一時停止して再開すると同じ文の頭から読む', () async {
    unawaited(controller.playFrom(0));
    await pumpEventQueue();
    await engine.finish();
    expect(controller.index, 1);

    await controller.pause();
    expect(controller.status, ReadAloudStatus.paused);
    // 止めたことで終わった speak の後に、次の文へ進んではいけない
    await pumpEventQueue();
    expect(controller.index, 1);

    unawaited(controller.resume());
    await pumpEventQueue();
    expect(engine.spoken.last, '二文目。');
    expect(controller.status, ReadAloudStatus.playing);
  });

  test('読み上げ中に次の文へ飛ばせる', () async {
    unawaited(controller.playFrom(0));
    await pumpEventQueue();

    unawaited(controller.next());
    await pumpEventQueue();

    expect(controller.index, 1);
    expect(engine.spoken.last, '二文目。');
  });

  test('停止中の前後移動は位置だけ動かす', () async {
    await controller.next();
    await controller.next();
    await controller.next();
    expect(controller.index, 2);
    await controller.previous();
    expect(controller.index, 1);
    expect(engine.spoken, isEmpty);
  });

  test('停止すると状態が戻り、位置を知らせる', () async {
    unawaited(controller.playFrom(2));
    await pumpEventQueue();
    await controller.stop();
    expect(controller.status, ReadAloudStatus.stopped);
    expect(reported.last, 8);
  });

  test('最後まで読むと onCompleted が呼ばれ、停止では呼ばれない', () async {
    var completed = 0;
    final c = ReadAloudController(
      document: SpeechDocument.fromElements([PlainText('一文目。二文目。')]),
      engine: engine,
      onCompleted: () => completed++,
    );
    addTearDown(c.dispose);

    unawaited(c.playFrom(0));
    await pumpEventQueue();
    await c.stop();
    expect(completed, 0);

    unawaited(c.playFrom(1));
    await pumpEventQueue();
    await engine.finish();
    expect(completed, 1);
  });

  group('演技', () {
    test('演技 0% なら基準の速さ・高さのまま読む', () async {
      final e = FakeEngine();
      final c = ReadAloudController(
        document: SpeechDocument.fromElements([
          PlainText('「ふざけるな！」と怒鳴った。'),
        ]),
        engine: e,
      )..setVoice(rate: 0.5, pitch: 1);
      unawaited(c.playFrom(0));
      await pumpEventQueue();
      expect(e.applied.first.$1, const SpeechProsody(
        rate: 0.5,
        pitch: 1,
        volume: 1,
      ));
      c.dispose();
    });

    test('台詞は台詞の声、地の文は地の文の声で読む', () async {
      final e = FakeEngine();
      final c = ReadAloudController(
        document: SpeechDocument.fromElements([
          PlainText('「行こう」と言った。'),
        ]),
        engine: e,
      )..setVoice(
          rate: 0.5,
          pitch: 1,
          acting: 1,
          narrationVoice: 'n',
          dialogueVoice: 'd',
        );
      unawaited(c.playFrom(0));
      await pumpEventQueue();
      expect(e.spoken, ['「行こう」']);
      expect(e.applied.last.$2, 'd');
      await e.finish();
      // 話し手が変わるところには短い間を置く
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await pumpEventQueue();
      expect(e.spoken.last, 'と言った。');
      expect(e.applied.last.$2, 'n');
      c.dispose();
    });

    test('怒鳴った台詞は、演技を付けると速く読む', () async {
      final e = FakeEngine();
      final c = ReadAloudController(
        document: SpeechDocument.fromElements([
          PlainText('「ふざけるな！」と男が怒鳴った。'),
        ]),
        engine: e,
      )..setVoice(rate: 0.5, pitch: 1, acting: 1);
      unawaited(c.playFrom(0));
      await pumpEventQueue();
      expect(c.currentDirection?.role, SpeechRole.dialogue);
      expect(e.applied.first.$1.rate, greaterThan(0.5));
      c.dispose();
    });
  });

  test('読んでいる間に次の文を先読みさせる', () async {
    final e = FakeEngine();
    final c = ReadAloudController(
      document: SpeechDocument.fromElements([PlainText('一つ目。二つ目。')]),
      engine: e,
    );
    unawaited(c.playFrom(0));
    await pumpEventQueue();
    expect(e.prefetched, ['二つ目。']);
    c.dispose();
  });

  test('全力のときは何文か先まで先読みさせる', () async {
    final e = FakeEngine();
    final c = ReadAloudController(
      document: SpeechDocument.fromElements([
        PlainText('一つ目。二つ目。三つ目。四つ目。'),
      ]),
      engine: e,
    )..setVoice(rate: 0.5, pitch: 1, prefetchAhead: 5);
    unawaited(c.playFrom(0));
    await pumpEventQueue();
    expect(e.prefetched, ['二つ目。', '三つ目。', '四つ目。']);
    c.dispose();
  });

  test('明示された名前だけ配役を使う', () {
    final doc = SpeechDocument.fromElements([PlainText('花子「こんにちは」')]);
    expect(VoiceCast.resolve(doc.segments, 1, {'花子': 'voice'}), 'voice');
    expect(VoiceCast.resolve(doc.segments, 1, {'太郎': 'voice'}), isNull);
  });

  test('よくある書き方からも話し手を拾う', () {
    String? voiceOf(String text) {
      final lines = SpeechDocument.fromElements([PlainText(text)]).segments;
      final index = lines.indexWhere((s) => s.text.startsWith('「'));
      return VoiceCast.resolve(lines, index, {'花': 'A', '花子': 'B'});
    }

    expect(voiceOf('「行こう」と、花子さんは言った。'), 'B');
    expect(voiceOf('「行こう」花子が叫んだ。'), 'B');
    expect(voiceOf('花子は言った。「行こう」'), 'B');
    // 話したと分からない地の文では、声を変えない
    expect(voiceOf('花子は立ち上がった。「行こう」'), isNull);
    expect(voiceOf('「行こう」花子は席を立った。'), isNull);
    expect(voiceOf('「行こう」花子は言葉を失った。'), isNull);
  });

  test('前の台詞を説明する文のあとの返事は、同じ人の声にしない', () {
    final lines = SpeechDocument.fromElements([
      PlainText('「行くよ」\n花子は言った。\n「うん」\n'),
    ]).segments;
    const cast = {'花子': 'B'};
    expect(VoiceCast.resolve(lines, 0, cast), 'B');
    expect(VoiceCast.resolve(lines, lines.length - 1, cast), isNull);
  });

  test('本文から話し手の候補を多い順に拾う', () {
    final document = SpeechDocument.fromElements([
      PlainText('花子「やあ」花子「行こう」「待って」と太郎が言った。「うん」と太郎は答えた。次郎「え」花子「早く」'),
    ]);
    expect(VoiceCast.candidates(document), ['花子', '太郎']);
  });

  test('会話が複数の文に分かれても声を維持する', () {
    final doc = SpeechDocument.fromElements([PlainText('花子「こんにちは。元気？」')]);
    expect(VoiceCast.resolve(doc.segments, 2, {'花子': 'voice'}), 'voice');
  });

  test('速度変更は再生を止めず、先読みだけを一度取り消す', () async {
    unawaited(controller.playFrom(0));
    await pumpEventQueue();
    final stops = engine.stopCount;
    controller
      ..changeSpeed(1.5)
      ..changeSpeed(1.5);
    expect(engine.cancelled, 1);
    // 新しい速さで先読みし直す
    expect(engine.prefetched, ['二文目。', '二文目。']);
    expect(engine.stopCount, stops);
    expect(controller.isPlaying, isTrue);
    await engine.finish();
    expect(engine.applied.last.$1.rate, 0.75);
  });

  testWidgets('待機中も予約時刻に表示を更新する', (tester) async {
    var label = '';
    controller
      ..addListener(() => label = controller.sleepLabel)
      ..setSleepMinutes(1);
    await tester.pump(const Duration(minutes: 1));
    expect(label, 'スリープタイマー');
  });

  test('朗読速度とタイマーを変更・解除できる', () {
    controller
      ..changeSpeed(1.5)
      ..setSleepMinutes(15);
    expect(controller.speed, 1.5);
    expect(controller.sleepLabel, contains('一時停止'));
    controller.setSleepMinutes(0);
    expect(controller.sleepLabel, 'スリープタイマー');
  });

  test('消した配役は台詞用の声、次に地の文へ戻す', () {
    expect(VoiceCast.available('voicevox:missing', '端末', '地', {}), '端末');
    expect(VoiceCast.available('voicevox:missing', null, '地', {}), '地');
    expect(
      VoiceCast.available('voicevox:yuka', 'voicevox:metan', '地', {'0.vvm'}),
      'voicevox:metan',
    );
    expect(
      VoiceCast.available('voicevox:yuka', '台詞', '地', {'24.vvm'}),
      'voicevox:yuka',
    );
  });

  Future<void> openPlayer(
    WidgetTester tester,
    ReadAloudController player,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => unawaited(
                showListeningSheet(context, player, refresh: () async {}),
              ),
              child: const Text('朗読'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('朗読'));
    await tester.pumpAndSettle();
  }

  testWidgets('削除した声でも配役を確認して解除できる', (tester) async {
    SharedPreferences.setMockInitialValues({});
    await VoiceCast.assign('book', '花子', 'voicevox:missing');
    addTearDown(() => VoiceCast.restore('{}'));
    final player = ReadAloudController(
      document: controller.document,
      engine: FakeEngine(),
      dictionaryScope: 'book',
    );
    addTearDown(player.dispose);
    await openPlayer(tester, player);
    // 配役は再生中の画面の「配役」から開く
    final castButton = find.text('配役');
    await tester.ensureVisible(castButton);
    await tester.pumpAndSettle();
    await tester.tap(castButton);
    await tester.pumpAndSettle();
    expect(find.text('花子'), findsOneWidget);
    expect(find.textContaining('代替音声'), findsOneWidget);
    final remove = find.byTooltip('解除');
    await tester.ensureVisible(remove);
    await tester.pumpAndSettle();
    await tester.tap(remove);
    await tester.pumpAndSettle();
    expect(VoiceCast.forWork('book'), isEmpty);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('声の確認を待たずに再生画面を開ける', (tester) async {
    final refreshing = Completer<void>();
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => unawaited(
                showListeningSheet(
                  context,
                  controller,
                  refresh: () => refreshing.future,
                ),
              ),
              child: const Text('朗読'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('朗読'));
    await tester.pumpAndSettle();
    expect(refreshing.isCompleted, isFalse);
    expect(find.byTooltip('再開'), findsOneWidget);
    refreshing.complete();
    await tester.pumpAndSettle();
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('横長の再生画面でも操作でき、回転すると縦に戻る', (tester) async {
    tester.view
      ..devicePixelRatio = 1
      ..physicalSize = const Size(1100, 760);
    addTearDown(tester.view.reset);
    await openPlayer(tester, controller);
    final wide = find.byKey(const ValueKey('listening-wide-layout'));
    expect(wide, findsOneWidget);
    expect(find.byTooltip('再開'), findsOneWidget);
    tester.view.physicalSize = const Size(360, 640);
    await tester.pumpAndSettle();
    expect(wide, findsNothing);
    expect(find.byTooltip('再開'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('小さな再生バーは文字拡大時も操作を残す', (tester) async {
    tester.view
      ..physicalSize = const Size(320, 480)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(320, 480),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            bottomNavigationBar: Padding(
              padding: const EdgeInsets.all(16),
              child: ReadAloudBar(controller: controller),
            ),
          ),
        ),
      ),
    );
    expect(find.byTooltip('再開'), findsOneWidget);
    expect(find.byTooltip('約30秒戻る'), findsOneWidget);
    expect(find.byTooltip('読み上げを終える'), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('シークは指を離したときだけ確定する', (tester) async {
    await openPlayer(tester, controller);
    final slider = tester.widget<Slider>(find.byType(Slider));
    slider.onChanged!(1);
    slider.onChanged!(2);
    expect(reported, isEmpty);
    slider.onChangeEnd!(2);
    await tester.pump();
    expect(controller.index, 2);
    expect(reported, hasLength(1));
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
