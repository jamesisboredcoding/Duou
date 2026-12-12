import 'dart:io';

import 'package:duou/components.dart';
import 'package:duou/phone.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('a source opens its link, or its name when that is a host', () {
    expect(sourceUrl('Lemona.lt', 'https://lemona.lt/en/x'), 'https://lemona.lt/en/x');
    expect(sourceUrl('krillion.io', 'Daily dive #149'), 'https://krillion.io');
    expect(sourceUrl('nytimes.com/svc/wordle/v2/2026-12-11.json', 'Live'), 'https://nytimes.com/svc/wordle/v2/2026-12-11.json');
    expect(sourceUrl('BBC News', 'Yesterday'), isNull);
    expect(sourceUrl('3PHP-1', 'live'), isNull);
  });

  testWidgets('tapping a source pill opens its link', (tester) async {
    // A stand-in xdg-open that writes down what it was asked to open (needs XDG_OPEN_LOG set by the runner).
    final log = Platform.environment['XDG_OPEN_LOG'];
    if (log == null) return markTestSkipped('run with test/fake-bin first on PATH and XDG_OPEN_LOG set');
    await tester.pumpWidget(const MaterialApp(home: Scaffold(body: Center(child: SourcePill('K', 'krillion.io', 'Daily dive')))));
    // On the real clock: starting a process doesn't finish under the test's fake one.
    await tester.runAsync(() async {
      await tester.tap(find.text('krillion.io'));
      await Future<void>.delayed(const Duration(seconds: 1));
    });
    expect(File(log).readAsStringSync().trim(), 'https://krillion.io');
  });
}
