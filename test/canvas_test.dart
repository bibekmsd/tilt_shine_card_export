import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';

import 'support.dart';

List<int> _at(img.Image image, num x, num y) {
  final p = image.getPixel(x.toInt(), y.toInt());
  return [p.r.toInt(), p.g.toInt(), p.b.toInt(), p.a.toInt()];
}

/// The box around the pixels of [image] that are teal, the card's colour.
Rect _cardBounds(img.Image image) {
  Rect? box;
  for (final p in image) {
    if (p.r < 40 && p.g > 100 && p.b > 90 && p.a == 255) {
      final r = Rect.fromLTWH(p.x.toDouble(), p.y.toDouble(), 1, 1);
      box = box?.expandToInclude(r) ?? r;
    }
  }
  return box!;
}

Future<TiltShineController> _pumpCard(WidgetTester tester) async {
  final controller = TiltShineController();
  await pumpBare(
    tester,
    TiltShineCard(
      controller: controller,
      shine: ShineConfig.none,
      borderRadius: BorderRadius.zero,
      child: const ColoredBox(color: Colors.teal),
    ),
  );
  return controller;
}

void main() {
  group('CardCanvas', () {
    final presets = {
      CardCanvas.story: const Size(1080, 1920),
      CardCanvas.reel: const Size(1080, 1920),
      CardCanvas.square: const Size(1080, 1080),
      CardCanvas.portrait: const Size(1080, 1350),
      CardCanvas.landscape: const Size(1920, 1080),
      CardCanvas.linkPreview: const Size(1200, 630),
    };

    test('presets have even sizes and keep the card in the safe area', () {
      const card = Size(240, 340);
      for (final MapEntry(key: canvas, value: size) in presets.entries) {
        canvas.validate();
        expect(canvas.size, size);
        expect(canvas.width.isEven && canvas.height.isEven, isTrue);
        final rect = Rect.fromCenter(
          center: canvas.cardCenter,
          width: card.width * canvas.pixelRatioFor(card),
          height: card.height * canvas.pixelRatioFor(card),
        );
        final safe = canvas.safeArea.deflateRect(Offset.zero & size);
        expect(safe.expandToInclude(rect), safe, reason: '$canvas');
      }
    });

    test('scaled keeps the layout and even sizes', () {
      final half = CardCanvas.story.scaled(0.5);
      expect(half.size, const Size(540, 960));
      expect(half.cardCenter, CardCanvas.story.cardCenter / 2);
      final odd = CardCanvas.linkPreview.scaled(0.37);
      expect(odd.width.isEven && odd.height.isEven, isTrue);
    });

    test('compares by value', () {
      expect(CardCanvas.square.copyWith(), CardCanvas.square);
      expect(
        CardCanvas.square.copyWith(cardFraction: 0.5),
        isNot(CardCanvas.square),
      );
      expect(CardCanvas.story, isNot(CardCanvas.reel));
    });

    test('rejects impossible layouts', () {
      for (final canvas in const [
        CardCanvas(0, 100),
        CardCanvas(100, 100, cardFraction: 0),
        CardCanvas(100, 100, cardFraction: 1.1),
        CardCanvas(100, 100, safeArea: EdgeInsets.all(50)),
        CardCanvas(100, 100, safeArea: EdgeInsets.only(top: -1)),
      ]) {
        expect(canvas.validate, throwsArgumentError);
      }
    });

    test('counts in the memory estimate', () {
      int estimate(CardCanvas canvas) => CardRecorder.estimateMemory(
        cardSize: const Size(240, 340),
        canvas: canvas,
      );
      expect(
        estimate(CardCanvas.story) / estimate(CardCanvas.story.scaled(0.5)),
        closeTo(4, 0.01),
      );
    });
  });

  testWidgets('places the card in the middle of the safe area', (tester) async {
    final controller = await _pumpCard(tester); // 60 x 80
    const canvas = CardCanvas(
      200,
      300,
      safeArea: EdgeInsets.only(top: 20, bottom: 80),
      cardFraction: 0.5,
    );
    final result = await drive(
      tester,
      CardRecorder(
        controller,
      ).capturePng(canvas: canvas, background: const Color(0xFF102030)),
    );
    final image = img.decodePng(result.value!)!;
    expect((image.width, image.height), (200, 300));
    expect(_at(image, 0, 0), [0x10, 0x20, 0x30, 0xFF]);
    expect(_at(image, 199, 299), [0x10, 0x20, 0x30, 0xFF]);
    // 80 high in a safe area of 200 at 0.5: scaled by 1.25, to 75 x 100.
    final card = _cardBounds(image);
    expect(card.center.dx, closeTo(100, 1));
    expect(card.center.dy, closeTo(120, 1));
    expect(card.width, closeTo(75, 1.5));
    expect(card.height, closeTo(100, 1.5));
    expect(controller.isFrozen, isFalse);
  });

  testWidgets('a canvas without a background stays transparent', (
    tester,
  ) async {
    final controller = await _pumpCard(tester);
    final result = await drive(
      tester,
      CardRecorder(controller).capturePng(canvas: const CardCanvas(100, 100)),
    );
    expect(_at(img.decodePng(result.value!)!, 0, 0), [0, 0, 0, 0]);
  });

  testWidgets('a gradient goes over the background, below the card', (
    tester,
  ) async {
    final controller = await _pumpCard(tester);
    final result = await drive(
      tester,
      controller.recordGif(
        duration: const Duration(milliseconds: 200),
        fps: 10,
        dither: false,
        canvas: const CardCanvas(
          100,
          120,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFFF0000), Color(0xFF0000FF)],
          ),
        ),
      ),
    );
    final gif = img.decodeGif(result.value!)!;
    expect((gif.width, gif.height, gif.numFrames), (100, 120, 2));
    for (final frame in gif.frames) {
      final rgb = frame.convert(numChannels: 4);
      expect(_at(rgb, 50, 1)[0], greaterThan(200));
      expect(_at(rgb, 50, 118)[2], greaterThan(200));
      expect(_at(rgb, 50, 60)[1], greaterThan(100));
    }
  });

  testWidgets('capturePng takes a pose, and restores the card', (tester) async {
    final controller = await _pumpCard(tester);
    controller.setTilt(const Offset(0.4, 0), animate: false);
    await tester.pump();
    Future<img.Image> shoot(CardPose? pose) async => img.decodePng(
      (await drive(
        tester,
        CardRecorder(controller).capturePng(pixelRatio: 1, pose: pose),
      )).value!,
    )!;
    final asIs = await shoot(null);
    final flat = await shoot(const CardPose());
    final turned = await shoot(const CardPose(spin: 60));
    expect(_cardBounds(flat).size, const Size(60, 80));
    expect(_cardBounds(asIs).width, isNot(60));
    expect(_cardBounds(turned).width, lessThan(45));
    expect(controller.tilt, const Offset(0.4, 0));
    expect(controller.spin, 0);
  });

  testWidgets('a bad canvas fails before the card moves', (tester) async {
    final controller = await _pumpCard(tester);
    final recorder = CardRecorder(controller);
    final result = await drive(
      tester,
      recorder.recordFrames(canvas: const CardCanvas(0, 0)),
    );
    expect(result.error, isA<ArgumentError>());
    expect(recorder.isRecording, isFalse);
    expect(controller.isFrozen, isFalse);
  });
}
