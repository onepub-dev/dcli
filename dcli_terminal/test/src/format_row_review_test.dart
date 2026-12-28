import 'package:dcli_terminal/dcli_terminal.dart';
import 'package:test/test.dart';

void main() {
  test('variable width -1 never clips or pads and remains inherited', () {
    for (final alignment in TableAlignment.values) {
      expect(
        Format().row(
          ['hello', 'xy', 'z'],
          widths: [-1],
          alignments: [alignment],
          delimiter: '|',
        ),
        'hello|xy|z',
      );
    }
  });
  test(
    'middle alignment clips, inherits width, and pads empty or null columns',
    () {
      expect(
        Format().row(
          ['abcdef', 'x', null, ''],
          widths: [3],
          alignments: [TableAlignment.middle],
          delimiter: '|',
        ),
        'abc| x |   |   ',
      );
      expect(
        Format().row(
          ['abc', 'a', ''],
          widths: [4, 3],
          alignments: [TableAlignment.middle],
          delimiter: '|',
        ),
        'abc | a |   ',
      );
    },
  );
  test(
    'doctor layout centres owner and leaves long variable path unchanged',
    () {
      const path = '/long/variable/path/with/a/file.dart ';
      expect(
        Format().row(
          ['dcli install', 'rwxr-xr-x', '<user>:staff', path],
          widths: [17, 9, 16, -1],
          alignments: [
            TableAlignment.left,
            TableAlignment.left,
            TableAlignment.middle,
            TableAlignment.left,
          ],
        ),
        'dcli install      rwxr-xr-x   <user>:staff   $path',
      );
    },
  );
  test('variable then fixed width and odd padding', () {
    expect(
      Format().row(
        ['longpath', 'x', 'abcd'],
        widths: [-1, 4],
        alignments: [TableAlignment.middle],
        delimiter: '|',
      ),
      'longpath| x  |abcd',
    );
  });
}
