import 'package:dcli/dcli.dart';
import 'package:test/test.dart';

void main() {
  test('inList ignores case by default', () {
    final validator = Ask.inList(['Red', 'green']);

    expect(validator.validate('red'), 'Red');
    expect(validator.validate(' GREEN '), 'green');
  });

  test('inList can be case sensitive', () async {
    final validator = Ask.inList(['Red'], caseSensitive: true);

    expect(validator.validate('Red'), 'Red');
    await expectLater(
      () => validator.validate('red'),
      throwsA(isA<AskValidatorException>()),
    );
  });
}
