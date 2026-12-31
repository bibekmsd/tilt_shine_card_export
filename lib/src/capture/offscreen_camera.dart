import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';

import '../card_canvas.dart';
import 'card_camera.dart';

/// Builds a card that is moved by [controller].
typedef OffscreenCardBuilder = Widget Function(TiltShineController controller);

/// Renders a card in its own widget and render tree, which is never shown.
/// Not exported.
class OffscreenCamera implements CardCamera {
  /// Creates a camera for the card [builder] makes, [size] large.
  OffscreenCamera({
    required this.builder,
    required this.size,
    required this.loadTimeout,
    BuildContext? context,
  }) : _themes = context == null
           ? null
           : InheritedTheme.capture(from: context, to: null),
       _textDirection =
           (context == null ? null : Directionality.maybeOf(context)) ??
           TextDirection.ltr {
    if (size.isEmpty || !size.isFinite) {
      throw ArgumentError.value(size, 'size', 'must be positive and finite');
    }
    if (loadTimeout <= Duration.zero) {
      throw ArgumentError.value(loadTimeout, 'loadTimeout', 'must be > 0');
    }
  }

  /// See `CardRecorder.offscreen`.
  final OffscreenCardBuilder builder;

  /// The card's logical size.
  final Size size;

  /// How long images may take to load.
  final Duration loadTimeout;

  final CapturedThemes? _themes;
  final TextDirection _textDirection;
  _Stage? _stage;
  EdgeInsets? _padding;

  @override
  final TiltShineController controller = TiltShineController();

  @override
  Future<void> open({
    required double pixelRatio,
    required CardCanvas? canvas,
    required Future<void> cancelled,
  }) async {
    final stage = _stage = _Stage(
      size,
      canvas?.pixelRatioFor(size) ?? pixelRatio,
      (child) => Directionality(
        textDirection: _textDirection,
        child: _themes?.wrap(child) ?? child,
      ),
    );

    // Shaders and images arrive some time after the widgets that use them.
    // So first a card that only loads them. The card that is recorded is
    // built once they are cached and has them from its first frame; images
    // that fade in when they had to load appear at once.
    final rehearsal = TiltShineController()..freeze();
    try {
      final pending = PaintingBinding.instance.imageCache.pendingImageCount;
      stage.show(builder(rehearsal), animate: true);
      if (!rehearsal.isAttached) {
        throw StateError(
          'The builder must give the controller it gets to its TiltShineCard.',
        );
      }
      await Future.any([
        cancelled,
        _load(stage, pending).timeout(
          loadTimeout,
          onTimeout: () => throw TimeoutException(
            'The shaders and images of the card did not load within '
            '$loadTimeout.',
            loadTimeout,
          ),
        ),
      ]);
      // Closed while loading.
      if (_stage != stage) return;
      final card = builder(controller);
      stage
        ..show(card, animate: true, replace: true)
        // From here on, only the recorder moves anything.
        ..show(card, animate: false);
    } finally {
      rehearsal.dispose();
    }
  }

  /// Loads the core's shaders; the engine caches them. Its cards ask for
  /// theirs when they are built, which is before this, so they have them when
  /// this is done.
  static Future<void> _loadShaders() async {
    final Iterable<String> keys;
    try {
      final manifest = await AssetManifest.loadFromAssetBundle(rootBundle);
      keys = manifest.listAssets().where(
        (key) =>
            key.startsWith('packages/tilt_shine_card/') &&
            key.endsWith('.frag'),
      );
    } catch (_) {
      return; // Cards then use gradients, as they do on screen.
    }
    await Future.wait([
      for (final key in keys)
        ui.FragmentProgram.fromAsset(key).then<void>((_) {}, onError: (_) {}),
    ]);
  }

  /// Completes when what is on [stage] has its shaders and images.
  /// [pendingBefore] images were loading in the app before.
  Future<void> _load(_Stage stage, int pendingBefore) async {
    await _loadShaders();
    final seen = <ImageProvider>{};
    // An image can bring in further widgets, with further images.
    for (
      var loading = stage.precacheImages(seen);
      loading.isNotEmpty;
      loading = stage.precacheImages(seen)
    ) {
      await Future.wait(loading);
      stage.flush();
    }
    // Images no widget shows, such as the textures of a shine, are only seen
    // as a number in the cache. The app may be loading others, so this must
    // not wait forever, or fail.
    final cache = PaintingBinding.instance.imageCache;
    final waited = Stopwatch()..start();
    while (!stage.disposed &&
        cache.pendingImageCount > pendingBefore &&
        waited.elapsed < loadTimeout * 0.5) {
      await Future<void>.delayed(const Duration(milliseconds: 5));
    }
    // Let the cards hear about the last of them.
    await Future<void>.delayed(Duration.zero);
  }

  @override
  Future<void> settle() async => _stage!.flush();

  @override
  Future<Size> measure() async => size;

  @override
  Future<ui.Image> capture({
    required double pixelRatio,
    EdgeInsets? padding,
  }) async => _stage!.capture(
    pixelRatio,
    padding ?? (_padding ??= await _defaultPadding()),
  );

  /// The padding `TiltShineController.captureImage` uses for this card. It
  /// depends on what the card paints and on the version of the core, so a
  /// picture has to tell. The core gives all pictures of a frozen card, as
  /// it is here, the same size.
  Future<EdgeInsets> _defaultPadding() async {
    final ui.Image image;
    try {
      image = await controller.captureImage(pixelRatio: 1);
    } on StateError {
      return _padding120();
    }
    final padding = EdgeInsets.symmetric(
      horizontal: (image.width - size.width.ceil()) / 2,
      vertical: (image.height - size.height.ceil()) / 2,
    );
    image.dispose();
    return padding;
  }

  /// The default padding of version 1.2.0 of the core, which cannot capture
  /// a card outside the app's own widget tree.
  EdgeInsets _padding120() {
    final card = _stage!.find<TiltShineCard>((c) => c.controller == controller);
    final tilt = card?.tilt ?? const TiltConfig();
    final scale = math.max(tilt.hoverScale, 1.0);
    var pad = size.longestSide * (0.08 + tilt.maxAngle / 300) * scale;
    pad *= 1 + math.max(tilt.pivot.x.abs(), tilt.pivot.y.abs());
    final edge = card?.edge;
    if (edge != null) pad += edge.thickness * scale;
    final shadow = card?.shadow;
    if (shadow != null) {
      pad = math.max(
        pad,
        shadow.blurRadius +
            shadow.spreadRadius +
            shadow.offset.distance +
            shadow.maxShift * (card?.light == null ? 1 : 2),
      );
    }
    return EdgeInsets.all(pad.ceilToDouble());
  }

  @override
  void close() {
    _stage?.dispose();
    _stage = null;
    _padding = null;
  }
}

/// A widget tree with its own render view, build owner and pipeline owner.
class _Stage {
  _Stage(this.size, this.pixelRatio, this.wrap) {
    final dispatcher = WidgetsBinding.instance.platformDispatcher;
    _view = RenderView(
      view: dispatcher.implicitView ?? dispatcher.views.first,
      configuration: ViewConfiguration(
        logicalConstraints: BoxConstraints.tight(size),
        physicalConstraints: BoxConstraints.tight(size * pixelRatio),
        devicePixelRatio: pixelRatio,
      ),
      child: _boundary,
    );
    _pipeline.rootNode = _view;
    _view.prepareInitialFrame();
  }

  final Size size;
  final double pixelRatio;
  final Widget Function(Widget child) wrap;

  final _StageBoundary _boundary = _StageBoundary();
  final PipelineOwner _pipeline = PipelineOwner();
  final FocusManager _focus = FocusManager();
  late final BuildOwner _builder = BuildOwner(focusManager: _focus);
  late final RenderView _view;
  RenderObjectToWidgetElement<RenderBox>? _root;
  int _generation = 0;
  bool disposed = false;

  /// Shows [child]. With [replace], what was there loses its state.
  void show(Widget child, {required bool animate, bool replace = false}) {
    if (replace) _generation++;
    _attach(
      MediaQuery(
        data: MediaQueryData(size: size, devicePixelRatio: pixelRatio),
        child: wrap(
          TickerMode(
            enabled: animate,
            child: KeyedSubtree(key: ValueKey(_generation), child: child),
          ),
        ),
      ),
    );
    flush();
  }

  void _attach(Widget? child) {
    _root = RenderObjectToWidgetAdapter<RenderBox>(
      container: _boundary,
      debugShortDescription: '[tilt_shine_card_export off-screen card]',
      child: child,
    ).attachToRenderTree(_builder, _root);
  }

  /// Builds, lays out and paints what changed.
  void flush() {
    if (disposed) return;
    _builder
      ..buildScope(_root!)
      ..finalizeTree();
    _pipeline
      ..flushLayout()
      ..flushCompositingBits()
      ..flushPaint();
  }

  Future<ui.Image> capture(double pixelRatio, EdgeInsets padding) =>
      _boundary.capture(pixelRatio, padding);

  void _visit(void Function(Element element) visitor) {
    void visit(Element element) {
      visitor(element);
      element.visitChildren(visit);
    }

    _root?.visitChildren(visit);
  }

  /// The first widget of type [T] that passes [test].
  T? find<T extends Widget>(bool Function(T widget) test) {
    T? found;
    _visit((element) {
      final widget = element.widget;
      if (found == null && widget is T && test(widget)) found = widget;
    });
    return found;
  }

  /// Starts loading the images of all widgets that are not in [seen] yet.
  /// One that cannot be loaded completes too: the widget reports it.
  List<Future<void>> precacheImages(Set<ImageProvider> seen) {
    final loading = <Future<void>>[];
    _visit((element) {
      final provider = switch (element.widget) {
        Image(:final image) => image,
        DecoratedBox(decoration: BoxDecoration(:final image)) => image?.image,
        DecoratedBox(decoration: ShapeDecoration(:final image)) => image?.image,
        _ => null,
      };
      if (provider == null || !seen.add(provider)) return;
      loading.add(precacheImage(provider, element, onError: (_, _) {}));
    });
    return loading;
  }

  void dispose() {
    if (disposed) return;
    disposed = true;
    if (_root != null) {
      _attach(null);
      _builder
        ..buildScope(_root!)
        ..finalizeTree();
    }
    _pipeline.rootNode = null;
    _view.dispose();
    _pipeline.dispose();
    _focus.dispose();
  }
}

/// Captures its child together with what is painted around it.
class _StageBoundary extends RenderRepaintBoundary {
  Future<ui.Image> capture(double pixelRatio, EdgeInsets padding) =>
      (layer! as OffsetLayer).toImage(
        padding.inflateRect(Offset.zero & size),
        pixelRatio: pixelRatio,
      );
}
