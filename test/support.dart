import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

/// Runs [future], started in the test's fake-async zone, to completion:
/// pumps frames for the recorder to wait on, and gives the engine real time
/// for image readback and encoding. Returns the value or the error.
Future<({T? value, Object? error})> drive<T>(
  WidgetTester tester,
  Future<T> future,
) async {
  T? value;
  Object? error;
  var done = false;
  unawaited(
    future.then<void>(
      (v) {
        value = v;
        done = true;
      },
      onError: (Object e) {
        error = e;
        done = true;
      },
    ),
  );
  // A time and not a number of tries: encoding real video in the browser takes
  // several seconds on a slow CI machine.
  final waited = Stopwatch()..start();
  while (!done && waited.elapsed < const Duration(seconds: 60)) {
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 2)),
    );
  }
  expect(done, isTrue, reason: 'the recording did not finish');
  return (value: value, error: error);
}

/// Pumps [card] alone, [size] large, at the top left of the screen.
Future<void> pumpBare(WidgetTester tester, Widget card, {Size? size}) =>
    tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox.fromSize(
            size: size ?? const Size(60, 80),
            child: card,
          ),
        ),
      ),
    );

/// The delay of each frame of a GIF, in hundredths of a second.
List<int> gifDelays(Uint8List gif) {
  final delays = <int>[];
  var i = 6; // 'GIF89a'
  final flags = gif[i + 4];
  i += 7;
  if (flags & 0x80 != 0) i += 3 * (1 << ((flags & 7) + 1));
  void skipSubBlocks() {
    while (gif[i] != 0) {
      i += gif[i] + 1;
    }
    i++;
  }

  while (i < gif.length) {
    switch (gif[i]) {
      case 0x21: // extension
        if (gif[i + 1] == 0xF9) delays.add(gif[i + 4] | (gif[i + 5] << 8));
        i += 2;
        skipSubBlocks();
      case 0x2C: // image
        final local = gif[i + 9];
        i += 10;
        if (local & 0x80 != 0) i += 3 * (1 << ((local & 7) + 1));
        i++; // LZW minimum code size
        skipSubBlocks();
      case 0x3B: // trailer
        return delays;
      default:
        throw FormatException('Unexpected GIF block ${gif[i]} at $i');
    }
  }
  throw const FormatException('GIF has no trailer');
}

/// The delay of each frame of an APNG, as (numerator, denominator) seconds.
List<(int, int)> apngDelays(Uint8List png) {
  final data = ByteData.sublistView(png);
  final delays = <(int, int)>[];
  var i = 8; // signature
  while (i < png.length) {
    final length = data.getUint32(i);
    final type = String.fromCharCodes(png, i + 4, i + 8);
    if (type == 'fcTL') {
      delays.add((data.getUint16(i + 8 + 20), data.getUint16(i + 8 + 22)));
    }
    i += 12 + length;
  }
  return delays;
}
