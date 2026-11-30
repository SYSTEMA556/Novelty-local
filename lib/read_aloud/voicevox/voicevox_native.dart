/// VOICEVOX の「声を作る側」への窓口（フォークで追加）。
///
/// Android では Kotlin（VoicevoxBridge.kt）へ MethodChannel で頼み、
/// Windows では同じ名前の頼みごとを Dart の FFI で直接こなす
/// （voicevox_desktop.dart）。呼ぶ側はどちらか気にしなくてよい。
///
/// たとえるなら、同じ注文票（メソッド名と引数）を、スマホでは Kotlin の
/// 厨房へ、PC では Dart の厨房へ回す受付係。
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:novelty/read_aloud/voicevox/voicevox_desktop.dart';

/// 頼みごとを受ける側。
// Android と Windows で差し替えるため、メソッド1つでもクラスにしておく
// ignore: one_member_abstracts
abstract interface class VoicevoxNative {
  /// [method] を [arguments] で頼み、結果を返す。
  ///
  /// 失敗したときは [PlatformException]（message にどの段階か、details に中身）。
  Future<Object?> call(String method, [Map<String, Object?>? arguments]);
}

class _ChannelNative implements VoicevoxNative {
  static const _channel = MethodChannel('novelty/voicevox');

  @override
  Future<Object?> call(String method, [Map<String, Object?>? arguments]) =>
      _channel.invokeMethod<Object?>(method, arguments);
}

/// 今の端末での窓口（テストでは差し替えられる）。
VoicevoxNative voicevoxNative = Platform.isWindows
    ? VoicevoxDesktop.instance
    : _ChannelNative();

/// 結果を文字列として受け取る。
Future<String?> voicevoxCallString(
  String method, [
  Map<String, Object?>? arguments,
]) async => await voicevoxNative.call(method, arguments) as String?;

/// 結果を Map として受け取る。
Future<Map<String, Object?>?> voicevoxCallMap(
  String method, [
  Map<String, Object?>? arguments,
]) async {
  final result = await voicevoxNative.call(method, arguments);
  return result == null ? null : Map<String, Object?>.from(result as Map);
}

/// 結果を文字列の List として受け取る。
Future<List<String>?> voicevoxCallList(
  String method, [
  Map<String, Object?>? arguments,
]) async {
  final result = await voicevoxNative.call(method, arguments);
  return result == null ? null : (result as List).cast<String>();
}
