@TestOn('!windows')
library;

import 'dart:io';

import 'package:dcli_core/src/functions/replace.dart';
import 'package:test/test.dart';

void main() {
  for (final mode in ['700', '600']) {
    test('replace on a $mode file', () {
      final dir = Directory.systemTemp.createTempSync('replace');
      addTearDown(() => dir.deleteSync(recursive: true));
      final file = File('${dir.path}/run.sh')..writeAsStringSync('old\n');
      Process.runSync('chmod', [mode, file.path]);
      final before = file.statSync().modeString();

      expect(replace(file.path, 'old', 'new'), 1);
      expect(file.readAsStringSync(), 'new\n');
      expect(file.statSync().modeString(), before);
    });
  }
}
