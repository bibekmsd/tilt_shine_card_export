import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tilt_shine_card/tilt_shine_card.dart';
import 'package:tilt_shine_card_export_example/main.dart';

void main() {
  testWidgets('example builds', (tester) async {
    tester.view.physicalSize = const Size(800, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ExportExampleApp());
    expect(find.byType(TiltShineCard), findsOneWidget);
    expect(find.text('Record'), findsOneWidget);
  });
}
