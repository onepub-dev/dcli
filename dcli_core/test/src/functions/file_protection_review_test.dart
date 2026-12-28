import 'dart:io';
import 'package:dcli_core/dcli_core.dart';
import 'package:test/test.dart';

void main() {
  test(
    'restores nested/empty directories and deletes new dirs on failure',
    () async {
      final root = Directory.systemTemp.createTempSync('protection-review');
      addTearDown(() => root.deleteSync(recursive: true));
      final original = Directory('${root.path}/original')..createSync();
      final hidden = File('${original.path}/.hidden')
        ..writeAsStringSync('kept');
      Directory('${original.path}/empty').createSync();
      final created = Directory('${root.path}/created');
      final error = StateError('action failure');
      await expectLater(
        withFileProtectionAsync(['original', 'created'], () async {
          original.deleteSync(recursive: true);
          created.createSync();
          File('${created.path}/new').writeAsStringSync('new');
          await Future<void>.delayed(Duration.zero);
          throw error;
        }, workingDirectory: root.path),
        throwsA(same(error)),
      );
      expect(hidden.readAsStringSync(), 'kept');
      expect(Directory('${original.path}/empty').existsSync(), isTrue);
      expect(created.existsSync(), isFalse);
    },
  );
  test(
    'nested failure restores inner state and outer success restores original',
    () async {
      final root = Directory.systemTemp.createTempSync('protection-review');
      addTearDown(() => root.deleteSync(recursive: true));
      final file = File('${root.path}/file')..writeAsStringSync('original');
      final result = await withFileProtectionAsync([file.path], () async {
        file.writeAsStringSync('outer');
        final error = StateError('nested failure');
        await expectLater(
          withFileProtectionAsync<void>([file.path], () {
            file.writeAsStringSync('inner');
            throw error;
          }),
          throwsA(same(error)),
        );
        expect(file.readAsStringSync(), 'outer');
        return 7;
      });
      expect(result, 7);
      expect(file.readAsStringSync(), 'original');
    },
  );
  test(
    'restores file replaced by a directory and directory replaced by a file',
    () async {
      final root = Directory.systemTemp.createTempSync('protection-review');
      addTearDown(() => root.deleteSync(recursive: true));
      final file = File('${root.path}/file')..writeAsStringSync('original');
      final dir = Directory('${root.path}/dir')..createSync();
      final child = File('${dir.path}/child')..writeAsStringSync('child');
      final later = File('${root.path}/later')..writeAsStringSync('later');
      final error = StateError('action failure');
      await expectLater(
        withFileProtectionAsync<void>([file.path, dir.path, later.path], () {
          file.deleteSync();
          Directory(file.path).createSync();
          File('${file.path}/new').writeAsStringSync('new');
          dir.deleteSync(recursive: true);
          File(dir.path).writeAsStringSync('not a directory');
          later.writeAsStringSync('changed');
          throw error;
        }),
        throwsA(same(error)),
      );
      expect(file.readAsStringSync(), 'original');
      expect(child.readAsStringSync(), 'child');
      expect(later.readAsStringSync(), 'later');
    },
  );
  test(
    'restore failure is reported and other protected files restored',
    () async {
      final root = Directory.systemTemp.createTempSync('protection-review');
      addTearDown(() => root.deleteSync(recursive: true));
      final parent = Directory('${root.path}/parent')..createSync();
      final blocked = File('${parent.path}/file')
        ..writeAsStringSync('original');
      final later = File('${root.path}/later')..writeAsStringSync('later');
      await expectLater(
        withFileProtectionAsync([blocked.path, later.path], () async {
          parent.deleteSync(recursive: true);
          File(parent.path).writeAsStringSync('obstruction');
          later.writeAsStringSync('changed');
          return 'done';
        }),
        throwsA(isA<RestoreFileException>()),
      );
      expect(later.readAsStringSync(), 'later');
      expect(File(parent.path).readAsStringSync(), 'obstruction');
    },
  );
  test(
    'restore and action failure report both and keep backup bytes',
    () async {
      final root = Directory.systemTemp.createTempSync('protection-review');
      addTearDown(() => root.deleteSync(recursive: true));
      final parent = Directory('${root.path}/parent')..createSync();
      final blocked = File('${parent.path}/file')
        ..writeAsStringSync('original');
      final later = File('${root.path}/later')..writeAsStringSync('later');
      final actionError = StateError('action failure');
      try {
        await withFileProtectionAsync<void>([blocked.path, later.path], () {
          parent.deleteSync(recursive: true);
          File(parent.path).writeAsStringSync('obstruction');
          later.writeAsStringSync('changed');
          throw actionError;
        });
        fail('restoration should report its failure');
      } on RestoreFileException catch (error) {
        expect(error.actionError, same(actionError));
        expect(error.actionStackTrace, isNotNull);
        expect(error.restoreFailures, hasLength(1));
        final backup = Directory(error.backupDirectory!);
        addTearDown(() => backup.deleteSync(recursive: true));
        expect(
          backup
              .listSync(recursive: true)
              .whereType<File>()
              .any((file) => file.readAsStringSync() == 'original'),
          isTrue,
        );
      }
      expect(later.readAsStringSync(), 'later');
    },
  );
}
