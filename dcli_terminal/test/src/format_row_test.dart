import 'package:dcli_terminal/dcli_terminal.dart';
import 'package:test/test.dart';

void main() {
  test('a middle aligned column is centred', () {
    final row = Format().row(
      ['ab', 'abc', 'c'],
      widths: [6, 6, 3],
      alignments: [TableAlignment.middle],
      delimiter: '|',
    );

    expect(row, '  ab  | abc  | c ');
  });

  test('a middle aligned column does not change later widths', () {
    final row = Format().row(
      ['ab', 'cd'],
      widths: [6],
      alignments: [TableAlignment.middle, TableAlignment.left],
      delimiter: '|',
    );

    expect(row, '  ab  |cd    ');
  });
}
