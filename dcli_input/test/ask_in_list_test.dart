import 'package:dcli_input/src/ask.dart';
import 'package:test/test.dart';

void main() {
  test('inList ignores case by default', () async {
    final validator = Ask.inList(['Red', 'green']);

    expect(await validator.validate('red'), 'Red');
    expect(await validator.validate(' GREEN '), 'green');
  });

  test('inList can be case sensitive', () async {
    final validator = Ask.inList(['Red'], caseSensitive: true);

    expect(await validator.validate('Red'), 'Red');
    await expectLater(
      validator.validate('red'),
      throwsA(isA<AskValidatorException>()),
    );
  });
}
