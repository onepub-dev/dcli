import 'dart:io';

import 'package:dcli_core/dcli_core.dart';
import 'package:path/path.dart';
import 'package:test/test.dart';

void main() {
  test('which skips a directory with the same name as the app', () async {
    await withTempDirAsync((dir) async {
      final app = join(dir, 'second', 'my_app');
      Directory(join(dir, 'first', 'my_app')).createSync(recursive: true);
      File(app).createSync(recursive: true);

      final original = env['PATH'];
      addTearDown(() => env['PATH'] = original);
      env['PATH'] = [
        join(dir, 'first'),
        join(dir, 'second'),
      ].join(Platform.isWindows ? ';' : ':');

      expect(which('my_app').path, app);
      expect(which('my_app', first: false).paths, [app]);
    });
  });
}
