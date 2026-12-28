import 'dart:io';

import 'package:dcli/src/util/parse_cli_command.dart';

// Compile with: dart compile exe tool/benchmark_parser.dart -o parser-bench
// Run on the same machine for each revision; values are median microseconds
// per ParsedCliCommand call, including glob dispatch and cwd validation.
void main() {
  final dir = Directory.systemTemp.path;
  final workloads = <String, (int, List<String>)>{
    'short': (
      50000,
      [
        'git status --short',
        'dart analyze lib',
        'echo foo bar baz',
        'command abcdef 01234',
      ],
    ),
    'quoted': (
      30000,
      [
        'git commit --message="simple message" target',
        'echo "one two" x^^y',
        'echo \'one "two"\' "final text"',
        r'cmd C:\Windows\foo ^"quoted^"',
      ],
    ),
    'many': (2000, ['command ${List.filled(120, 'the_arg').join(' ')}']),
    'long': (300, ['command ${'a' * 8192}', 'command "${'b' * 8192}"']),
    'verylong': (15, ['command ${'a' * 65536}', 'command "${'b' * 65536}"']),
  };
  var checksum = 0;
  for (final entry in workloads.entries) {
    final (n, cases) = entry.value;
    final samples = <double>[];
    for (var trial = 0; trial < 6; trial++) {
      final watch = Stopwatch()..start();
      for (var i = 0; i < n; i++) {
        final parsed = ParsedCliCommand(cases[i % cases.length], dir);
        checksum +=
            parsed.cmd.length +
            parsed.args.fold<int>(0, (v, arg) => v + arg.length);
      }
      watch.stop();
      if (trial > 0) {
        samples.add(watch.elapsedMicroseconds / n);
      }
    }
    samples.sort();
    final timings = samples.map((x) => x.toStringAsFixed(3)).join(';');
    stdout.writeln('${entry.key},${samples[2].toStringAsFixed(3)},$timings');
  }
  stdout.writeln('checksum=$checksum');
}
