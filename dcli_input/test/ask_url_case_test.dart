import 'package:dcli_input/src/ask.dart';
import 'package:test/test.dart';

void main() {
  test('url keeps the case that was entered', () async {
    const url = 'https://onepub.dev/Some/Path?Token=AbC';

    expect(await Ask.url().validate(' $url '), url);
    expect(
      await Ask.url().validate('HTTPS://onepub.dev'),
      'HTTPS://onepub.dev',
    );
  });
}
