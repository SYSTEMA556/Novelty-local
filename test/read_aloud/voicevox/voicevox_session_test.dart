import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_engine.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_native.dart';

class _Native implements VoicevoxNative {
  final started = Completer<void>();
  final pending = Completer<String?>();
  final played = <String>[];
  bool success = true;

  @override
  Future<Object?> call(String method, [Map<String, Object?>? arguments]) async {
    if (method == 'synthesize') {
      if (!started.isCompleted) {
        started.complete();
        return pending.future;
      }
      return 'new.wav';
    }
    if (method == 'play') {
      played.add(arguments!['path']! as String);
      return success;
    }
    return null;
  }
}

void main() {
  const prosody = SpeechProsody(rate: 0.5, pitch: 1, volume: 1);
  late _Native native;
  late VoicevoxEngine engine;
  setUp(() {
    final original = voicevoxNative;
    native = _Native();
    voicevoxNative = native;
    engine = VoicevoxEngine();
    addTearDown(() => voicevoxNative = original);
  });

  test('停止前の合成が再開後に完了しても再生しない', () async {
    await engine.apply(prosody);
    final old = engine.speak('前の文。');
    await native.started.future;
    await engine.stop();
    await engine.apply(prosody);
    await engine.speak('次の文。');
    native.pending.complete('old.wav');
    await old;
    expect(native.played, ['new.wav']);
  });

  test('再生失敗を完了として扱わない', () async {
    await engine.apply(prosody);
    native.success = false;
    native.pending.complete('error.wav');
    await expectLater(engine.speak('失敗。'), throwsStateError);
  });

  test('停止していないのに合成結果が消えたら同じ文を再試行する', () async {
    await engine.apply(prosody);
    native.pending.complete(null);
    await engine.speak('再試行。');
    expect(native.played, ['new.wav']);
  });
}
