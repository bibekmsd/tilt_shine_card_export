import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export_example/main.dart';

Future<void> _pumpApp(WidgetTester tester) async {
  tester.view.physicalSize = const Size(800, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const ExportExampleApp());
}

void main() {
  testWidgets('example builds', (tester) async {
    await _pumpApp(tester);
    expect(find.byType(TiltShineCard), findsOneWidget);
    expect(find.text('Record'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
  });

  testWidgets('a recording can be cancelled', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('Record'));
    // Let a frame or two be captured.
    for (var i = 0; i < 3; i++) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    for (var i = 0; i < 50 && find.text('Cancelled.').evaluate().isEmpty; i++) {
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
    }
    expect(find.text('Cancelled.'), findsOneWidget);
    expect(find.text('Cancel'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('records off-screen for a story', (tester) async {
    await _pumpApp(tester);
    await tester.tap(find.text('Story'));
    await tester.tap(find.text('Record off-screen'));
    await tester.pump();
    // One second is enough.
    await tester.tapAt(tester.getTopLeft(find.byType(Slider)));
    await tester.pump();
    // In real time: nothing here waits for a frame of the app.
    await tester.runAsync(() async {
      await tester.tap(find.text('Record'));
      for (var i = 0; i < 400; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 50));
        await tester.pump();
        if (find.textContaining('KB').evaluate().isNotEmpty) break;
      }
    });
    expect(find.textContaining('GIF ·'), findsOneWidget);
  });
}
