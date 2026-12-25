/// 「コネリちゃんのヒミツ」の新しい文を、裏で取ってくる（フォークで追加）。
///
/// 起動や表示はこれを待たない。だめなら黙って前の一覧を使い続ける。
library;

import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:novelty/koneri_secrets/koneri_csv.dart';
import 'package:novelty/koneri_secrets/koneri_secrets.dart';
import 'package:novelty/utils/settings_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 新しい文の置き場所（空なら取りに行かない）。
///
/// オーナーのスプレッドシートを「ウェブに公開」した、読み取り専用の CSV。
/// 表に書き足せば、アプリを作り直さなくても届く。
/// 編集用のスプレッドシートの URL は入れないこと。
const koneriSecretsUrl =
    'https://docs.google.com/spreadsheets/d/e/2PACX-1vQ-Sxo85GdV-ZBFWZlCKcw3oeMKsR0OIrynEn2oS3Sh4W_qAzDxXqcpfWx5Oh85CM0OuaZy_hu9_vna/pub?output=csv';

/// 新しい文を取ってくる係。
class KoneriSync {
  /// コンストラクタ。
  KoneriSync({
    required this.url,
    Dio? dio,
    DateTime Function()? now,
  }) : _dio = dio ?? Dio(),
       _now = now ?? DateTime.now;

  /// 取りに行く場所。
  final String url;

  final Dio _dio;
  final DateTime Function() _now;
  Future<bool>? _running;

  /// うまくいったら、次はこの時間がたってから。
  static const Duration interval = Duration(hours: 6);

  static const Duration _timeout = Duration(seconds: 10);
  static const int _maxBytes = 1024 * 1024;
  static const Duration _firstRetry = Duration(minutes: 15);
  // 置き場所を変えたら番号を上げる（前の場所の待ち時間を引き継がない）
  static const _syncedKey = 'koneri.synced.v2';
  static const _retryKey = 'koneri.retry.v2';
  static const _failuresKey = 'koneri.failures.v2';

  /// 時間がたっていれば取りに行く。新しくしたら true。
  ///
  /// 何度呼んでも、同時に取りに行くのは1本だけ。
  Future<bool> syncIfDue() =>
      _running ??= _sync().whenComplete(() => _running = null);

  Future<bool> _sync() async {
    if (url.isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      final now = _now();
      final synced = prefs.getInt(_syncedKey);
      final retry = prefs.getInt(_retryKey);
      final at = now.millisecondsSinceEpoch;
      // 端末の時計が戻されていたら、記録は当てにしない
      if (synced != null &&
          at >= synced &&
          at - synced < interval.inMilliseconds) {
        return false;
      }
      if (retry != null &&
          at < retry &&
          retry - at <= interval.inMilliseconds) {
        return false;
      }
      try {
        final texts = await compute(parseKoneriCsv, await _fetch());
        await KoneriSecrets.replace(texts);
      } on Object catch (e) {
        debugPrint('コネリちゃんのヒミツを取れませんでした: $e');
        // 15分・30分・1時間…と間をあける（長くても6時間）
        final failures = prefs.getInt(_failuresKey) ?? 0;
        var wait = _firstRetry * (1 << failures.clamp(0, 5));
        if (wait > interval) wait = interval;
        await prefs.setInt(_failuresKey, failures + 1);
        await prefs.setInt(_retryKey, now.add(wait).millisecondsSinceEpoch);
        return false;
      }
      await prefs.setInt(_syncedKey, at);
      await prefs.remove(_retryKey);
      await prefs.remove(_failuresKey);
      return true;
    } on Object catch (e) {
      debugPrint('コネリちゃんのヒミツの同期に失敗しました: $e');
      return false;
    }
  }

  Future<String> _fetch() async {
    final cancel = CancelToken();
    try {
      return await _download(cancel).timeout(_timeout);
    } finally {
      cancel.cancel();
    }
  }

  Future<String> _download(CancelToken cancel) async {
    final response = await _dio.get<ResponseBody>(
      url,
      cancelToken: cancel,
      options: Options(responseType: ResponseType.stream),
    );
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.data!.stream) {
      bytes.add(chunk);
      if (bytes.length > _maxBytes) {
        throw const FormatException('大きすぎます');
      }
    }
    return utf8.decode(bytes.takeBytes());
  }
}

/// 起動してしばらくあとと、アプリへ戻ったときに、同期を試す。
class KoneriSyncHost extends ConsumerStatefulWidget {
  /// コンストラクタ。
  const KoneriSyncHost({
    required this.child,
    this.loadCache = KoneriSecrets.load,
    super.key,
  });

  /// 起動時に一度だけ保存済みの一覧を読み込む。
  final Future<void> Function() loadCache;

  /// 中の画面。
  final Widget child;

  @override
  ConsumerState<KoneriSyncHost> createState() => _KoneriSyncHostState();
}

class _KoneriSyncHostState extends ConsumerState<KoneriSyncHost> {
  final _sync = KoneriSync(url: koneriSecretsUrl);
  AppLifecycleListener? _listener;
  Timer? _timer;
  Future<void>? _cache;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(onResume: _schedule);
    _schedule();
  }

  // 起動直後の本棚の読み込みと重ならないよう、少し待つ
  void _schedule() {
    if (_timer?.isActive ?? false) return;
    _timer = Timer(const Duration(seconds: 5), () => unawaited(_refresh()));
  }

  Future<void> _refresh() async {
    await (_cache ??= widget.loadCache());
    if (!mounted || ref.read(isOfflineModeProvider)) return;
    await _sync.syncIfDue();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _listener?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
