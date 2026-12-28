import 'package:dcli/dcli.dart';
import 'package:test/test.dart';

void main() {
  test('url keeps the case that was entered', () {
    const url = 'https://onepub.dev/Some/Path?Token=AbC';

    expect(Ask.url().validate(' $url '), url);
    expect(Ask.url().validate('HTTPS://onepub.dev'), 'HTTPS://onepub.dev');
  });
}
