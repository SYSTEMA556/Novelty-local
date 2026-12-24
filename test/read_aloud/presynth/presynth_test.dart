import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:narou_parser/narou_parser.dart';
import 'package:novelty/read_aloud/presynth/presynth.dart';
import 'package:novelty/read_aloud/read_aloud_controller.dart';
import 'package:novelty/read_aloud/speech_document.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_native.dart';

/// 頼まれた声づくりを控える、声を作る側の代わり。
class _Native implements VoicevoxNative {
  _Native(this.wav);

  final String wav;
  final synthesized = <String>[];
  bool fails = false;

  @override
  Future<Object?> call(String method, [Map<String, Object?>? arguments]) async {
    switch (method) {
      case 'status':
        return {'available': true, 'ready': true};
      case 'models':
        return {
          'bundled': ['0.vvm', '11.vvm'],
          'extra': <String>[],
        };
      case 'kanalize':
        return <String>[];
      case 'synthesize':
        if (fails) throw StateError('作れない');
        synthesized.add(({...arguments!}..remove('fresh')).toString());
        return wav;
      case 'play':
        return true;
      default:
        return null;
    }
  }
}

SpeechDocument _doc(String text) =>
    SpeechDocument.fromElements([PlainText(text)]);

void main() {
  late _Native native;
  late Directory dir;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('presynth');
    final wav = File('${dir.path}/a.wav')..writeAsBytesSync(List.filled(48, 0));
    final original = voicevoxNative;
    final originalService = Presynth.useService;
    voicevoxNative = native = _Native(wav.path);
    Presynth.useService = false;
    addTearDown(() async {
      await Presynth.stop();
      Presynth.status.value = const PresynthStatus();
      Presynth.useService = originalService;
      voicevoxNative = original;
      dir.deleteSync(recursive: true);
    });
  });

  ReadAloudController controllerOf(
    String text, {
    Future<SpeechChapter?> Function(int ahead)? chapterAfter,
  }) {
    final c = ReadAloudController(
      document: _doc(text),
      engine: VoicevoxEngine(),
      chapterAfter: chapterAfter,
    )..setVoice(
      rate: 0.6,
      pitch: 1.1,
      acting: 0.6,
      narrationVoice: 'voicevox:metan',
      dialogueVoice: 'voicevox:tsumugi',
    );
    addTearDown(c.dispose);
    return c;
  }

  test('先に作る声は、読むときに頼む声とぴったり同じ', () async {
    final text = [
      '夜は静かだった。「だれかいるの！？」と声がした。',
      'とても長い文で、${'読点の少ないまま続いていき、' * 9}ようやく終わった。',
      '「……うん」彼は笑った。',
    ].join('\n');
    final c = controllerOf(text);
    final plan = await PresynthPlan.collect(c.planAhead(), seconds: 9999);

    await c.playFrom(0);
    expect(c.finished, isTrue);
    expect(native.synthesized, isNotEmpty);
    expect(
      plan.requests.map((r) => r.toMap().toString()).toSet(),
      native.synthesized.toSet(),
    );
  });

  test('続きの話は、題を先に読んでから本文を読む', () async {
    final c = controllerOf(
      '一話の文。',
      chapterAfter: (ahead) async => switch (ahead) {
        1 => SpeechChapter(document: _doc('二話の文。'), heading: '第2話'),
        2 => SpeechChapter(document: _doc('三話の文。'), heading: '第3話'),
        _ => null,
      },
    );
    final texts = await c.planAhead().map((s) => s.text).toList();
    expect(texts, ['一話の文。', '第2話', '二話の文。', '第3話', '三話の文。']);
  });

  test('決めた長さまで集めたら、その先の話は取りに行かない', () async {
    final asked = <int>[];
    final c = controllerOf(
      '一つ目の文です。二つ目の文です。三つ目の文です。',
      chapterAfter: (ahead) async {
        asked.add(ahead);
        return null;
      },
    );
    final plan = await PresynthPlan.collect(c.planAhead(), seconds: 1);
    expect(plan.requests, hasLength(2));
    expect(plan.interrupted, isFalse);
    expect(asked, isEmpty);
  });

  test('続きを読み込めなくても、そこまでの分は作る', () async {
    final c = controllerOf(
      '一話の文。',
      chapterAfter: (_) async => throw const SocketException('圏外'),
    );
    final plan = await PresynthPlan.collect(c.planAhead(), seconds: 9999);
    expect(plan.requests, hasLength(1));
    expect(plan.interrupted, isTrue);
  });

  Future<void> waitUntilEnd() async {
    for (var i = 0; i < 100 && Presynth.status.value.state.active; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  Future<void> start(PresynthPlan plan, {int limitMb = 300}) => Presynth.start(
    plan,
    title: '見本',
    onlyCharging: true,
    limitMb: limitMb,
  );

  test('最後まで作ると「できました」になる', () async {
    final c = controllerOf('一つ目の文です。二つ目の文です。');
    await start(await PresynthPlan.collect(c.planAhead(), seconds: 9999));
    await waitUntilEnd();
    expect(Presynth.status.value.state, PresynthState.done);
    expect(Presynth.status.value.done, 2);
  });

  test('保存の上限に届いたら、そこで止める', () async {
    final c = controllerOf('一つ目の文です。二つ目の文です。');
    await start(
      await PresynthPlan.collect(c.planAhead(), seconds: 9999),
      limitMb: 0,
    );
    await waitUntilEnd();
    expect(Presynth.status.value.state, PresynthState.limit);
    expect(Presynth.status.value.done, 1);
  });

  test('続けて失敗したら止める', () async {
    native.fails = true;
    final c = controllerOf('あ。い。う。え。お。か。き。');
    await start(await PresynthPlan.collect(c.planAhead(), seconds: 9999));
    await waitUntilEnd();
    expect(Presynth.status.value.state, PresynthState.error);
  });

  test('1時間ぶんはおよそ165MB', () {
    expect(Presynth.megabytesOf(60), 165);
  });
}
