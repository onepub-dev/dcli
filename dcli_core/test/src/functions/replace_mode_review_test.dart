import 'dart:io';
import 'package:dcli_core/src/functions/replace.dart';
import 'package:test/test.dart';

void main() {
  test('replacement counts and no-change cleanup on all platforms', () {
    final root = Directory.systemTemp.createTempSync('replace-review');
    addTearDown(() => root.deleteSync(recursive: true));
    final file = File('${root.path}/data')..writeAsStringSync('old old\nold\n');
    expect(replace(file.path, 'old', 'new'), 2);
    expect(file.readAsLinesSync(), ['new old', 'new']);
    expect(replace(file.path, 'old', 'new', all: true), 1);
    expect(file.readAsLinesSync(), ['new new', 'new']);
    expect(replace(file.path, 'absent', 'new'), 0);
    expect(File('${file.path}.tmp').existsSync(), isFalse);
    expect(File('${file.path}.bak').existsSync(), isFalse);
  });
  for (final mode in ['400', '440', '444', '600', '640', '664', '700', '755']) {
    test('replace preserves $mode permissions including read-only modes', () {
      final root = Directory.systemTemp.createTempSync('replace-review');
      addTearDown(() => root.deleteSync(recursive: true));
      final file = File('${root.path}/data')
        ..writeAsStringSync('old old\nold\n');
      expect(Process.runSync('chmod', [mode, file.path]).exitCode, 0);
      final before = file.statSync().mode & 0x1ff;
      expect(replace(file.path, 'old', 'new'), 2);
      expect(file.readAsStringSync(), 'new old\nnew\n');
      expect(file.statSync().mode & 0x1ff, before);
      expect(replace(file.path, 'old', 'new', all: true), 1);
      expect(file.readAsStringSync(), 'new new\nnew\n');
      expect(file.statSync().mode & 0x1ff, before);
      expect(replace(file.path, 'absent', 'new'), 0);
      expect(file.statSync().mode & 0x1ff, before);
      expect(File('${file.path}.tmp').existsSync(), isFalse);
      expect(File('${file.path}.bak').existsSync(), isFalse);
    }, skip: Platform.isWindows);
  }
  test('staging is private before replacement writes begin', () {
    final root = Directory.systemTemp.createTempSync('replace-review');
    addTearDown(() => root.deleteSync(recursive: true));
    final file = File('${root.path}/data')..writeAsStringSync('old\n');
    expect(Process.runSync('chmod', ['644', file.path]).exitCode, 0);
    final pattern = _InspectingPattern(() {
      final temp = File('${file.path}.tmp');
      expect(temp.statSync().mode & 0x1ff, 0x180);
      expect(temp.lengthSync(), 0);
    });
    expect(replace(file.path, pattern, 'new'), 1);
    expect(file.statSync().mode & 0x1ff, 0x1a4);
    expect(file.readAsStringSync(), 'new\n');
  }, skip: Platform.isWindows);
}

class _InspectingPattern implements Pattern {
  _InspectingPattern(this.inspect);
  final void Function() inspect;
  @override
  Iterable<Match> allMatches(String string, [int start = 0]) {
    inspect();
    return 'old'.allMatches(string, start);
  }

  @override
  Match? matchAsPrefix(String string, [int start = 0]) {
    inspect();
    return 'old'.matchAsPrefix(string, start);
  }
}
