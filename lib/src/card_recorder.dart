import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';

import 'card_motion.dart';
import 'encoding/animation_encoder.dart';
import 'encoding/frame_store.dart';
import 'encoding/frame_store_base.dart';

export 'encoding/animation_encoder.dart' show CardAnimationFormat;

/// One captured frame: straight (non-premultiplied) RGBA pixels.
@immutable
class CardFrame {
  /// Creates a frame.
  const CardFrame(this.rgba, this.width, this.height);

  /// Pixels, 4 bytes each, row by row.
  final Uint8List rgba;

  /// Width in pixels.
  final int width;

  /// Height in pixels.
  final int height;
}

/// Thrown by [CardRecorder] when a recording is cancelled with
/// [CardRecorder.cancel].
class CardRecordingCancelled implements Exception {
  /// Creates the exception.
  const CardRecordingCancelled();

  @override
  String toString() => 'CardRecordingCancelled';
}

/// Records a [TiltShineCard] performing a [CardMotion] and encodes the
/// result as an animated GIF or animated PNG.
///
/// ```dart
/// final gif = await CardRecorder(controller).recordGif(
///   motion: CardMotion.orbit(),
///   duration: const Duration(seconds: 2),
/// );
/// ```
///
/// While recording, the card ignores touch input and moves on its own; it
/// returns to where it was afterwards. The card must be on screen and the
/// app in the foreground.
///
/// Only one recording at a time can move a given card, whichever
/// [CardRecorder] or extension method started it. Starting another throws a
/// [StateError]. The card is free again as soon as its frames are captured,
/// while they are still being encoded.
class CardRecorder {
  /// Creates a recorder for the card driven by [controller].
  ///
  /// [maxFrames] limits how many frames one recording may hold, to bound
  /// memory; see [estimateMemory]. [frameTimeout] is how long to wait for
  /// the card to be repainted after each pose change before failing with a
  /// [TimeoutException], for example because the app went to the
  /// background.
  ///
  /// [waitForFrame] waits until the card has been repainted after each pose
  /// change. The default waits for the next frame; tests can replace it.
  CardRecorder(
    this.controller, {
    this.maxFrames = defaultMaxFrames,
    this.frameTimeout = const Duration(seconds: 2),
    Future<void> Function()? waitForFrame,
  }) : _waitForFrame = waitForFrame ?? _nextFrame {
    if (maxFrames < 1) {
      throw RangeError.range(maxFrames, 1, null, 'maxFrames');
    }
    if (frameTimeout <= Duration.zero) {
      throw ArgumentError.value(frameTimeout, 'frameTimeout', 'must be > 0');
    }
  }

  /// The card's controller.
  final TiltShineController controller;

  /// The most frames one recording may hold.
  final int maxFrames;

  /// How long to wait for each frame before giving up.
  final Duration frameTimeout;

  final Future<void> Function() _waitForFrame;

  /// The default [maxFrames]: 10 s at 20 fps. At the default pixel ratio a
  /// frame is roughly 0.5 to 1.5 MB of raw pixels; see [estimateMemory].
  static const int defaultMaxFrames = 200;

  /// The most frames per second a recording may use. GIF frame delays are
  /// in hundredths of a second, and many viewers slow down anything faster.
  static const int maxFps = 50;

  // The recorder currently moving each card. An Expando holds the
  // controller weakly, so a forgotten controller is not kept alive.
  static final Expando<CardRecorder> _activeRecorders = Expando(
    'tilt_shine_card_export recording',
  );

  bool _busy = false;
  bool _cancelRequested = false;

  /// Whether a recording is in progress, including encoding.
  bool get isRecording => _busy;

  /// Stops the current recording, while capturing or encoding. The pending
  /// call throws [CardRecordingCancelled] and the card returns to where it
  /// was. Does nothing if no recording is in progress.
  void cancel() {
    if (_busy) _cancelRequested = true;
  }

  /// Approximate peak memory, in bytes, of recording a card of logical
  /// [cardSize] as [format], from capture to the finished file.
  ///
  /// Frames include the default capture padding: about 16% of the card's
  /// longer side on every edge, room for perspective and a shadow. With `F`
  /// the bytes of one raw frame (width x height x 4), `N` frames and `E`
  /// the encoded file, the peak is about
  ///
  /// * `N x F`: the captured frames, held until they are encoded;
  /// * `3 x F`: the frame being read back and its copy, plus, while
  ///   encoding, the frame composited on the background and the copy the
  ///   GIF ditherer makes;
  /// * `4 x E`: the encoder's output buffer, which grows in steps of 3x, and
  ///   the final copy at its exact size. `E` is taken as 0.5 bytes per pixel
  ///   for GIF and 1 for APNG, about twice what typical cards produce.
  ///
  /// That is roughly `1.5 x N x F` for GIF and `2 x N x F` for APNG. The
  /// images the GPU renders and any copy the share sheet makes are not
  /// included.
  static int estimateMemory({
    required Size cardSize,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    CardAnimationFormat format = CardAnimationFormat.gif,
  }) {
    _checkTiming(duration, fps);
    final pad = cardSize.longestSide * 0.16 * 2;
    final pixels =
        ((cardSize.width + pad) * pixelRatio).ceil() *
        ((cardSize.height + pad) * pixelRatio).ceil();
    final frame = pixels * 4;
    final frames = frameCount(duration, fps);
    final encoded = switch (format) {
      CardAnimationFormat.gif => frames * pixels ~/ 2,
      CardAnimationFormat.apng => frames * pixels,
    };
    return frames * frame + 3 * frame + 4 * encoded;
  }

  static Future<void> _nextFrame() async {
    WidgetsBinding.instance.scheduleFrame();
    await WidgetsBinding.instance.endOfFrame;
  }

  /// Number of frames recorded for [duration] at [fps].
  static int frameCount(Duration duration, int fps) =>
      math.max(1, (duration.inMicroseconds * fps / 1e6).round());

  static void _checkTiming(Duration duration, int fps) {
    RangeError.checkValueInInterval(fps, 1, maxFps, 'fps');
    if (duration <= Duration.zero) {
      throw ArgumentError.value(duration, 'duration', 'must be > 0');
    }
  }

  void _begin() {
    if (_busy) throw StateError('This recorder is already recording.');
    _busy = true;
    _cancelRequested = false;
  }

  void _end() {
    _busy = false;
    _cancelRequested = false;
  }

  void _throwIfCancelled() {
    if (_cancelRequested) throw const CardRecordingCancelled();
  }

  /// Captures the frames of [motion] without encoding them.
  ///
  /// Throws an [ArgumentError] if [fps] is not between 1 and [maxFps], if
  /// [duration] is not positive, or if the recording needs more than
  /// [maxFrames] frames. Throws a [StateError] if another recording is
  /// moving the same card, and a [TimeoutException] if a frame takes longer
  /// than [frameTimeout].
  Future<List<CardFrame>> recordFrames({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    ValueChanged<double>? onProgress,
  }) async {
    _checkCount(duration, fps);
    _begin();
    try {
      final frames = <CardFrame>[];
      await _capture(
        motion: motion,
        duration: duration,
        fps: fps,
        pixelRatio: pixelRatio,
        padding: padding,
        onProgress: (p) => onProgress?.call(p / _captureShare),
        addFrame: (rgba, width, height) =>
            frames.add(CardFrame(rgba, width, height)),
      );
      return frames;
    } finally {
      _end();
    }
  }

  /// The part of [onProgress] that capturing takes when recording a file.
  static const double _captureShare = 0.8;

  void _checkCount(Duration duration, int fps) {
    _checkTiming(duration, fps);
    final count = frameCount(duration, fps);
    if (count > maxFrames) {
      throw ArgumentError(
        '$count frames requested; the maximum is $maxFrames. '
        'Shorten the duration, lower the fps or raise maxFrames.',
      );
    }
  }

  Future<void> _capture({
    required CardMotion? motion,
    required Duration duration,
    required int fps,
    required double pixelRatio,
    required EdgeInsets? padding,
    required ValueChanged<double>? onProgress,
    required void Function(Uint8List rgba, int width, int height) addFrame,
  }) async {
    if (_activeRecorders[controller] != null) {
      throw StateError(
        'Another recording is already moving this card. Wait for it to '
        'finish or cancel it first.',
      );
    }
    _activeRecorders[controller] = this;
    final m = motion ?? CardMotion.orbit();
    final count = frameCount(duration, fps);
    final startTilt = controller.tilt;
    final startSpin = controller.spin;
    final wasFrozen = controller.isFrozen;

    controller.freeze();
    try {
      for (var i = 0; i < count; i++) {
        _throwIfCancelled();
        final pose = m.poseAt(i / count);
        controller
          ..setTilt(pose.tilt, animate: false)
          ..spinTo(startSpin + pose.spin, animate: false);
        await _waitForFrame().timeout(
          frameTimeout,
          onTimeout: () => throw TimeoutException(
            'The card was not repainted within $frameTimeout. Keep it on '
            'screen and the app in the foreground while recording.',
            frameTimeout,
          ),
        );
        // Do not capture a frame that would be thrown away.
        _throwIfCancelled();

        final image = await controller.captureImage(
          pixelRatio: pixelRatio,
          padding: padding,
        );
        try {
          final data = await image.toByteData(
            format: ui.ImageByteFormat.rawStraightRgba,
          );
          if (data == null) throw StateError('Could not read frame $i.');
          addFrame(
            data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
            image.width,
            image.height,
          );
        } finally {
          image.dispose();
        }
        onProgress?.call((i + 1) / count * _captureShare);
      }
      _throwIfCancelled();
    } finally {
      _activeRecorders[controller] = null;
      controller
        ..setTilt(startTilt, animate: false)
        ..spinTo(startSpin, animate: false);
      if (!wasFrozen) controller.unfreeze(reset: false);
    }
  }

  Future<Uint8List> _record({
    required CardMotion? motion,
    required Duration duration,
    required int fps,
    required double pixelRatio,
    required EdgeInsets? padding,
    required ValueChanged<double>? onProgress,
    required CardAnimationFormat format,
    required Color? background,
    required bool dither,
  }) async {
    _checkCount(duration, fps);
    _begin();
    try {
      final store = createFrameStore();
      await _capture(
        motion: motion,
        duration: duration,
        fps: fps,
        pixelRatio: pixelRatio,
        padding: padding,
        onProgress: onProgress,
        addFrame: store.add,
      );
      final bytes = await store.encode(
        EncodeSettings(
          format: format,
          fps: fps,
          background: background?.toARGB32(),
          dither: dither,
        ),
        checkpoint: _throwIfCancelled,
        onProgress: (fraction) {
          if (fraction < 1) {
            onProgress?.call(_captureShare + (1 - _captureShare) * fraction);
          }
        },
      );
      // A background isolate cannot be interrupted; drop its result.
      _throwIfCancelled();
      onProgress?.call(1);
      return bytes;
    } finally {
      _end();
    }
  }

  /// Records [motion] as an animated GIF.
  ///
  /// GIF has no partial transparency, so frames are placed on [background].
  /// Encoding runs in a background isolate on native platforms, and on the
  /// main thread on the web, where it can make the app stutter; see the
  /// README. Throws as described for [recordFrames].
  Future<Uint8List> recordGif({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    Color background = const Color(0xFFFFFFFF),
    bool dither = true,
    ValueChanged<double>? onProgress,
  }) => _record(
    motion: motion,
    duration: duration,
    fps: fps,
    pixelRatio: pixelRatio,
    padding: padding,
    onProgress: onProgress,
    format: CardAnimationFormat.gif,
    background: background,
    dither: dither,
  );

  /// Records [motion] as an animated PNG (APNG). Unlike GIF it keeps full
  /// colour and soft transparency, so [background] is optional. Throws as
  /// described for [recordFrames].
  Future<Uint8List> recordApng({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    Color? background,
    ValueChanged<double>? onProgress,
  }) => _record(
    motion: motion,
    duration: duration,
    fps: fps,
    pixelRatio: pixelRatio,
    padding: padding,
    onProgress: onProgress,
    format: CardAnimationFormat.apng,
    background: background,
    dither: false,
  );
}

/// Encodes [frames] as an animation, in a background isolate on native
/// platforms and on the main thread on the web. [frames] are not modified.
///
/// Throws an [ArgumentError] if [frames] is empty, if they differ in size,
/// or if [fps] is not between 1 and [CardRecorder.maxFps].
Future<Uint8List> encodeFrames(
  List<CardFrame> frames, {
  required int fps,
  CardAnimationFormat format = CardAnimationFormat.gif,
  Color? background,
  bool dither = true,
}) async {
  if (frames.isEmpty) throw ArgumentError.value(frames, 'frames', 'is empty');
  RangeError.checkValueInInterval(fps, 1, CardRecorder.maxFps, 'fps');
  final FrameStore store = createFrameStore();
  for (final f in frames) {
    store.add(f.rgba, f.width, f.height);
  }
  return store.encode(
    EncodeSettings(
      format: format,
      fps: fps,
      background: background?.toARGB32(),
      dither: dither,
    ),
  );
}
