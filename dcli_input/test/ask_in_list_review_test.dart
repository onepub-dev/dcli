import 'package:dcli_input/src/ask.dart';
import 'package:test/test.dart';

void main() {
  test('inList prefers exact case over an earlier folded match', () async {
    final validator = Ask.inList(['Red', 'red', 'RED']);
    expect(await validator.validate(' red '), 'red');
    expect(await validator.validate('RED'), 'RED');
    expect(await validator.validate('rEd'), 'Red');
  });

  test('inList canonicalizes folded values, not exact values', () async {
    final validator = Ask.inList(['GREEN', 42, 'Örange']);
    expect(await validator.validate('green'), 'GREEN');
    expect(await validator.validate(' 42 '), '42');
    expect(await validator.validate('ÖRANGE'), 'Örange');
  });

  test('case-sensitive list accepts distinct exact values only', () async {
    final validator = Ask.inList(['Red', 'red'], caseSensitive: true);
    expect(await validator.validate('red'), 'red');
    await expectLater(
      () => validator.validate('RED'),
      throwsA(isA<AskValidatorException>()),
    );
  });

  test('inList canonical return flows to the next validator', () async {
    final validator = Ask.all([
      Ask.inList(['Red']),
      Ask.regExp(r'^Red$'),
    ]);
    expect(await validator.validate('red'), 'Red');
  });

  test('inList rejects missing values and preserves custom error', () async {
    final validator = Ask.inList(['Red']);
    await expectLater(
      () => validator.validate('blue', customErrorMessage: 'custom'),
      throwsA(
        isA<AskValidatorException>().having(
          (e) => e.message,
          'message',
          contains('custom'),
        ),
      ),
    );
  });

  test('inList observes subsequent mutable list changes', () async {
    final values = <Object>['Red'];
    final validator = Ask.inList(values);
    values.add('red');
    expect(await validator.validate('red'), 'red');
    values.remove('Red');
    expect(await validator.validate('RED'), 'red');
  });
}
