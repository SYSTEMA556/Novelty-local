import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import 'package:tategaki/src/element/tategaki_element.dart';
import 'package:tategaki/src/highlight.dart';
import 'package:tategaki/src/layout/column.dart';
import 'package:tategaki/src/layout/tategaki_column_engine.dart';
import 'package:tategaki/src/layout/tategaki_layout.dart';
import 'package:tategaki/src/layout/tategaki_measurer.dart';
import 'package:tategaki/src/painting/tategaki_painter.dart';

/// 縦書きテキストをページ送りで表示するウィジェット
///
/// 列エンジンで全列を1度計算してページの区切りだけを覚え、列そのものは捨てる。
/// ページの中身は表示するときに区切りの位置から計算し直し、直近の数ページ分
/// だけを残す（長い本文でもメモリを食わないよう、計算量と引き換えにする）。
/// 各ページは
/// `ui.Picture` に**プリレンダ**して保持し、ページ遷移中は
/// `canvas.drawPicture` で描画するため、遷移アニメーションが
/// 重いレイアウト・ペイントでフレーム落ちしない。
///
/// レイアウト結果は State が保持するため、入力（要素リスト・幅・高さ・
/// パディング・スタイル）が変わらない限り再計算されない。同内容の
/// 要素リストは同じインスタンスを渡すこと（呼び出し側でメモ化する）。
class TategakiTextPaged extends StatefulWidget {
  /// コンストラクタ
  const TategakiTextPaged(
    this.elements, {
    required this.width,
    required this.height,
    this.padding = EdgeInsets.zero,
    this.onPageChanged,
    this.controller,
    this.highlight,
    this.followHighlight = true,
    this.preservePositionOnResize = false,
    this.onPageCountChanged,
    super.key,
  });

  /// 表示する要素のリスト
  final List<TategakiElement> elements;

  /// 表示領域の幅
  final double width;

  /// 表示領域の高さ
  final double height;

  /// パディング
  final EdgeInsets padding;

  /// ページ変更時のコールバック
  final ValueChanged<int>? onPageChanged;

  /// ページコントローラー
  final PageController? controller;

  /// 背景色を付ける範囲（読み上げ中の文など）
  final TategakiHighlight? highlight;

  /// [highlight] が別のページに移ったら自動でページをめくるか
  final bool followHighlight;

  /// 表示幅の変更でページが再分割されても、読み始めの要素を維持する。
  final bool preservePositionOnResize;

  /// ページ分割が終わったとき、総ページ数を知らせる
  final ValueChanged<int>? onPageCountChanged;

  @override
  State<TategakiTextPaged> createState() => _TategakiTextPagedState();
}

class _TategakiTextPagedState extends State<TategakiTextPaged> {
  /// ページの区切り（入力が変わらない限り再利用）
  List<TategakiPageBoundary>? _pages;

  /// 計測結果のキャッシュ（ページを作り直すときに共有する）
  TategakiMeasurer? _measurer;

  /// 作ったページの中身（直近の数ページだけ残す）
  // 挿入順を保つ Map を使い、使ったページを末尾へ移して古い順に捨てる
  final Map<int, TategakiMetrics> _pageCache = {};

  /// 中身を残しておくページ数
  static const int _pageCacheSize = 6;

  /// 最後にレイアウト計算した入力値（再計算が必要かの判定用）
  List<TategakiElement>? _cachedElements;
  double? _cachedWidth;
  double? _cachedHeight;
  EdgeInsets? _cachedPadding;
  TextStyle? _cachedStyle;

  /// controller が渡されないときに使うコントローラー
  /// （PageStorage による位置の保存・復元はこのコントローラーでも働く）
  PageController? _ownController;

  PageController get _controller =>
      widget.controller ?? (_ownController ??= PageController());

  @override
  void didUpdateWidget(covariant TategakiTextPaged oldWidget) {
    super.didUpdateWidget(oldWidget);
    final highlight = widget.highlight;
    if (widget.followHighlight &&
        highlight != null &&
        highlight != oldWidget.highlight) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _revealElement(highlight.start);
      });
    }
  }

  @override
  void dispose() {
    _ownController?.dispose();
    super.dispose();
  }

  /// 要素 [elementIndex] を含むページの番号（見つからなければ null）
  int? _pageOfElement(int elementIndex) {
    final pages = _pages;
    if (pages == null) return null;
    // 最後の要素の位置はページの順に増えるので二分探索できる
    int? found;
    var low = 0;
    var high = pages.length - 1;
    while (low <= high) {
      final mid = (low + high) ~/ 2;
      final last = _lastElementUpTo(pages, mid);
      if (last != null && last >= elementIndex) {
        found = mid;
        high = mid - 1;
      } else {
        low = mid + 1;
      }
    }
    return found;
  }

  // 空のページは最後の要素を持たないため、手前のページの値を使う
  static int? _lastElementUpTo(List<TategakiPageBoundary> pages, int index) {
    for (var i = index; i >= 0; i--) {
      final last = pages[i].lastElementIndex;
      if (last != null) return last;
    }
    return null;
  }

  /// [index] 番目のページの中身（キャッシュになければ区切りから作り直す）
  TategakiMetrics _metricsFor(int index, double availableHeight) {
    final cached = _pageCache.remove(index);
    if (cached != null) {
      _pageCache[index] = cached;
      return cached;
    }
    final boundary = _pages![index];
    final engine = TategakiColumnEngine(
      elements: widget.elements,
      maxHeight: availableHeight,
      textStyle: _cachedStyle!,
      measurer: _measurer,
    )..restartFrom(boundary.start);
    final columns = <TategakiColumn>[];
    for (var i = 0; i < boundary.columnCount; i++) {
      final column = engine.computeNextColumn();
      if (column == null) break;
      columns.add(column);
    }
    final metrics = TategakiMetrics(
      columns: List.unmodifiable(columns),
      size: Size(boundary.width, availableHeight),
    );
    _pageCache[index] = metrics;
    while (_pageCache.length > _pageCacheSize) {
      _pageCache.remove(_pageCache.keys.first);
    }
    return metrics;
  }

  /// 要素 [elementIndex] を含むページが表示されていなければ、めくる
  void _revealElement(int elementIndex) {
    final controller = _controller;
    final page = _pageOfElement(elementIndex);
    if (page == null || !controller.hasClients) return;
    final current = controller.page?.round();
    if (current == page) return;
    // 隣のページならめくる動き、離れていれば一気に移る
    if (current != null && (current - page).abs() == 1) {
      unawaited(
        controller.animateToPage(
          page,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        ),
      );
    } else {
      controller.jumpToPage(page);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.elements.isEmpty) {
      return const SizedBox.shrink();
    }

    final textStyle = DefaultTextStyle.of(context).style;

    // 入力が変わった場合のみページ分割を再計算する
    if (_pages == null ||
        !identical(_cachedElements, widget.elements) ||
        _cachedWidth != widget.width ||
        _cachedHeight != widget.height ||
        _cachedPadding != widget.padding ||
        _cachedStyle != textStyle) {
      // 幅を変える前のページの読み始めを、再分割後のページで探す。
      // 読み上げが進行中なら、表示中の文を優先する。
      int? anchor;
      final previous = _pages;
      final controller = _controller;
      if (widget.preservePositionOnResize &&
          previous != null &&
          previous.isNotEmpty &&
          _cachedWidth != widget.width &&
          identical(_cachedElements, widget.elements) &&
          controller.hasClients) {
        final page = controller.page?.round();
        if (page != null) {
          anchor = widget.followHighlight ? widget.highlight?.start : null;
          anchor ??= previous[page.clamp(0, previous.length - 1)]
              .firstElementIndex;
        }
      }
      _cachedElements = widget.elements;
      _cachedWidth = widget.width;
      _cachedHeight = widget.height;
      _cachedPadding = widget.padding;
      _cachedStyle = textStyle;

      // 列を1つずつ計算しながら、ページの区切りだけを求める
      // （上下パディングを引いた高さ・左右パディングを引いた幅で計算）
      final availableHeight = widget.height - widget.padding.vertical;
      final engine = TategakiColumnEngine(
        elements: widget.elements,
        maxHeight: availableHeight,
        textStyle: textStyle,
      );
      final availableWidth = widget.width - widget.padding.horizontal;
      _pages = TategakiLayout.paginate(
        engine: engine,
        maxWidth: availableWidth,
      );
      _measurer = engine.measurer;
      _pageCache.clear();

      // ビルド中に親の状態を変えないよう、描画後に知らせる
      final pages = _pages!;
      final count = pages.length;
      final anchorPage = anchor == null ? null : _pageOfElement(anchor);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !identical(_pages, pages)) return;
        widget.onPageCountChanged?.call(count);
        if (anchorPage != null && controller.hasClients) {
          controller.jumpToPage(anchorPage);
        }
      });
    }

    final pages = _pages!;
    if (pages.isEmpty) {
      return const SizedBox.shrink();
    }

    final availableWidth = widget.width - widget.padding.horizontal;
    final availableHeight = widget.height - widget.padding.vertical;
    final pageSize = Size(availableWidth, availableHeight);

    // 縦書きの本のように右から左へ読み進めるため RTL を指定
    return Directionality(
      textDirection: TextDirection.rtl,
      child: PageView.builder(
        controller: _controller,
        onPageChanged: widget.onPageChanged,
        itemCount: pages.length,
        itemBuilder: (context, index) {
          final pageMetrics = _metricsFor(index, availableHeight);
          // ハイライトはそのページに含まれる場合だけ渡す
          // （他のページのプリレンダ済み画像を作り直さないため）
          final highlight = widget.highlight;
          final pageHighlight =
              highlight != null &&
                  pages[index].overlaps(highlight.start, highlight.end)
              ? highlight
              : null;

          return Padding(
            padding: widget.padding,
            child: RepaintBoundary(
              child: _TategakiPagedPage(
                metrics: pageMetrics,
                size: pageSize,
                highlight: pageHighlight,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// ページを `ui.Picture` にプリレンダして描画するウィジェット
///
/// ページの Picture は初回描画時に生成され、その後はキャッシュされる。
/// ページ遷移アニメーション中はキャッシュ済み Picture の描画のみで済む。
class _TategakiPagedPage extends StatefulWidget {
  /// コンストラクタ
  const _TategakiPagedPage({
    required this.metrics,
    required this.size,
    this.highlight,
  });

  /// ページのメトリクス
  final TategakiMetrics metrics;

  /// ページのサイズ
  final Size size;

  /// 背景色を付ける範囲（このページに含まれる場合のみ）
  final TategakiHighlight? highlight;

  @override
  State<_TategakiPagedPage> createState() => _TategakiPagedPageState();
}

class _TategakiPagedPageState extends State<_TategakiPagedPage> {
  /// プリレンダ済みの Picture（初回描画時に生成）
  ui.Picture? _picture;

  /// 現在のページの Picture を返す（未生成なら生成してキャッシュする）
  ui.Picture get _currentPicture {
    final cached = _picture;
    if (cached != null) {
      return cached;
    }
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)
      // クリップ領域をページサイズに制限してカリングを効かせる
      ..clipRect(Offset.zero & widget.size);
    TategakiPainter(
      metrics: widget.metrics,
      highlight: widget.highlight,
    ).paint(canvas, widget.size);
    final picture = recorder.endRecording();
    _picture = picture;
    return picture;
  }

  @override
  void didUpdateWidget(covariant _TategakiPagedPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.metrics, widget.metrics) ||
        oldWidget.highlight != widget.highlight) {
      // ページ内容が変わった場合は Picture を作り直す
      _picture?.dispose();
      _picture = null;
    }
  }

  @override
  void dispose() {
    _picture?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: widget.size,
      painter: _PicturePainter(_currentPicture),
    );
  }
}

/// プリレンダ済みの Picture を描画する CustomPainter
class _PicturePainter extends CustomPainter {
  /// コンストラクタ
  _PicturePainter(this.picture);

  /// 描画する Picture
  final ui.Picture picture;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawPicture(picture);
  }

  @override
  bool shouldRepaint(covariant _PicturePainter oldDelegate) {
    return oldDelegate.picture != picture;
  }
}
