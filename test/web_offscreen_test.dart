// Records an off-screen card to MP4 with the browser's encoder:
//   flutter test --platform chrome test/web_offscreen_test.dart
//
// Not in web_video_test.dart because with --wasm, reading an image back
// never completes in the second widget test of a file (Flutter 3.44).
@TestOn('browser')
library;

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';
import 'package:widget_motion_export_web_mp4/widget_motion_export_web_mp4.dart';

void main() {
  testWidgets('records an off-screen card for a story', (tester) async {
    await tester.pumpWidget(const SizedBox());
    // `flutter test` leaves asset requests in the browser unanswered. Say
    // there are none; the card then uses gradients.
    tester.binding.defaultBinaryMessenger.setMockMessageHandler(
      'flutter/assets',
      (_) async => null,
    );
    final recorder = CardRecorder.offscreen(
      size: const Size(100, 140),
      builder: (controller) => TiltShineCard(
        controller: controller,
        shine: const ShineConfig.holographic(),
        child: const ColoredBox(color: Color(0xFFE61414)),
      ),
    );
    const canvas = CardCanvas(180, 320);
    await tester.runAsync(() async {
      if (!await WebMp4VideoEncoder.canEncode(width: 180, height: 320)) {
        markTestSkipped('No WebCodecs H.264 encoder in this browser.');
        return;
      }
      final encoder = WebMp4VideoEncoder();
      final mp4 = await recorder.recordVideo(
        encoder: encoder,
        duration: const Duration(milliseconds: 500),
        canvas: canvas,
      );
      expect((encoder.encodedWidth, encoder.encodedHeight), (180, 320));
      expect(String.fromCharCodes(mp4, 4, 8), 'ftyp');
    });
  });
}
