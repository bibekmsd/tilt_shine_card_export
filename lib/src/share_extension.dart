import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart';
import 'package:share_plus/share_plus.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:widget_motion_export/widget_motion_export.dart'
    show MotionVideoEncoder;

import 'card_canvas.dart';
import 'card_motion.dart';
import 'card_recorder.dart';
import 'card_recording.dart';

/// Share methods on [TiltShineController].
///
/// ```dart
/// import 'package:tilt_shine_card_export/share.dart';
///
/// await controller.shareImage();
/// await controller.shareGif(motion: CardMotion.spin());
/// ```
///
/// ## `sharePositionOrigin`
///
/// Always pass the global rect of the widget that opened the share sheet,
/// for example `box.localToGlobal(Offset.zero) & box.size`. It must be
/// non-empty and inside the app's view. On iPad the share sheet is a
/// popover anchored to it: with `share_plus` before 13.3, which apps on
/// Flutter before 3.38.1 get, a missing or `Rect.zero` origin, or one
/// outside the view, fails with a `PlatformException`. Before 12.0.1 it
/// could also crash iPhones on iOS 26. Newer versions fall back to the
/// centre of the screen.
extension TiltShineShare on TiltShineController {
  /// Opens the platform share sheet with a PNG of the card in its current
  /// perspective.
  ///
  /// With a [canvas], such as [CardCanvas.square], the picture has that size
  /// and [pixelRatio] and [padding] are not used. [background] fills what is
  /// transparent; apps that show no transparency often make it black.
  ///
  /// Pass [sharePositionOrigin], the area the share sheet points to; see
  /// [TiltShineShare] for why iPads need it.
  Future<ShareResult> shareImage({
    double pixelRatio = 3,
    EdgeInsets? padding,
    CardCanvas? canvas,
    Color? background,
    String fileName = 'card.png',
    String? text,
    String? subject,
    Rect? sharePositionOrigin,
  }) async {
    final png = canvas == null && background == null
        ? await capturePng(pixelRatio: pixelRatio, padding: padding)
        : await CardRecorder(this).capturePng(
            pixelRatio: pixelRatio,
            padding: padding,
            canvas: canvas,
            background: background,
          );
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
  ///
  /// Returns a [CardRecording]: [CardRecording.cancel] stops the recording,
  /// but not a share sheet that is already open. See
  /// [CardRecorder.recordGif] for the recording parameters and errors, and
  /// [CardRecorder.new] for [maxFrames] and [frameTimeout]. Pass
  /// [sharePositionOrigin] as for [shareImage].
  CardRecording<ShareResult> shareGif({
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 20,
    double pixelRatio = 1.5,
    EdgeInsets? padding,
    CardCanvas? canvas,
    Color background = const Color(0xFFFFFFFF),
    bool dither = true,
    int maxFrames = CardRecorder.defaultMaxFrames,
    Duration frameTimeout = const Duration(seconds: 2),
    String fileName = 'card.gif',
    String? text,
    String? subject,
    Rect? sharePositionOrigin,
    ValueChanged<double>? onProgress,
  }) {
    final recorder = CardRecorder(
      this,
      maxFrames: maxFrames,
      frameTimeout: frameTimeout,
    );
    return startCardRecording(recorder, () async {
      final gif = await recorder.recordGif(
        motion: motion,
        duration: duration,
        fps: fps,
        pixelRatio: pixelRatio,
        padding: padding,
        canvas: canvas,
        background: background,
        dither: dither,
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
    });
  }

  /// Records a video with [encoder] and opens the platform share sheet with
  /// it.
  ///
  /// Returns a [CardRecording], which can be cancelled as for [shareGif].
  /// See [CardRecorder.recordVideo] for the encoders, the recording
  /// parameters and errors, and [CardRecorder.new] for [frameTimeout]. Pass
  /// [sharePositionOrigin] as for [shareImage].
  CardRecording<ShareResult> shareVideo({
    required MotionVideoEncoder encoder,
    CardMotion? motion,
    Duration duration = const Duration(seconds: 2),
    int fps = 30,
    double pixelRatio = 2,
    EdgeInsets? padding,
    CardCanvas? canvas,
    Color background = const Color(0xFFFFFFFF),
    Duration frameTimeout = const Duration(seconds: 2),
    String fileName = 'card.mp4',
    String? text,
    String? subject,
    Rect? sharePositionOrigin,
    ValueChanged<double>? onProgress,
  }) {
    final recorder = CardRecorder(this, frameTimeout: frameTimeout);
    return startCardRecording(recorder, () async {
      final video = await recorder.recordVideo(
        encoder: encoder,
        motion: motion,
        duration: duration,
        fps: fps,
        pixelRatio: pixelRatio,
        padding: padding,
        canvas: canvas,
        background: background,
        onProgress: onProgress,
      );
      return _share(
        video,
        mimeType: encoder.mimeType,
        fileName: fileName,
        text: text,
        subject: subject,
        sharePositionOrigin: sharePositionOrigin,
      );
    });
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
