import 'package:dcli_terminal/dcli_terminal.dart';
import 'package:test/test.dart';

void main() {
  test('an empty first variable-width cell retains its delimiter', () {
    for (final alignment in TableAlignment.values) {
      expect(
        Format().row(
          ['', 'abc'],
          widths: [-1],
          alignments: [alignment],
          delimiter: '|',
        ),
        '|abc',
      );
    }
  });

  test('null and consecutive empty cells retain their positions', () {
    expect(
      Format().row([null, '', 'abc', null], widths: [-1], delimiter: '|'),
      '||abc|',
    );
  });

  test('a zero-width clipped cell retains its delimiter', () {
    expect(
      Format().row(['hidden', 'abc'], widths: [0, 3], delimiter: '|'),
      '|abc',
    );
  });

  test('delimiters remain optional and are not appended at row boundaries', () {
    final format = Format();
    expect(format.row(['a', 'b'], widths: [-1], delimiter: '|'), 'a|b');
    expect(format.row(['', 'a', ''], widths: [-1], delimiter: ''), 'a');
    expect(format.row([''], widths: [-1], delimiter: '|'), '');
    expect(format.row([], widths: [-1], delimiter: '|'), '');
  });
}
