import 'package:flutter/foundation.dart';

import 'package:flutter/painting.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';

import 'card_motion.dart';
import 'card_recorder.dart';
import 'card_recording.dart';

/// Recording methods on [TiltShineController].
///
/// ```dart
/// final gif = await controller.recordGif(motion: CardMotion.spin());
/// ```
///
/// Each call returns a [CardRecording]: await it, or keep it to cancel.
/// For the share sheet, import `package:tilt_shine_card_export/share.dart`.
extension TiltShineExport on TiltShineController {
  /// Records the card as an animated GIF. See [CardRecorder.recordGif] for the
  /// parameters and errors, and [CardRecorder.new] for [maxFrames] and
  /// [frameTimeout].
  CardRecording<Uint8List> recordGif({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    Color background = const Color(0xFFFFFFFF),
    bool dither = true,
    int maxFrames = CardRecorder.defaultMaxFrames,
    Duration frameTimeout = const Duration(seconds: 2),
    ValueChanged<double>? onProgress,
  }) {
    final recorder = CardRecorder(
      this,
      maxFrames: maxFrames,
      frameTimeout: frameTimeout,
    );
    return startCardRecording(
      recorder,
      () => recorder.recordGif(
        motion: motion,
        duration: duration,
        fps: fps,
        pixelRatio: pixelRatio,
        padding: padding,
        background: background,
        dither: dither,
        onProgress: onProgress,
      ),
    );
  }

  /// Records the card as an animated PNG. See [CardRecorder.recordApng] for the
  /// parameters and errors, and [CardRecorder.new] for [maxFrames] and
  /// [frameTimeout].
  CardRecording<Uint8List> recordApng({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    Color? background,
    int maxFrames = CardRecorder.defaultMaxFrames,
    Duration frameTimeout = const Duration(seconds: 2),
    ValueChanged<double>? onProgress,
  }) {
    final recorder = CardRecorder(
      this,
      maxFrames: maxFrames,
      frameTimeout: frameTimeout,
    );
    return startCardRecording(
      recorder,
      () => recorder.recordApng(
        motion: motion,
        duration: duration,
        fps: fps,
        pixelRatio: pixelRatio,
        padding: padding,
        background: background,
        onProgress: onProgress,
      ),
    );
  }
}
