# Piping

DCli 10.4.8 does not provide a `|` operator between command strings.
If you want to filter output, you can do it in Dart. If another program
needs to read the output, connect the two processes with `dart:io`.

## Filter output in Dart

This example prints the first five tracked Dart files in a Git repository.
`toList()` waits for the command to finish and stores its output in memory.

```dart
import 'package:dcli/dcli.dart';

void main() {
  final files = 'git ls-files'.toList();
  files.where((path) => path.endsWith('.dart')).take(5).forEach(print);
}
```

For large outputs, use [Progress](redirecting-output.md) to handle each
line as it arrives.

## Connect two processes

This example sends the output of `git ls-files` to `sort`. Both programs
must be on your path. Run it in a Git repository.

```dart
import 'dart:io';

Future<void> main() async {
  final source = await Process.start('git', ['ls-files']);
  final sort = await Process.start('sort', []);
  await Future.wait([
    source.stdout.pipe(sort.stdin),
    stdout.addStream(sort.stdout),
    source.stderr.transform(systemEncoding.decoder).forEach(stderr.write),
    sort.stderr.transform(systemEncoding.decoder).forEach(stderr.write),
  ]);
  final sourceCode = await source.exitCode;
  final sortCode = await sort.exitCode;
  exitCode = sourceCode != 0 ? sourceCode : sortCode;
}
```

`pipe` closes the second process's input when the first process finishes
writing. Reading stdout and both stderr streams concurrently keeps a full
output buffer from blocking either process.
