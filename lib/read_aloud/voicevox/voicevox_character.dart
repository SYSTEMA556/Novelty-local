/// VOICEVOX の声（キャラクター）の形（フォークで追加）。
///
/// 一覧そのものは、公式の README から作った voicevox_catalog.dart にある。
library;

import 'package:flutter/foundation.dart';
import 'package:novelty/read_aloud/speech_direction.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_catalog.dart';

/// VOICEVOX の声を表す名前の頭（声の設定に「voicevox:metan」のように入れる）。
const voicevoxVoicePrefix = 'voicevox:';

/// VOICEVOX のキャラクター（声）。一覧は voicevox_catalog.dart。
@immutable
class VoicevoxCharacter {
  /// コンストラクタ。
  const VoicevoxCharacter({
    required this.id,
    required this.name,
    required this.normal,
    required this.credit,
    required this.terms,
    this.amaama,
    this.tsuntsun,
    this.sasayaki,
    this.hisohiso,
    this.namidame,
  });

  /// 設定に保存する名前（voicevox: の後ろ）。
  final String id;

  /// 表示名（クレジット表記にも使う）。
  final String name;

  /// 声の種類の番号（スタイル ID）。
  final int normal;

  /// あまあま（喜びに使う）。
  final int? amaama;

  /// ツンツン（怒り・叫びに使う）。
  final int? tsuntsun;

  /// ささやき（ささやきに使う）。
  final int? sasayaki;

  /// ヒソヒソ（心の声に使う）。
  final int? hisohiso;

  /// なみだめ（悲しみに使う）。
  final int? namidame;

  /// クレジット表記（各音声ライブラリの規約で必要。例: VOICEVOX:里石ユカ（つぼみ））。
  final String credit;

  /// 音声ライブラリの利用規約の場所。
  final String terms;

  /// 声の設定に入れる値。
  String get voice => '$voicevoxVoicePrefix$id';

  /// ノーマルの声が入っているモデルのファイル（例: 0.vvm）。
  String? get model => voicevoxModelOfStyle[normal];

  /// 演出から声の種類を選ぶ（演技を切っているときは [direction] が null）。
  ///
  /// [installed] は入っているモデルのファイル名（null なら全部あるものとする）。
  /// 演技用の声のモデルがまだ入っていなければ、ノーマルで読む。
  int styleFor(SpeechDirection? direction, {Set<String>? installed}) {
    bool usable(int? id) =>
        id != null &&
        (installed == null || installed.contains(voicevoxModelOfStyle[id]));
    if (direction == null) return normal;
    if (direction.role == SpeechRole.thought && usable(hisohiso)) {
      return hisohiso!;
    }
    final style = switch (direction.emotion) {
      SpeechEmotion.whisper => sasayaki,
      SpeechEmotion.joy => amaama,
      SpeechEmotion.anger || SpeechEmotion.shout => tsuntsun,
      SpeechEmotion.sadness => namidame,
      _ => null,
    };
    return usable(style) ? style! : normal;
  }
}

/// [voice] が VOICEVOX の声なら、そのキャラクター（違えば null）。
VoicevoxCharacter? voicevoxCharacterOf(String? voice) {
  if (voice == null || !voice.startsWith(voicevoxVoicePrefix)) return null;
  final id = voice.substring(voicevoxVoicePrefix.length);
  for (final c in voicevoxCharacters) {
    if (c.id == id) return c;
  }
  return null;
}
