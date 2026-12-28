@TestOn('!windows')
library;

import 'dart:io';

import 'package:dcli/dcli.dart';
import 'package:test/test.dart';

void main() {
  for (final mode in ['700', '600', '400']) {
    test('replace on a $mode file', () {
      final dir = Directory.systemTemp.createTempSync('replace');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/run.sh')..writeAsStringSync('old\n');
      Process.runSync('chmod', [mode, file.path]);
      final before = file.statSync().modeString();

      expect(replace(file.path, 'old', 'new'), 1);
      expect(file.readAsStringSync(), 'new\n');
      // read-only files are not copied, so their mode is not kept.
      if (mode != '400') {
        expect(file.statSync().modeString(), before);
      }
    });
  }
}
