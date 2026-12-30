import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:widget_motion_export/widget_motion_export.dart'
    show MotionVideoEncoder;

import 'capture/card_camera.dart';
import 'capture/offscreen_camera.dart';
import 'card_canvas.dart';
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
/// result as an animated GIF, animated PNG or, with a [MotionVideoEncoder],
/// video such as MP4.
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
/// app in the foreground. To record a card that is not on screen, use
/// [CardRecorder.offscreen].
///
/// Pass a [CardCanvas], such as [CardCanvas.story], to get a picture of an
/// exact size with the card centred on it.
///
/// Only one recording at a time can move a given card, whichever
/// [CardRecorder] or extension method started it. Starting another throws a
/// [StateError]. The card is free again as soon as its frames are captured,
/// while they are still being encoded.
class CardRecorder {
  /// Creates a recorder for the card driven by [controller].
  ///
  /// [maxFrames] limits how many frames one recording may hold, to bound
  /// memory; see [estimateMemory]. [recordVideo] holds one frame at a time
  /// and ignores it. [frameTimeout] is how long to wait for
  /// the card to be repainted after each pose change before failing with a
  /// [TimeoutException], for example because the app went to the
  /// background.
  ///
  /// [waitForFrame] waits until the card has been repainted after each pose
  /// change. The default waits for the next frame; tests can replace it.
  CardRecorder(
    TiltShineController controller, {
    this.maxFrames = defaultMaxFrames,
    this.frameTimeout = const Duration(seconds: 2),
    Future<void> Function()? waitForFrame,
  }) : _camera = ScreenCamera(
         controller,
         waitForFrame ?? _nextFrame,
         frameTimeout,
       ) {
    _checkLimits();
  }

  /// Creates a recorder for a card that is never shown.
  ///
  /// ```dart
  /// final recorder = CardRecorder.offscreen(
  ///   size: const Size(240, 340),
  ///   builder: (controller) => TiltShineCard(
  ///     controller: controller,
  ///     shine: const ShineConfig.gold(),
  ///     child: const MyCard(),
  ///   ),
  /// );
  /// final gif = await recorder.recordGif(motion: CardMotion.spin());
  /// ```
  ///
  /// The app can show anything meanwhile, and recording does not wait for
  /// the screen's frames, so it is usually faster than for a card on screen.
  /// Keep the app in the foreground: some platforms do not render in the
  /// background.
  ///
  /// [builder] must give the controller it gets to its [TiltShineCard], which
  /// is laid out [size] large. It is called twice for each recording, the
  /// first time to load the card's shaders and images. Images in [Image]
  /// widgets, decorations and shine textures are waited for; if they take
  /// longer than [loadTimeout], recording throws a [TimeoutException]. For
  /// images loaded in other ways, for example by a [CustomPainter], load
  /// them before recording. The content of the card stands still while it is
  /// recorded: animations of its own do not run.
  ///
  /// The card is not below your app's widgets. Pass a [context] to give it
  /// the themes, default text style and text direction there, or add what it
  /// needs in [builder]. The text scale is always 1, so that a recording
  /// looks the same on every device.
  ///
  /// [controller] can set the pose that recordings start from.
  CardRecorder.offscreen({
    required Widget Function(TiltShineController controller) builder,
    required Size size,
    BuildContext? context,
    this.maxFrames = defaultMaxFrames,
    Duration loadTimeout = const Duration(seconds: 10),
  }) : frameTimeout = const Duration(seconds: 2),
       _camera = OffscreenCamera(
         builder: builder,
         size: size,
         context: context,
         loadTimeout: loadTimeout,
       ) {
    _checkLimits();
  }

  void _checkLimits() {
    if (maxFrames < 1) {
      throw RangeError.range(maxFrames, 1, null, 'maxFrames');
    }
    if (frameTimeout <= Duration.zero) {
      throw ArgumentError.value(frameTimeout, 'frameTimeout', 'must be > 0');
    }
  }

  /// The card's controller.
  TiltShineController get controller => _camera.controller;

  /// The most frames one recording may hold.
  final int maxFrames;

  /// How long to wait for each frame of a card on screen before giving up.
  final Duration frameTimeout;

  final CardCamera _camera;

  /// The default [maxFrames]: 10 s at 20 fps. At the default pixel ratio a
  /// frame is roughly 0.5 to 1.5 MB of raw pixels; see [estimateMemory].
  static const int defaultMaxFrames = 200;

  /// The most frames per second a GIF, APNG or [recordFrames] recording may
  /// use. GIF frame delays are in hundredths of a second, and many viewers
  /// slow down anything faster. Video allows [maxVideoFps].
  static const int maxFps = 50;

  /// The most frames per second [recordVideo] may use.
  static const int maxVideoFps = 60;

  // The recorder currently moving each card. An Expando holds the
  // controller weakly, so a forgotten controller is not kept alive.
  static final Expando<CardRecorder> _activeRecorders = Expando(
    'tilt_shine_card_export recording',
  );

  bool _busy = false;
  Completer<void>? _cancelled;

  /// Whether a recording is in progress, including encoding.
  bool get isRecording => _busy;

  /// Stops the current recording, while capturing or encoding. The pending
  /// call throws [CardRecordingCancelled] and the card returns to where it
  /// was. Does nothing if no recording is in progress.
  void cancel() {
    final cancelled = _cancelled;
    if (cancelled != null && !cancelled.isCompleted) cancelled.complete();
  }

  /// Approximate peak memory, in bytes, of recording a card of logical
  /// [cardSize] as [format], from capture to the finished file.
  ///
  /// Frames include the default capture padding: about 16% of the card's
  /// longer side on every edge, room for perspective and a shadow. With a
  /// [canvas], they have its size instead. With `F`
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
  ///
  /// This does not apply to [recordVideo], which passes each frame to the
  /// encoder and drops it: it needs a few frames and the finished file,
  /// however long the recording.
  static int estimateMemory({
    required Size cardSize,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    CardCanvas? canvas,
    CardAnimationFormat format = CardAnimationFormat.gif,
  }) {
    _checkTiming(duration, fps);
    final pad = cardSize.longestSide * 0.16 * 2;
    final pixels = canvas != null
        ? canvas.width * canvas.height
        : ((cardSize.width + pad) * pixelRatio).ceil() *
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

  static void _checkTiming(Duration duration, int fps, [int max = maxFps]) {
    RangeError.checkValueInInterval(fps, 1, max, 'fps');
    if (duration <= Duration.zero) {
      throw ArgumentError.value(duration, 'duration', 'must be > 0');
    }
  }

  void _begin() {
    if (_busy) throw StateError('This recorder is already recording.');
    _busy = true;
    _cancelled = Completer();
  }

  void _end() {
    _busy = false;
    _cancelled = null;
  }

  void _throwIfCancelled() {
    if (_cancelled?.isCompleted ?? false) {
      throw const CardRecordingCancelled();
    }
  }

  /// Captures the frames of [motion] without encoding them.
  ///
  /// Throws an [ArgumentError] if [fps] is not between 1 and [maxFps], if
  /// [duration] is not positive, or if the recording needs more than
  /// [maxFrames] frames. Throws a [StateError] if another recording is
  /// moving the same card, and a [TimeoutException] if a frame takes longer
  /// than [frameTimeout].
  ///
  /// [pixelRatio] is the resolution, in pixels per logical pixel of the
  /// card, and [padding] the space around it, by default enough for its
  /// perspective and shadow. With a [canvas], which sets both, they are not
  /// used, and every frame has the size of the canvas.
  Future<List<CardFrame>> recordFrames({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    CardCanvas? canvas,
    ValueChanged<double>? onProgress,
  }) async {
    _checkCount(duration, fps);
    _begin();
    try {
      final frames = <CardFrame>[];
      await _capture(
        motion: motion ?? CardMotion.orbit(),
        count: frameCount(duration, fps),
        pixelRatio: pixelRatio,
        padding: padding,
        canvas: canvas,
        onProgress: onProgress,
        captureShare: 1,
        addFrame: (image) async => frames.add(
          CardFrame(await _readRgba(image), image.width, image.height),
        ),
      );
      return frames;
    } finally {
      _end();
    }
  }

  /// The part of [onProgress] that capturing takes when recording a file.
  static const double _captureShare = 0.8;

  /// The part of [onProgress] that capturing and encoding frames takes when
  /// recording a video, before the encoder finishes the file.
  static const double _videoShare = 0.95;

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

  /// Captures [count] frames of [motion]. [addFrame] borrows each image.
  Future<void> _capture({
    required CardMotion motion,
    required int count,
    required double pixelRatio,
    required EdgeInsets? padding,
    required CardCanvas? canvas,
    required ValueChanged<double>? onProgress,
    required double captureShare,
    required Future<void> Function(ui.Image image) addFrame,
    Color? background,
  }) async {
    canvas?.validate();
    if (_activeRecorders[controller] != null) {
      throw StateError(
        'Another recording is already moving this card. Wait for it to '
        'finish or cancel it first.',
      );
    }
    _activeRecorders[controller] = this;
    final startTilt = controller.tilt;
    final startSpin = controller.spin;
    final wasFrozen = controller.isFrozen;

    controller.freeze();
    try {
      await _camera.open(
        pixelRatio: pixelRatio,
        canvas: canvas,
        cancelled: _cancelled!.future,
      );
      var scale = pixelRatio;
      for (var i = 0; i < count; i++) {
        _throwIfCancelled();
        final pose = motion.poseAt(i / count);
        controller
          ..setTilt(pose.tilt, animate: false)
          ..spinTo(startSpin + pose.spin, animate: false);
        await _camera.settle();
        // Do not capture a frame that would be thrown away.
        _throwIfCancelled();
        if (i == 0 && canvas != null) {
          scale = canvas.pixelRatioFor(await _camera.measure());
        }
        var image = await _camera.capture(
          pixelRatio: scale,
          padding: canvas == null ? padding : null,
        );
        try {
          if (canvas != null || background != null) {
            final card = image;
            image = await composeCard(
              card,
              canvas: canvas,
              background: background,
            );
            card.dispose();
          }
          await addFrame(image);
        } finally {
          image.dispose();
        }
        onProgress?.call((i + 1) / count * captureShare);
      }
      _throwIfCancelled();
    } finally {
      _activeRecorders[controller] = null;
      _camera.close();
      controller
        ..setTilt(startTilt, animate: false)
        ..spinTo(startSpin, animate: false);
      if (!wasFrozen) controller.unfreeze(reset: false);
    }
  }

  /// The pixels of [image], which the caller may modify.
  static Future<Uint8List> _readRgba(ui.Image image) async {
    final data = await image.toByteData(
      format: ui.ImageByteFormat.rawStraightRgba,
    );
    if (data == null) throw StateError('Could not read a frame.');
    return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
  }

  /// Captures one picture of the card as a PNG, in [pose], or as it is.
  ///
  /// PNG keeps transparency; [background] fills it. See [recordFrames] for
  /// [pixelRatio], [padding] and [canvas], and for the errors.
  ///
  /// ```dart
  /// final png = await CardRecorder(controller).capturePng(
  ///   pose: const CardPose(tilt: Offset(-0.5, 0.3)),
  ///   canvas: CardCanvas.square,
  ///   background: Colors.black,
  /// );
  /// ```
  Future<Uint8List> capturePng({
    CardPose? pose,
    double pixelRatio = 3,
    EdgeInsets? padding,
    CardCanvas? canvas,
    Color? background,
  }) async {
    _begin();
    try {
      final still = pose ?? CardPose(tilt: controller.tilt);
      late final Uint8List png;
      await _capture(
        motion: CardMotion((_) => still),
        count: 1,
        pixelRatio: pixelRatio,
        padding: padding,
        canvas: canvas,
        background: background,
        onProgress: null,
        captureShare: 1,
        addFrame: (image) async {
          final data = await image.toByteData(format: ui.ImageByteFormat.png);
          if (data == null) throw StateError('Could not encode the PNG.');
          png = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
        },
      );
      return png;
    } finally {
      _end();
    }
  }

  Future<Uint8List> _record({
    required CardMotion? motion,
    required Duration duration,
    required int fps,
    required double pixelRatio,
    required EdgeInsets? padding,
    required CardCanvas? canvas,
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
        motion: motion ?? CardMotion.orbit(),
        count: frameCount(duration, fps),
        pixelRatio: pixelRatio,
        padding: padding,
        canvas: canvas,
        onProgress: onProgress,
        captureShare: _captureShare,
        addFrame: (image) async =>
            store.add(await _readRgba(image), image.width, image.height),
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
    CardCanvas? canvas,
    Color background = const Color(0xFFFFFFFF),
    bool dither = true,
    ValueChanged<double>? onProgress,
  }) => _record(
    motion: motion,
    duration: duration,
    fps: fps,
    pixelRatio: pixelRatio,
    padding: padding,
    canvas: canvas,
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
    CardCanvas? canvas,
    Color? background,
    ValueChanged<double>? onProgress,
  }) => _record(
    motion: motion,
    duration: duration,
    fps: fps,
    pixelRatio: pixelRatio,
    padding: padding,
    canvas: canvas,
    onProgress: onProgress,
    format: CardAnimationFormat.apng,
    background: background,
    dither: false,
  );

  /// Records [motion] as a video, encoded by [encoder].
  ///
  /// This package has no video encoder of its own, because video needs
  /// platform code. For MP4, pass `Mp4VideoEncoder()` from
  /// `widget_motion_export_mp4` (Android, iOS and macOS) or
  /// `WebMp4VideoEncoder()` from `widget_motion_export_web_mp4` (browsers),
  /// or your own [MotionVideoEncoder]. Use a new encoder for each recording.
  ///
  /// ```dart
  /// final mp4 = await CardRecorder(controller).recordVideo(
  ///   encoder: Mp4VideoEncoder(),
  ///   motion: CardMotion.spin(),
  /// );
  /// ```
  ///
  /// Each frame goes to [encoder] as soon as it is captured, so only one is
  /// in memory at a time and [maxFrames] does not apply. The card waits for
  /// the encoder: a slow one makes recording take longer, but drops no
  /// frames. Video has no transparency, so frames are placed on
  /// [background].
  ///
  /// [fps] may be up to [maxVideoFps]. Apart from that, throws as described
  /// for [recordFrames], and with whatever error [encoder] throws, for
  /// example when the platform cannot encode. Throws a [StateError] if the
  /// card changes size while it is recorded. If recording fails or is
  /// cancelled, the encoder is cancelled too.
  Future<Uint8List> recordVideo({
    required MotionVideoEncoder encoder,
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 30,
    double pixelRatio = 2,
    EdgeInsets? padding,
    CardCanvas? canvas,
    Color background = const Color(0xFFFFFFFF),
    ValueChanged<double>? onProgress,
  }) async {
    _checkTiming(duration, fps, maxVideoFps);
    _begin();
    var started = false;
    var finishing = false;
    try {
      final backgroundArgb = background.toARGB32();
      var added = 0;
      int? videoWidth;
      int? videoHeight;
      await _capture(
        motion: motion ?? CardMotion.orbit(),
        count: frameCount(duration, fps),
        pixelRatio: pixelRatio,
        padding: padding,
        canvas: canvas,
        onProgress: onProgress,
        captureShare: _videoShare,
        addFrame: (image) async {
          final ui.Image(:width, :height) = image;
          if (!started) {
            started = true;
            videoWidth = width;
            videoHeight = height;
            await encoder.start(
              width: width,
              height: height,
              fps: fps,
              totalFrames: frameCount(duration, fps),
            );
            _throwIfCancelled();
          } else if (width != videoWidth || height != videoHeight) {
            throw StateError(
              'The card changed size while it was recorded, from '
              '${videoWidth}x$videoHeight to ${width}x$height pixels.',
            );
          }
          final rgba = await _readRgba(image);
          compositeOver(rgba, backgroundArgb, rgba);
          await encoder.addFrame(
            rgba,
            Duration(microseconds: (added++ * 1e6 / fps).round()),
          );
        },
      );
      finishing = true;
      final bytes = await encoder.finish();
      // Finishing cannot be interrupted; drop its result.
      _throwIfCancelled();
      onProgress?.call(1);
      return bytes;
    } catch (_) {
      if (started && !finishing) {
        try {
          await encoder.cancel();
        } catch (_) {
          // The recording's own error matters more.
        }
      }
      rethrow;
    } finally {
      _end();
    }
  }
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
