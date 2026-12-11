import 'dart:convert';
import 'dart:io';

import 'package:dcli/dcli.dart';
import 'package:path/path.dart' hide equals;
import 'package:test/test.dart';

void main() {
  final dart = Platform.resolvedExecutable;
  final child = absolute('test', 'src', 'process', 'print_arguments.dart');

  test('passes arguments through the isolate without parsing them again', () {
    final result = startFromArgs(dart, [
      child,
      '',
      'two words',
      'a"b',
      '"*.yaml"',
      '"  padded  "',
    ], progress: Progress.capture());
    expect(jsonDecode(result.lines.single), [
      '',
      'two words',
      'a"b',
      '*.yaml',
      '  padded  ',
    ]);
  });

  test('reports launch errors through RunException', () {
    expect(
      () => startFromArgs(join(Directory.current.path, 'missing-266.exe'), []),
      throwsA(
        isA<RunException>().having((e) => e.reason, 'reason', isNotEmpty),
      ),
    );
  });

  group('Windows process arguments', () {
    test('starts a shell built-in from a command string', () {
      final result = start(
        'dir /b pubspec.yaml',
        runInShell: true,
        progress: Progress.capture(),
      );
      expect(result.lines, contains('pubspec.yaml'));
    });

    for (final extension in ['bat', 'cmd']) {
      test('resolves .$extension with and without an explicit extension', () {
        final temp = Directory.systemTemp.createTempSync('dcli arguments ');
        addTearDown(() => temp.deleteSync(recursive: true));
        final base = join(temp.path, 'print args');
        File('$base.$extension').writeAsStringSync('@echo off\r\necho %~1\r\n');
        for (final command in [base, '$base.$extension']) {
          final result = startFromArgs(command, [
            'two words',
          ], progress: Progress.capture());
          expect(result.lines, ['two words']);
        }
      });
    }

    test('uses the installed SDK shell escaping rules', () async {
      final args = [child, '%TEMP%', 'key=value', 'two words'];
      final expected = await Process.run(dart, args, runInShell: true);
      expect(expected.exitCode, 0, reason: expected.stderr.toString());
      final result = startFromArgs(
        dart,
        args,
        runInShell: true,
        progress: Progress.capture(),
      );
      expect(result.lines.single, (expected.stdout as String).trim());
    });
  }, skip: !Platform.isWindows);
}
