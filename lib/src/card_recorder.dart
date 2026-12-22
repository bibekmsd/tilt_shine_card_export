import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image/image.dart' as img;
import 'package:tilt_shine_card/tilt_shine_card.dart';

import 'card_motion.dart';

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

  /// The default [maxFrames]: 10 s at 20 fps. At the default size a frame is
  /// roughly 0.5 to 1.5 MB of raw pixels; see [estimateMemory].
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

  /// Approximate memory, in bytes, that raw frames of a card of logical
  /// [cardSize] need, before encoding. Padding around the card is included
  /// roughly.
  static int estimateMemory({
    required Size cardSize,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
  }) {
    _checkTiming(duration, fps);
    final padded = cardSize * 1.3;
    final pixels =
        (padded.width * pixelRatio).ceil() *
        (padded.height * pixelRatio).ceil();
    return pixels * 4 * frameCount(duration, fps);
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
      return await _capture(
        motion: motion,
        duration: duration,
        fps: fps,
        pixelRatio: pixelRatio,
        padding: padding,
        onProgress: onProgress,
      );
    } finally {
      _end();
    }
  }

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

  Future<List<CardFrame>> _capture({
    required CardMotion? motion,
    required Duration duration,
    required int fps,
    required double pixelRatio,
    required EdgeInsets? padding,
    required ValueChanged<double>? onProgress,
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
    final frames = <CardFrame>[];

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
          frames.add(
            CardFrame(
              data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
              image.width,
              image.height,
            ),
          );
        } finally {
          image.dispose();
        }
        onProgress?.call((i + 1) / count * 0.8);
      }
      _throwIfCancelled();
    } finally {
      _activeRecorders[controller] = null;
      controller
        ..setTilt(startTilt, animate: false)
        ..spinTo(startSpin, animate: false);
      if (!wasFrozen) controller.unfreeze(reset: false);
    }
    return frames;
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
      final frames = await _capture(
        motion: motion,
        duration: duration,
        fps: fps,
        pixelRatio: pixelRatio,
        padding: padding,
        onProgress: onProgress,
      );
      final bytes = await encodeFrames(
        frames,
        fps: fps,
        format: format,
        background: background,
        dither: dither,
      );
      // Encoding cannot be interrupted; drop the result instead.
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
  /// Encoding runs in a background isolate on native platforms. Throws as
  /// described for [recordFrames].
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

/// Animated image formats supported by [encodeFrames].
enum CardAnimationFormat {
  /// Animated GIF: plays everywhere, 256 colours, no soft transparency.
  gif,

  /// Animated PNG: full colour and transparency; plays in browsers and most
  /// image viewers.
  apng,
}

/// Encodes [frames] as an animation. Runs in a background isolate where
/// available.
///
/// Throws an [ArgumentError] if [frames] is empty or [fps] is not between 1
/// and [CardRecorder.maxFps].
Future<Uint8List> encodeFrames(
  List<CardFrame> frames, {
  required int fps,
  CardAnimationFormat format = CardAnimationFormat.gif,
  Color? background,
  bool dither = true,
}) async {
  if (frames.isEmpty) throw ArgumentError.value(frames, 'frames', 'is empty');
  RangeError.checkValueInInterval(fps, 1, CardRecorder.maxFps, 'fps');
  final job = _EncodeJob(
    frames: frames,
    frameMs: (1000 / fps).round(),
    format: format,
    background: background?.toARGB32(),
    dither: dither,
  );
  return compute(_encode, job, debugLabel: 'tilt_shine_card_export');
}

class _EncodeJob {
  const _EncodeJob({
    required this.frames,
    required this.frameMs,
    required this.format,
    required this.background,
    required this.dither,
  });

  final List<CardFrame> frames;
  final int frameMs;
  final CardAnimationFormat format;
  final int? background;
  final bool dither;
}

Uint8List _encode(_EncodeJob job) {
  final first = job.frames.first;
  img.Image? animation;
  for (final f in job.frames) {
    if (f.width != first.width || f.height != first.height) {
      throw ArgumentError('All frames must have the same size.');
    }
    final pixels = job.background == null
        ? f.rgba
        : _onBackground(f.rgba, job.background!);
    final frame = img.Image.fromBytes(
      width: f.width,
      height: f.height,
      bytes: pixels.buffer,
      bytesOffset: pixels.offsetInBytes,
      numChannels: 4,
      order: img.ChannelOrder.rgba,
    )..frameDuration = job.frameMs;
    if (animation == null) {
      animation = frame;
    } else {
      animation.addFrame(frame);
    }
  }
  switch (job.format) {
    case CardAnimationFormat.gif:
      return img.encodeGif(
        animation!,
        dither: job.dither
            ? img.DitherKernel.floydSteinberg
            : img.DitherKernel.none,
      );
    case CardAnimationFormat.apng:
      return img.encodePng(animation!);
  }
}

/// Composites straight RGBA [rgba] over an opaque ARGB [background].
Uint8List _onBackground(Uint8List rgba, int background) {
  final br = (background >> 16) & 0xFF;
  final bg = (background >> 8) & 0xFF;
  final bb = background & 0xFF;
  final out = Uint8List(rgba.length);
  for (var i = 0; i < rgba.length; i += 4) {
    final a = rgba[i + 3];
    final ia = 255 - a;
    out[i] = (rgba[i] * a + br * ia + 127) ~/ 255;
    out[i + 1] = (rgba[i + 1] * a + bg * ia + 127) ~/ 255;
    out[i + 2] = (rgba[i + 2] * a + bb * ia + 127) ~/ 255;
    out[i + 3] = 255;
  }
  return out;
}
