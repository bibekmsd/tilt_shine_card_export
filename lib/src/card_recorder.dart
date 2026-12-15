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
/// returns to where it was afterwards. The card must be on screen.
class CardRecorder {
  /// Creates a recorder for the card driven by [controller].
  ///
  /// [waitForFrame] waits until the card has been repainted after each pose
  /// change. The default waits for the next frame; tests can replace it.
  CardRecorder(this.controller, {Future<void> Function()? waitForFrame})
    : _waitForFrame = waitForFrame ?? _nextFrame;

  /// The card's controller.
  final TiltShineController controller;

  final Future<void> Function() _waitForFrame;

  bool _recording = false;
  bool _cancelRequested = false;

  /// The most frames one recording may hold (10 s at 20 fps), to bound
  /// memory on low-end devices. At the default size a frame is roughly
  /// 0.5 to 1.5 MB of raw pixels; see [estimateMemory].
  static const int maxFrames = 200;

  /// Whether a recording is in progress.
  bool get isRecording => _recording;

  /// Stops the current recording. The pending call throws
  /// [CardRecordingCancelled] and the card returns to where it was.
  void cancel() {
    if (_recording) _cancelRequested = true;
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

  /// Captures the frames of [motion] without encoding them.
  Future<List<CardFrame>> recordFrames({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    ValueChanged<double>? onProgress,
  }) async {
    assert(fps > 0 && fps <= 50, 'fps must be between 1 and 50');
    final m = motion ?? CardMotion.orbit();
    final count = frameCount(duration, fps);
    if (count > maxFrames) {
      throw ArgumentError(
        '$count frames requested; the maximum is $maxFrames. '
        'Shorten the duration or lower the fps.',
      );
    }
    if (_recording) {
      throw StateError('This recorder is already recording.');
    }
    _recording = true;
    _cancelRequested = false;
    final startTilt = controller.tilt;
    final startSpin = controller.spin;
    final wasFrozen = controller.isFrozen;
    final frames = <CardFrame>[];

    controller.freeze();
    try {
      for (var i = 0; i < count; i++) {
        if (_cancelRequested) throw const CardRecordingCancelled();
        final pose = m.poseAt(i / count);
        controller
          ..setTilt(pose.tilt, animate: false)
          ..spinTo(startSpin + pose.spin, animate: false);
        await _waitForFrame();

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
      if (_cancelRequested) throw const CardRecordingCancelled();
    } finally {
      _recording = false;
      _cancelRequested = false;
      controller
        ..setTilt(startTilt, animate: false)
        ..spinTo(startSpin, animate: false);
      if (!wasFrozen) controller.unfreeze(reset: false);
    }
    return frames;
  }

  /// Records [motion] as an animated GIF.
  ///
  /// GIF has no partial transparency, so frames are placed on [background].
  /// Encoding runs in a background isolate on native platforms.
  Future<Uint8List> recordGif({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    Color background = const Color(0xFFFFFFFF),
    bool dither = true,
    ValueChanged<double>? onProgress,
  }) async {
    final frames = await recordFrames(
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
      format: CardAnimationFormat.gif,
      background: background,
      dither: dither,
    );
    onProgress?.call(1);
    return bytes;
  }

  /// Records [motion] as an animated PNG (APNG). Unlike GIF it keeps full
  /// colour and soft transparency, so [background] is optional.
  Future<Uint8List> recordApng({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    Color? background,
    ValueChanged<double>? onProgress,
  }) async {
    final frames = await recordFrames(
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
      format: CardAnimationFormat.apng,
      background: background,
    );
    onProgress?.call(1);
    return bytes;
  }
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
Future<Uint8List> encodeFrames(
  List<CardFrame> frames, {
  required int fps,
  CardAnimationFormat format = CardAnimationFormat.gif,
  Color? background,
  bool dither = true,
}) {
  if (frames.isEmpty) throw ArgumentError.value(frames, 'frames', 'is empty');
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
