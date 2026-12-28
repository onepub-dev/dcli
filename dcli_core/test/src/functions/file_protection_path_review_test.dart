import 'dart:io';
import 'package:dcli_core/dcli_core.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  test(
    'protection uses the original path list, not callback mutations',
    () async {
      final root = Directory.systemTemp.createTempSync('protection-list-');
      addTearDown(() => root.deleteSync(recursive: true));
      final protected = File(p.join(root.path, 'protected'))
        ..writeAsStringSync('original');
      final unrelated = File(p.join(root.path, 'unrelated'))
        ..writeAsStringSync('unrelated');
      final list = [protected.path];
      await withFileProtectionAsync(list, () async {
        protected.writeAsStringSync('changed');
        list
          ..clear()
          ..add(unrelated.path);
      });
      expect(
        unrelated.existsSync(),
        isTrue,
        reason: 'unbacked unrelated file was deleted',
      );
      expect(unrelated.readAsStringSync(), 'unrelated');
      expect(protected.readAsStringSync(), 'original');
    },
  );

  test(
    'parent-relative protection backs up within its unique backup root',
    () async {
      final root = Directory.systemTemp.createTempSync('protection-traversal-');
      addTearDown(() => root.deleteSync(recursive: true));
      // Random, disposable name ensures the old escaped path cannot collide
      // with user files; verify absence before the action and only clean ours.
      final name = p.basename(root.path);
      final working = Directory(p.join(root.path, 'a', 'b'))
        ..createSync(recursive: true);
      final protected = File(p.join(root.path, name))
        ..writeAsStringSync('original');
      final escaped = File(p.join(Directory.systemTemp.path, '.dclitmp', name));
      expect(escaped.existsSync(), isFalse);
      addTearDown(() {
        if (escaped.existsSync()) {
          escaped.deleteSync();
        }
      });
      await withFileProtectionAsync([p.join('..', '..', name)], () async {
        expect(
          escaped.existsSync(),
          isFalse,
          reason: 'backup escaped unique backup directory',
        );
        protected.writeAsStringSync('changed');
      }, workingDirectory: working.path);
      expect(protected.readAsStringSync(), 'original');
      expect(escaped.existsSync(), isFalse);
    },
  );
  test(
    'action-created symlinks never redirect restoration into another file',
    () async {
      final root = Directory.systemTemp.createTempSync('protection-link-');
      addTearDown(() => root.deleteSync(recursive: true));
      final original = File(p.join(root.path, 'protected'))
        ..writeAsStringSync('original');
      final unrelated = File(p.join(root.path, 'unrelated'))
        ..writeAsStringSync('unrelated');
      final missing = p.join(root.path, 'missing');
      await withFileProtectionAsync([original.path, missing], () async {
        original.deleteSync();
        Link(original.path).createSync(unrelated.path);
        Link(missing).createSync(p.join(root.path, 'no-target'));
      });
      expect(
        FileSystemEntity.typeSync(original.path, followLinks: false),
        FileSystemEntityType.file,
      );
      expect(original.readAsStringSync(), 'original');
      expect(unrelated.readAsStringSync(), 'unrelated');
      expect(
        FileSystemEntity.typeSync(missing, followLinks: false),
        FileSystemEntityType.notFound,
      );
    },
    skip: Platform.isWindows,
  );
}
