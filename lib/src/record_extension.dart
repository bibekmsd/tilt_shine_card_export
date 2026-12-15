import 'package:flutter/foundation.dart';

import 'package:flutter/painting.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';

import 'card_motion.dart';
import 'card_recorder.dart';

/// Recording methods on [TiltShineController].
///
/// ```dart
/// final gif = await controller.recordGif(motion: CardMotion.spin());
/// ```
///
/// For the share sheet, import `package:tilt_shine_card_export/share.dart`.
extension TiltShineExport on TiltShineController {
  /// Records the card as an animated GIF. See [CardRecorder.recordGif].
  Future<Uint8List> recordGif({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    Color background = const Color(0xFFFFFFFF),
    ValueChanged<double>? onProgress,
  }) => CardRecorder(this).recordGif(
    motion: motion,
    duration: duration,
    fps: fps,
    pixelRatio: pixelRatio,
    padding: padding,
    background: background,
    onProgress: onProgress,
  );

  /// Records the card as an animated PNG. See [CardRecorder.recordApng].
  Future<Uint8List> recordApng({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    Color? background,
    ValueChanged<double>? onProgress,
  }) => CardRecorder(this).recordApng(
    motion: motion,
    duration: duration,
    fps: fps,
    pixelRatio: pixelRatio,
    padding: padding,
    background: background,
    onProgress: onProgress,
  );
}
