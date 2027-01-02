import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';

CardFrame _solid(int w, int h, List<int> rgba) {
  final bytes = Uint8List(w * h * 4);
  for (var i = 0; i < bytes.length; i += 4) {
    bytes.setRange(i, i + 4, rgba);
  }
  return CardFrame(bytes, w, h);
}

void main() {
  group('CardMotion', () {
    final presets = {
      'sway': CardMotion.sway(),
      'orbit': CardMotion.orbit(),
      'nod': CardMotion.nod(),
      'bounce': CardMotion.bounce(),
      'float': CardMotion.float(),
      'swing': CardMotion.swing(),
    };
    for (final e in presets.entries) {
      test('${e.key} loops seamlessly', () {
        final a = e.value.poseAt(0);
        final b = e.value.poseAt(1);
        expect((a.tilt - b.tilt).distance, lessThan(1e-9));
        expect(a.spin, closeTo(b.spin, 1e-9));
      });

      test('${e.key} stays within the tilt range and never jumps', () {
        var last = e.value.poseAt(0);
        for (var i = 1; i <= 400; i++) {
          final pose = e.value.poseAt(i / 400);
          expect(pose.tilt.dx.abs(), lessThanOrEqualTo(1));
          expect(pose.tilt.dy.abs(), lessThanOrEqualTo(1));
          expect((pose.tilt - last.tilt).distance, lessThan(0.05));
          expect((pose.spin - last.spin).abs(), lessThan(5));
          last = pose;
        }
      });
    }

    test('bounce shrinks with every bounce', () {
      final m = CardMotion.bounce(amplitude: 1, bounces: 3);
      final peaks = [
        for (var b = 0; b < 3; b++)
          [
            for (var i = 0; i <= 100; i++)
              m.poseAt((b + i / 100) / 3).tilt.dy.abs(),
          ].reduce((a, b) => a > b ? a : b),
      ];
      expect(peaks[0], greaterThan(peaks[1]));
      expect(peaks[1], greaterThan(peaks[2]));
      expect(peaks[2], greaterThan(0));
      expect(() => CardMotion.bounce(bounces: 0), throwsArgumentError);
    });

    test('swing reaches its angle on both sides', () {
      final m = CardMotion.swing(degrees: 30);
      expect(m.poseAt(0.25).spin, closeTo(30, 1e-9));
      expect(m.poseAt(0.75).spin, closeTo(-30, 1e-9));
    });

    test('spin turns', () {
      final m = CardMotion.spin(turns: 2);
      expect(m.poseAt(0.5).spin, 360);
      expect(m.poseAt(1).spin, 720);
    });

    test('orbit stays within its radius', () {
      final m = CardMotion.orbit(radius: 0.5);
      for (var t = 0.0; t < 1; t += 0.05) {
        expect(m.poseAt(t).tilt.distance, closeTo(0.5, 1e-9));
      }
    });
  });

  test('frameCount', () {
    expect(CardRecorder.frameCount(const Duration(seconds: 2), 20), 40);
    expect(CardRecorder.frameCount(Duration.zero, 20), 1);
  });

  test('encodes an animated GIF on a background', () async {
    final frames = [
      _solid(8, 6, [255, 0, 0, 255]),
      _solid(8, 6, [0, 0, 255, 0]), // fully transparent
    ];
    final gif = await encodeFrames(
      frames,
      fps: 20,
      background: const Color(0xFF00FF00),
      dither: false,
    );
    final decoded = img.decodeGif(gif)!;
    expect(decoded.numFrames, 2);
    expect(decoded.width, 8);
    expect(decoded.height, 6);
    expect(decoded.frames[0].frameDuration, 50);
    final p0 = decoded.frames[0].getPixel(1, 1);
    expect([p0.r, p0.g, p0.b], [255, 0, 0]);
    // Transparent pixels become the background.
    final p1 = decoded.frames[1].getPixel(1, 1);
    expect([p1.r, p1.g, p1.b], [0, 255, 0]);
  });

  test('encodes an animated PNG with transparency', () async {
    final frames = [
      _solid(4, 4, [255, 255, 255, 128]),
      _solid(4, 4, [0, 0, 0, 255]),
      _solid(4, 4, [10, 20, 30, 255]),
    ];
    final png = await encodeFrames(
      frames,
      fps: 10,
      format: CardAnimationFormat.apng,
    );
    final decoded = img.decodePng(png)!;
    expect(decoded.numFrames, 3);
    expect(decoded.frames[0].getPixel(0, 0).a, 128);
  });

  test('rejects frames of different sizes', () {
    expect(
      encodeFrames([
        _solid(2, 2, [0, 0, 0, 255]),
        _solid(3, 2, [0, 0, 0, 255]),
      ], fps: 10),
      throwsArgumentError,
    );
  });

  testWidgets('cancel stops recording and restores the card', (tester) async {
    final controller = TiltShineController();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(
          child: SizedBox(
            width: 80,
            height: 100,
            child: TiltShineCard(
              controller: controller,
              child: const ColoredBox(color: Colors.teal),
            ),
          ),
        ),
      ),
    );
    late CardRecorder recorder;
    var frames = 0;
    recorder = CardRecorder(
      controller,
      waitForFrame: () async {
        if (++frames == 3) recorder.cancel();
      },
    );
    Object? error;
    await tester.runAsync(() async {
      try {
        await recorder.recordFrames(fps: 10);
      } catch (e) {
        error = e;
      }
    });
    expect(error, isA<CardRecordingCancelled>());
    expect(frames, 3);
    expect(recorder.isRecording, isFalse);
    expect(controller.tilt, Offset.zero);
    expect(controller.isFrozen, isFalse);
  });

  test('limits frame count and estimates memory', () {
    final recorder = CardRecorder(TiltShineController());
    expect(
      () => recorder.recordFrames(duration: const Duration(seconds: 20)),
      throwsArgumentError,
    );
    // 40 frames of a 240x340 card at 1.5x with padding: about 56 MB of raw
    // frames, plus encoding.
    const size = Size(240, 340);
    final gif = CardRecorder.estimateMemory(cardSize: size);
    expect(gif, inInclusiveRange(80e6, 100e6));
    final apng = CardRecorder.estimateMemory(
      cardSize: size,
      format: CardAnimationFormat.apng,
    );
    expect(apng, inInclusiveRange(105e6, 130e6));
    // Twice the frames, about twice the memory.
    final longer = CardRecorder.estimateMemory(
      cardSize: size,
      duration: const Duration(seconds: 4),
    );
    expect(longer / gif, closeTo(2, 0.1));
  });

  testWidgets('records a card and restores it afterwards', (tester) async {
    final controller = TiltShineController();
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: Center(
            child: SizedBox(
              width: 120,
              height: 160,
              child: TiltShineCard(
                controller: controller,
                shine: const ShineConfig.holographic(useShader: false),
                child: const ColoredBox(color: Colors.indigo),
              ),
            ),
          ),
        ),
      ),
    );
    controller.setTilt(const Offset(0.2, 0.1), animate: false);
    await tester.pump();

    final poses = <CardPose>[];
    final recorder = CardRecorder(
      controller,
      waitForFrame: () async {
        poses.add(CardPose(tilt: controller.tilt, spin: controller.spin));
      },
    );
    var lastProgress = 0.0;
    final gif = await tester.runAsync(
      () => recorder.recordGif(
        motion: CardMotion.spin(),
        duration: const Duration(milliseconds: 400),
        fps: 10,
        pixelRatio: 1,
        onProgress: (p) => lastProgress = p,
      ),
    );

    expect(poses, hasLength(4));
    expect(poses[1].spin, 90);
    expect(poses[2].spin, 180);
    expect(lastProgress, 1);
    final decoded = img.decodeGif(gif!)!;
    expect(decoded.numFrames, 4);
    expect(decoded.width, greaterThan(120));

    // Back where it started, and input works again.
    expect(controller.tilt, const Offset(0.2, 0.1));
    expect(controller.spin, 0);
    expect(controller.isFrozen, isFalse);
  });
}
