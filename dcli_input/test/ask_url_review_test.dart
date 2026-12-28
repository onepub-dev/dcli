import 'package:dcli_input/src/ask.dart';
import 'package:test/test.dart';

void main() {
  test('url preserves case and escaping across all URL components', () async {
    const url = 'HTTPS://EXAMPLE.com/Some%2FPath?Token=AbC%2f#Frag%2F';
    expect(await Ask.url().validate(' $url '), url);
  });
  test('url retains validation for custom and default protocols', () async {
    const url = 'ABC://ONEPUB.dev/Some%2FPath?Token=ABC#X';
    final validator = Ask.url(protocols: ['https', 'http', 'abc']);
    expect(await validator.validate(url), url);
    expect(
      await validator.validate('HTTP://ONEPUB.dev/Path'),
      'HTTP://ONEPUB.dev/Path',
    );
    await expectLater(
      () => validator.validate('ftp://onepub.dev'),
      throwsA(isA<AskValidatorException>()),
    );
    await expectLater(
      () => Ask.url().validate('http://onepub.dev'),
      throwsA(isA<AskValidatorException>()),
    );
    await expectLater(
      () => Ask.url().validate('https://onepub.dev/has space'),
      throwsA(isA<AskValidatorException>()),
    );
    await expectLater(
      () => Ask.url().validate('https://onepub.dev/?x=has space'),
      throwsA(isA<AskValidatorException>()),
    );
    await expectLater(
      () => Ask.url().validate('https://onepub.dev/#has space'),
      throwsA(isA<AskValidatorException>()),
    );
  });
  test('url keeps validated case through Ask.all', () async {
    final validator = Ask.all([
      Ask.url(),
      Ask.regExp('^https://onepub.dev/Some'),
    ]);
    expect(
      await validator.validate('https://onepub.dev/Some'),
      'https://onepub.dev/Some',
    );
  });
}
