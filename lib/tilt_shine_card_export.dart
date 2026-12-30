/// Animated GIF, animated PNG and video (MP4) export for tilt_shine_card.
///
/// Video needs an encoder: `widget_motion_export_mp4` on Android, iOS and
/// macOS, or `widget_motion_export_web_mp4` in browsers. Pass it to
/// `recordVideo`.
///
/// For the share sheet, import `package:tilt_shine_card_export/share.dart`
/// instead; it includes everything in this library.
library;

export 'package:widget_motion_export/widget_motion_export.dart'
    show MotionVideoEncoder;

export 'src/card_canvas.dart' show CardCanvas;
export 'src/card_motion.dart' show CardMotion, CardPose;
export 'src/card_recorder.dart'
    show
        CardAnimationFormat,
        CardFrame,
        CardRecorder,
        CardRecordingCancelled,
        encodeFrames;
export 'src/card_recording.dart' show CardRecording;
export 'src/record_extension.dart' show TiltShineExport;
