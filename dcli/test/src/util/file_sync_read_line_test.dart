import 'dart:io';

import 'package:dcli/dcli.dart';
import 'package:test/test.dart';

void main() {
  test('readLine handles multi-byte characters and delimiters', () async {
    await withTempFileAsync((path) async {
      File(path).writeAsStringSync('café €\\r\\n\\r\\n日本 😀');

      final file = FileSync(path, fileMode: FileMode.read);
      final lines = [
        for (var i = 0; i < 4; i++) file.readLine(lineDelimiter: '\\r\\n'),
      ];
      file.close();

      expect(lines, ['café €', '', '日本 😀', null]);
    });
  });
}
