import 'package:duou/phone.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a source opens its link, or its name when that is a bare domain', () {
    expect(sourceUrl('Lemona.lt', 'https://lemona.lt/en/x'), 'https://lemona.lt/en/x');
    expect(sourceUrl('Lemona.lt', 'shop'), 'https://lemona.lt');
    expect(sourceUrl('BBC News', 'Yesterday'), isNull);
  });
}
