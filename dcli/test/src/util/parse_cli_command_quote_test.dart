import 'dart:convert';
import 'dart:io';

import 'package:dcli/dcli.dart' as dcli;
import 'package:dcli/src/util/parse_cli_command.dart';
import 'package:path/path.dart' as p;
import 'package:test/test.dart';

void main() {
  String? cwd;
  setUp(() => cwd = Directory.current.path);

  List<String> parse(String command) => ParsedCliCommand(command, cwd).args;

  test('quoted text is part of the surrounding word', () {
    expect(parse('echo a"b c"d'), ['ab cd']);
    expect(parse('echo --name="foo"bar'), ['--name=foobar']);
    expect(parse("echo 'a'\"b\" c"), ['ab', 'c']);
    expect(parse('echo ""x ""'), ['x', '']);
  });

  test('the other quote character is literal inside quotes', () {
    expect(parse('echo "it\'s" done'), ["it's", 'done']);
    expect(parse("echo 'say \"hi' now"), ['say "hi', 'now']);
  });

  test('preserves escaped characters and exact quoted whitespace', () {
    expect(parse('echo ^ a^  ^^ ^" ^\' "a^"b" "  "'), [
      ' a ',
      '^',
      '"',
      "'",
      'a"b',
      '  ',
    ]);
    expect(parse(r'echo C:\Users\RUNNER~1\file.txt file~backup ~other'), [
      r'C:\Users\RUNNER~1\file.txt',
      'file~backup',
      '~other',
    ]);
    expect(parse('echo naïve"漢字"😀 \'"曲"\' café'), [
      'naïve漢字😀',
      '"曲"',
      'café',
    ]);
  });

  test('generated independent fragment combinations preserve exact values', () {
    // Each fragment has its independently specified value; concatenation
    // inside one word must not accidentally split empty or quoted fragments.
    const fragments = <(String, String)>[
      ('abc', 'abc'),
      ('"a b"', 'a b'),
      ("'c d'", 'c d'),
      ('"it\'s"', "it's"),
      ("'say \"hi'", 'say "hi'),
      ('""', ''),
      ("''", ''),
      ('^ ', ' '),
      ('^^', '^'),
      ('^"', '"'),
      ("^'", "'"),
      (r'C:\Temp', r'C:\Temp'),
      ('"漢字😀"', '漢字😀'),
    ];
    for (final (a, av) in fragments) {
      for (final (b, bv) in fragments) {
        for (final (c, cv) in fragments) {
          expect(parse('echo $a$b$c next'), [
            av + bv + cv,
            'next',
          ], reason: '$a$b$c');
        }
      }
    }
  });

  test('long plain and decorated tokens are preserved', () {
    final long = 'a漢😀' * 20000;
    expect(parse('echo $long "$long" ^"$long^"'), [long, long, '"$long"']);
  });

  test('quoted wildcard stays literal and visible siblings still expand', () {
    final dir = Directory.systemTemp.createTempSync('parser-globs-');
    addTearDown(() => dir.deleteSync(recursive: true));
    File(p.join(dir.path, 'visible.txt')).createSync();
    File(p.join(dir.path, '.hidden.txt')).createSync();
    expect(ParsedCliCommand('echo "*.txt" *.txt', dir.path).args, [
      '*.txt',
      if (Platform.isWindows) '*.txt' else 'visible.txt',
    ]);
  });

  test(
    'glob filtering depends on the supplied root, not process cwd',
    () async {
      final dir = Directory.systemTemp.createTempSync('parser-root-');
      addTearDown(() => dir.deleteSync(recursive: true));
      final hiddenCwd = Directory(p.join(dir.path, '.checkout'))..createSync();
      final files = Directory(p.join(dir.path, 'files'))..createSync();
      final childDirectory = Directory(p.join(files.path, 'child'))
        ..createSync();
      File(p.join(files.path, 'visible.txt')).createSync();
      File(p.join(files.path, '.hidden.txt')).createSync();
      final script = File(p.join(dir.path, 'probe.dart'))
        ..writeAsStringSync("""
import 'dart:convert';
import 'dart:io';
import 'package:dcli/src/util/parse_cli_command.dart';
void main(List<String> args) {
  stdout.write(jsonEncode(ParsedCliCommand('echo ../*.txt', args[0]).args));
}
""");
      final process = await Process.start(Platform.resolvedExecutable, [
        '--packages=${p.absolute('.dart_tool', 'package_config.json')}',
        script.path,
        childDirectory.path,
      ], workingDirectory: hiddenCwd.path);
      try {
        // A cold SDK startup/import can be slow on the shared CI runner.
        // Bound the actual child, and keep draining both streams.
        final result = await Future.wait<Object>([
          process.exitCode,
          process.stdout.transform(utf8.decoder).join(),
          process.stderr.transform(utf8.decoder).join(),
        ]).timeout(const Duration(seconds: 90));
        expect(result[0], 0, reason: result[2].toString());
        expect(jsonDecode(result[1] as String), [
          if (Platform.isWindows)
            '../*.txt'
          else
            p.join(childDirectory.path, '..', 'visible.txt'),
        ]);
      } finally {
        process.kill();
      }
    },
    timeout: const Timeout(Duration(minutes: 2)),
  );

  test('command-string entry point delivers joined fragments to a child', () {
    final dir = Directory.systemTemp.createTempSync('parser child ');
    addTearDown(() => dir.deleteSync(recursive: true));
    final script = File(p.join(dir.path, 'print args.dart'))
      ..writeAsStringSync("""
import 'dart:convert';
import 'dart:io';
void main(List<String> args) => stdout.writeln(jsonEncode(args));
""");
    String quote(String value) =>
        '"${value.replaceAll('^', '^^').replaceAll('"', '^"')}"';
    final command =
        '${quote(Platform.resolvedExecutable)} '
        '${quote(script.path)} a"b c"d "it\'s" "" ^"quoted^"';
    final result = dcli.start(command, progress: dcli.Progress.capture());
    final output = result.lines.single;
    expect(jsonDecode(output), ['ab cd', "it's", '', '"quoted"']);
  });
}
