import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:tilt_shine_card_export/share.dart' as share;
import 'package:tilt_shine_card_export/tilt_shine_card_export.dart' as core;

/// The files [entry] reaches through relative imports and exports.
Set<String> localGraph(String entry) {
  final seen = <String>{};
  final todo = [File(entry).absolute.path];
  final directive = RegExp(
    r'''^(?:import|export)\s+'([^':]+)';''',
    multiLine: true,
  );
  while (todo.isNotEmpty) {
    final path = todo.removeLast();
    if (!seen.add(path)) continue;
    for (final m in directive.allMatches(File(path).readAsStringSync())) {
      todo.add(File(path).parent.uri.resolve(m.group(1)!).toFilePath());
    }
  }
  return seen;
}

void main() {
  test('the main library does not depend on share_plus', () {
    // share_plus is not Wasm-compatible; keeping it out of the main library
    // lets apps that only record build for Wasm.
    for (final file in localGraph('lib/tilt_shine_card_export.dart')) {
      expect(
        File(file).readAsStringSync(),
        isNot(contains('package:share_plus')),
        reason: file,
      );
    }
  });

  test('share.dart includes the main library', () {
    expect(share.CardMotion.spin, isNotNull);
    expect(core.CardMotion.spin, isNotNull);
    expect(share.ShareResultStatus.success, isNotNull);
  });
}
