import 'package:flutter/foundation.dart';

import 'package:flutter/painting.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';

import 'card_motion.dart';
import 'card_recorder.dart';

/// Export and share methods on [TiltShineController].
///
/// ```dart
/// await controller.shareImage();
/// await controller.shareGif(motion: CardMotion.spin());
/// ```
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

  /// Opens the platform share sheet with a PNG of the card in its current
  /// perspective.
  ///
  /// On iPad, pass [sharePositionOrigin]: the area the share sheet points to.
  Future<ShareResult> shareImage({
    double pixelRatio = 3,
    EdgeInsets? padding,
    String fileName = 'card.png',
    String? text,
    String? subject,
    Rect? sharePositionOrigin,
  }) async {
    final png = await capturePng(pixelRatio: pixelRatio, padding: padding);
    return _share(
      png,
      mimeType: 'image/png',
      fileName: fileName,
      text: text,
      subject: subject,
      sharePositionOrigin: sharePositionOrigin,
    );
  }

  /// Records an animated GIF and opens the platform share sheet with it.
  Future<ShareResult> shareGif({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    Color background = const Color(0xFFFFFFFF),
    String fileName = 'card.gif',
    String? text,
    String? subject,
    Rect? sharePositionOrigin,
    ValueChanged<double>? onProgress,
  }) async {
    final gif = await recordGif(
      motion: motion,
      duration: duration,
      fps: fps,
      pixelRatio: pixelRatio,
      padding: padding,
      background: background,
      onProgress: onProgress,
    );
    return _share(
      gif,
      mimeType: 'image/gif',
      fileName: fileName,
      text: text,
      subject: subject,
      sharePositionOrigin: sharePositionOrigin,
    );
  }

  Future<ShareResult> _share(
    Uint8List bytes, {
    required String mimeType,
    required String fileName,
    String? text,
    String? subject,
    Rect? sharePositionOrigin,
  }) {
    return SharePlus.instance.share(
      ShareParams(
        files: [XFile.fromData(bytes, mimeType: mimeType, name: fileName)],
        fileNameOverrides: [fileName],
        text: text,
        subject: subject,
        sharePositionOrigin: sharePositionOrigin,
      ),
    );
  }
}
