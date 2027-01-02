// Renders the README and pub.dev media of tilt_shine_card_export, recorded
// with the package itself:
//
//   cd tool/media && flutter test
//
// Writes to doc/media/ and screenshots/ in the package root. Needs the
// tilt_shine_card repository checked out next to this one.
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart';
import 'package:tilt_shine_card_media/faces.dart';
import 'package:tilt_shine_card_media/studio.dart';

const _media = '../../doc/media';
const _screenshots = '../../screenshots';

void main() {
  testWidgets('export_modes.gif', (tester) async {
    const card = Size(124, 174);
    const fps = 15;
    const seconds = 2.4;
    await startStudio(tester, const Size(640, 290));
    final boundary = GlobalKey();
    final motions = <(String, String, CardMotion, ShineConfig, Widget)>[
      (
        'orbit',
        'CardMotion.orbit()',
        CardMotion.orbit(),
        const ShineConfig.gold(),
        const ShowcaseFace(
          name: 'Orbit',
          icon: Icons.track_changes,
          colors: [Color(0xFF2B2416), Color(0xFF0D0D0D)],
          accent: Color(0xFFE6C35C),
        ),
      ),
      (
        'sway',
        'CardMotion.sway()',
        CardMotion.sway(),
        const ShineConfig.silver(),
        const ShowcaseFace(
          name: 'Sway',
          icon: Icons.swap_horiz,
          colors: [Color(0xFF3A3F4B), Color(0xFF15171C)],
          accent: Color(0xFFDDE3EC),
        ),
      ),
      (
        'nod',
        'CardMotion.nod()',
        CardMotion.nod(),
        const ShineConfig(intensity: 0.6, alwaysVisible: true),
        const ShowcaseFace(
          name: 'Nod',
          icon: Icons.swap_vert,
          colors: [Color(0xFF0F4C5C), Color(0xFF1B2B3A)],
          accent: Color(0xFF9EE7F2),
        ),
      ),
      (
        'spin',
        'CardMotion.spin()',
        CardMotion.spin(tilt: 0.25),
        const ShineConfig.gold(),
        const ShowcaseFace(
          name: 'Spin',
          icon: Icons.threesixty,
          colors: [Color(0xFF2B2416), Color(0xFF0D0D0D)],
          accent: Color(0xFFE6C35C),
        ),
      ),
    ];
    final controllers = List.generate(4, (_) => TiltShineController());
    await tester.pumpWidget(
      stage(
        RepaintBoundary(
          key: boundary,
          child: ColoredBox(
            color: stageColor,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (var i = 0; i < 4; i++)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.fromSize(
                            size: card,
                            child: TiltShineCard(
                              controller: controllers[i],
                              tilt: const TiltConfig(maxAngle: 18),
                              shine: motions[i].$4,
                              shadow: const ShadowConfig(
                                blurRadius: 16,
                                maxShift: 8,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              back: i == 3
                                  ? const ShowcaseFace(
                                      name: 'Back',
                                      icon: Icons.flip,
                                      colors: [
                                        Color(0xFF1E1A12),
                                        Color(0xFF0D0D0D),
                                      ],
                                      accent: Color(0xFFE6C35C),
                                    )
                                  : null,
                              child: motions[i].$5,
                            ),
                          ),
                          const SizedBox(height: 22),
                          Caption(motions[i].$1, subtitle: motions[i].$2),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final frames = await captureLoop(
      tester,
      boundary,
      count: (fps * seconds).round(),
      pose: (t) {
        for (var i = 0; i < 4; i++) {
          // The same presets CardRecorder uses, at the same loop position.
          final pose = motions[i].$3.poseAt(t);
          controllers[i]
            ..setTilt(pose.tilt, animate: false)
            ..spinTo(pose.spin, animate: false);
        }
      },
    );
    final size = await writeGif(
      tester,
      '$_media/export_modes.gif',
      frames,
      fps: fps,
      dither: false,
    );
    debugPrint(
      'export_modes.gif ${frames.first.width}x${frames.first.height} '
      '${frames.length} frames @ $fps fps: ${size ~/ 1024} KB',
    );
    endStudio(tester);
  });

  testWidgets('new_motions.gif', (tester) async {
    const card = Size(124, 174);
    const fps = 15;
    const seconds = 3.0;
    await startStudio(tester, const Size(500, 290));
    final boundary = GlobalKey();
    final motions = <(String, CardMotion, ShineConfig, Widget)>[
      (
        'bounce',
        CardMotion.bounce(),
        const ShineConfig.silver(),
        const ShowcaseFace(
          name: 'Bounce',
          icon: Icons.sports_basketball,
          colors: [Color(0xFF7A3B12), Color(0xFF1D120B)],
          accent: Color(0xFFFFC48A),
        ),
      ),
      (
        'float',
        CardMotion.float(),
        const ShineConfig.holographic(intensity: 0.6),
        const ShowcaseFace(
          name: 'Float',
          icon: Icons.cloud,
          colors: [Color(0xFF3E4C9A), Color(0xFF151A3A)],
          accent: Color(0xFFC9D2FF),
        ),
      ),
      (
        'swing',
        CardMotion.swing(),
        const ShineConfig.gold(),
        const ShowcaseFace(
          name: 'Swing',
          icon: Icons.sync_alt,
          colors: [Color(0xFF2B2416), Color(0xFF0D0D0D)],
          accent: Color(0xFFE6C35C),
        ),
      ),
    ];
    final controllers = List.generate(
      motions.length,
      (_) => TiltShineController(),
    );
    await tester.pumpWidget(
      stage(
        RepaintBoundary(
          key: boundary,
          child: ColoredBox(
            color: stageColor,
            child: Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, m) in motions.indexed)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox.fromSize(
                            size: card,
                            child: TiltShineCard(
                              controller: controllers[i],
                              tilt: const TiltConfig(maxAngle: 20),
                              shine: m.$3,
                              shadow: const ShadowConfig(
                                blurRadius: 16,
                                maxShift: 8,
                              ),
                              borderRadius: BorderRadius.circular(12),
                              child: m.$4,
                            ),
                          ),
                          const SizedBox(height: 22),
                          Caption(m.$1, subtitle: 'CardMotion.${m.$1}()'),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    final frames = await captureLoop(
      tester,
      boundary,
      count: (fps * seconds).round(),
      pose: (t) {
        for (final (i, m) in motions.indexed) {
          final pose = m.$2.poseAt(t);
          controllers[i]
            ..setTilt(pose.tilt, animate: false)
            ..spinTo(pose.spin, animate: false);
        }
      },
    );
    final size = await writeGif(
      tester,
      '$_screenshots/new_motions.gif',
      frames,
      fps: fps,
      dither: false,
    );
    debugPrint('new_motions.gif: ${size ~/ 1024} KB');
    endStudio(tester);
  });

  testWidgets('transparency_apng_note.png', (tester) async {
    await startStudio(tester, const Size(760, 520));
    final controller = TiltShineController();
    final cardKey = GlobalKey();
    Widget recordedCard() => SizedBox(
      key: cardKey,
      width: 170,
      height: 238,
      child: TiltShineCard(
        controller: controller,
        shine: const ShineConfig.holographic(intensity: 0.6),
        shadow: const ShadowConfig(),
        borderRadius: BorderRadius.circular(16),
        child: const ShowcaseFace(
          name: 'Holo',
          icon: Icons.auto_awesome,
          colors: [Color(0xFF6C7BE0), Color(0xFFC9B8EC)],
          accent: Color(0xFFFFF3C4),
        ),
      ),
    );

    // Record one frame of each format with the package.
    await tester.pumpWidget(stage(Center(child: recordedCard())));
    final recorder = CardRecorder(controller);
    Future<List<int>> record(Future<List<int>> Function() start) async {
      late List<int> bytes;
      var done = false;
      start().then((b) {
        bytes = b;
        done = true;
      });
      while (!done) {
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 5)),
        );
      }
      return bytes;
    }

    final motion = CardMotion((t) => const CardPose(tilt: Offset(0.6, -0.4)));
    final apng = await record(
      () => recorder.recordApng(
        motion: motion,
        duration: const Duration(milliseconds: 100),
        fps: 10,
        pixelRatio: 2,
      ),
    );
    final gif = await record(
      () => recorder.recordGif(
        motion: motion,
        duration: const Duration(milliseconds: 100),
        fps: 10,
        pixelRatio: 2,
        background: const Color(0xFFF2F3F7),
      ),
    );

    // Show both side by side.
    final boundary = GlobalKey();
    final apngImage = MemoryImage(Uint8List.fromList(apng));
    final gifImage = MemoryImage(Uint8List.fromList(gif));
    Widget panel({
      required String title,
      required String subtitle,
      required ImageProvider image,
      required bool checkerboard,
    }) => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: CustomPaint(
            painter: checkerboard ? const _Checkerboard() : null,
            child: Container(
              width: 300,
              height: 360,
              color: checkerboard ? null : const Color(0xFFF2F3F7),
              alignment: Alignment.center,
              child: Image(image: image, width: 270, fit: BoxFit.contain),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Caption(title, subtitle: subtitle),
      ],
    );

    await tester.pumpWidget(
      stage(
        background: Colors.transparent,
        Center(
          child: RepaintBoundary(
            key: boundary,
            child: Container(
              padding: const EdgeInsets.fromLTRB(26, 26, 26, 22),
              decoration: BoxDecoration(
                color: stageColor,
                borderRadius: BorderRadius.circular(28),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  panel(
                    title: 'Animated PNG: transparent',
                    subtitle: 'recordApng()  ·  soft shadow kept',
                    image: apngImage,
                    checkerboard: true,
                  ),
                  const SizedBox(width: 26),
                  panel(
                    title: 'GIF: on a solid background',
                    subtitle: 'recordGif(background: ...)',
                    image: gifImage,
                    checkerboard: false,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      final context = tester.element(find.byKey(boundary));
      await precacheImage(apngImage, context);
      await precacheImage(gifImage, context);
    });
    await tester.pump();
    final size = await writePng(
      tester,
      '$_screenshots/transparency_apng_note.png',
      boundary,
      pixelRatio: 1.5,
    );
    debugPrint('transparency_apng_note.png: ${size ~/ 1024} KB');
    endStudio(tester);
  });
}

/// A light checkerboard, the usual sign of transparency.
class _Checkerboard extends CustomPainter {
  const _Checkerboard();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final dark = Paint()..color = const Color(0xFFDADDE3);
    const cell = 14.0;
    for (var y = 0; y * cell < size.height; y++) {
      for (var x = 0; x * cell < size.width; x++) {
        if ((x + y).isOdd) {
          canvas.drawRect(Rect.fromLTWH(x * cell, y * cell, cell, cell), dark);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Checkerboard oldDelegate) => false;
}
