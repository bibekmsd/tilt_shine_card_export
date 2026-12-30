/// Share tilt_shine_card cards through the platform share sheet.
///
/// Includes everything in `tilt_shine_card_export.dart`, plus
/// `shareImage()`, `shareGif()` and `shareVideo()` on `TiltShineController`.
/// This is a separate library so apps that only record do not pull in
/// `share_plus`.
library;

export 'package:share_plus/share_plus.dart' show ShareResult, ShareResultStatus;

export 'src/share_extension.dart' show TiltShineShare;
export 'tilt_shine_card_export.dart';
