import 'dart:io';

import 'package:dcli_core/dcli_core.dart';
import 'package:test/test.dart';

void main() {
  test('files are restored when the action throws', () async {
    final dir = Directory.systemTemp.createTempSync('protect');
    addTearDown(() => dir.deleteSync(recursive: true));
    final kept = File('${dir.path}/kept.txt')..writeAsStringSync('original');
    final created = File('${dir.path}/created.txt');

    await expectLater(
      withFileProtectionAsync([kept.path, created.path], () async {
        kept.writeAsStringSync('changed');
        created.writeAsStringSync('new');
        throw StateError('boom');
      }, workingDirectory: dir.path),
      throwsStateError,
    );

    expect(kept.readAsStringSync(), 'original');
    expect(created.existsSync(), isFalse);
  });
}
