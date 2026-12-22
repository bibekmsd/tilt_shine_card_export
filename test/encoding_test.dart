import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export/src/encoding/animation_encoder.dart';
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';

import 'support.dart';

List<CardFrame> _frames(int count, {int size = 4}) => [
  for (var i = 0; i < count; i++)
    CardFrame(
      Uint8List(size * size * 4)..fillRange(0, size * size * 4, (i * 7) % 256),
      size,
      size,
    ),
];

void main() {
  group('frame timing', () {
    test('delays add up to the exact duration', () {
      expect(frameDelays(6, 30, 100), [3, 4, 3, 3, 4, 3]);
      for (var fps = 1; fps <= CardRecorder.maxFps; fps++) {
        final cs = frameDelays(fps * 3, fps, 100);
        expect(cs.reduce((a, b) => a + b), 300, reason: '$fps fps');
        // GIF viewers slow down delays under 2 cs.
        expect(cs.every((d) => d >= 2), isTrue, reason: '$fps fps');
        final ms = frameDelays(fps * 3, fps, 1000);
        expect(ms.reduce((a, b) => a + b), 3000, reason: '$fps fps');
      }
    });

    for (final fps in [30, 24, 15]) {
      test('a 1 s GIF at $fps fps lasts exactly 100 cs', () async {
        final gif = await encodeFrames(
          _frames(fps),
          fps: fps,
          background: Colors.white,
        );
        final delays = gifDelays(gif);
        expect(delays, hasLength(fps));
        expect(delays.reduce((a, b) => a + b), 100);
      });

      test('a 1 s APNG at $fps fps lasts exactly 1000 ms', () async {
        final png = await encodeFrames(
          _frames(fps),
          fps: fps,
          format: CardAnimationFormat.apng,
        );
        final delays = apngDelays(png);
        expect(delays, hasLength(fps));
        expect(delays.every((d) => d.$2 == 1000), isTrue);
        expect(delays.map((d) => d.$1).reduce((a, b) => a + b), 1000);
      });
    }

    test('30 fps alternates 3 and 4 cs', () async {
      final gif = await encodeFrames(_frames(30), fps: 30);
      expect(gifDelays(gif).take(6), [3, 4, 3, 3, 4, 3]);
    });
  });

  group('encodeFrames', () {
    test('does not modify the frames', () async {
      final frames = [
        CardFrame(Uint8List.fromList([255, 0, 0, 128, 0, 0, 255, 0]), 2, 1),
      ];
      final before = Uint8List.fromList(frames.first.rgba);
      await encodeFrames(frames, fps: 10, background: Colors.white);
      expect(frames.first.rgba, before);
    });

    test('rejects frames of different sizes and empty lists', () async {
      await expectLater(
        encodeFrames([..._frames(1), ..._frames(1, size: 2)], fps: 10),
        throwsArgumentError,
      );
      await expectLater(encodeFrames(const [], fps: 10), throwsArgumentError);
    });

    test('a single frame makes a still image', () async {
      final png = await encodeFrames(
        _frames(1),
        fps: 10,
        format: CardAnimationFormat.apng,
      );
      expect(apngDelays(png), isEmpty);
      expect(img.decodePng(png)!.width, 4);
    });
  });

  group('recorded files', () {
    // Left half red, right half blue, flat for the whole recording.
    Widget twoColourCard(TiltShineController controller) => TiltShineCard(
      controller: controller,
      shine: ShineConfig.none,
      borderRadius: BorderRadius.zero,
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: ColoredBox(color: Color(0xFFFF0000))),
          Expanded(child: ColoredBox(color: Color(0xFF0000FF))),
        ],
      ),
    );

    void expectColour(img.Image frame, int x, int y, List<int> rgba) {
      final p = frame.getPixel(x, y);
      final actual = [p.r, p.g, p.b, p.a].map((c) => c.toInt()).toList();
      for (var c = 0; c < 4; c++) {
        expect(
          (actual[c] - rgba[c]).abs(),
          lessThanOrEqualTo(12),
          reason: 'pixel ($x, $y) is $actual, expected about $rgba',
        );
      }
    }

    for (final format in CardAnimationFormat.values) {
      testWidgets('$format frames show the card', (tester) async {
        final controller = TiltShineController();
        await pumpBare(tester, twoColourCard(controller));
        final recording = format == CardAnimationFormat.gif
            ? controller.recordGif(
                motion: CardMotion.sway(amplitude: 0),
                duration: const Duration(milliseconds: 200),
                fps: 10,
                pixelRatio: 1,
                padding: const EdgeInsets.all(10),
                background: const Color(0xFF00FF00),
              )
            : controller.recordApng(
                motion: CardMotion.sway(amplitude: 0),
                duration: const Duration(milliseconds: 200),
                fps: 10,
                pixelRatio: 1,
                padding: const EdgeInsets.all(10),
              );
        final result = await drive(tester, recording);
        expect(result.error, isNull);
        final bytes = result.value!;
        final animation = format == CardAnimationFormat.gif
            ? img.decodeGif(bytes)!
            : img.decodePng(bytes)!;
        expect(animation.numFrames, 2);
        for (final frame in animation.frames) {
          // 60x80 card with 10 px padding on every side.
          expect((frame.width, frame.height), (80, 100));
          expectColour(frame, 25, 50, [255, 0, 0, 255]);
          expectColour(frame, 55, 50, [0, 0, 255, 255]);
          // The padding is the GIF background, or transparent in APNG.
          expectColour(
            frame,
            3,
            3,
            format == CardAnimationFormat.gif ? [0, 255, 0, 255] : [0, 0, 0, 0],
          );
        }
      });
    }

    testWidgets('progress only grows and ends at 1', (tester) async {
      final controller = TiltShineController();
      await pumpBare(tester, twoColourCard(controller));
      for (final format in CardAnimationFormat.values) {
        final progress = <double>[];
        final recording = format == CardAnimationFormat.gif
            ? controller.recordGif(
                duration: const Duration(milliseconds: 500),
                fps: 10,
                pixelRatio: 1,
                onProgress: progress.add,
              )
            : controller.recordApng(
                duration: const Duration(milliseconds: 500),
                fps: 10,
                pixelRatio: 1,
                onProgress: progress.add,
              );
        final result = await drive(tester, recording);
        expect(result.error, isNull);
        expect(progress, isNotEmpty);
        for (var i = 1; i < progress.length; i++) {
          expect(
            progress[i],
            greaterThanOrEqualTo(progress[i - 1]),
            reason: '$format: $progress',
          );
        }
        expect(progress.first, greaterThan(0));
        expect(progress.last, 1);
      }

      final frames = <double>[];
      final recorder = CardRecorder(controller);
      final result = await drive(
        tester,
        recorder.recordFrames(
          duration: const Duration(milliseconds: 300),
          fps: 10,
          pixelRatio: 1,
          onProgress: frames.add,
        ),
      );
      expect(result.error, isNull);
      expect(frames, [closeTo(1 / 3, 1e-9), closeTo(2 / 3, 1e-9), 1]);
    });
  });
}
