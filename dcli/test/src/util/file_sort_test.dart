import 'dart:io';

import 'package:dcli/dcli.dart';
import 'package:test/test.dart';

void main() {
  test('sorts a file larger than one merge phase', () async {
    await withTempFileAsync((input) async {
      await withTempFileAsync((output) async {
        final values = [for (var i = 0; i < 2500; i++) (i * 7919) % 2500];
        File(input).writeAsStringSync('${values.join('\n')}\n');

        FileSort(input, output, [Column.parse('1n')], ',', '\n').sort();

        expect(
          File(output).readAsStringSync(),
          '${[for (var i = 0; i < 2500; i++) i].join('\n')}\n',
        );
      });
    });
  });

  test('a column range with equal ends is one column', () {
    expect(FileSort.expandColumns(['3-3']).map((c) => c.ordinal), [3]);
  });
}
