# Redirecting output

By default, `start` prints stdout and stderr to the console. Use `Progress`
to handle each stream separately. This also works on Windows when Dart
passes `>` as a literal [shell argument](calling-apps.md#windows-shell-commands).

## Write stdout to a file

This example appends the names of tracked files to `files.log` and sends
errors to the console. Run it in a Git repository.

```dart
import 'dart:io';
import 'package:dcli/dcli.dart';

void main() {
  const log = 'files.log';
  'git ls-files'.start(progress: Progress(log.append, stderr: stderr.writeln));
}
```

The first callback receives each line of stdout. The optional `stderr`
callback receives each line of stderr. If you omit it, `Progress` discards
stderr.

## Write stderr to a file

To keep stdout on the console and append errors to a log, swap the callbacks.

```dart
const errorLog = 'errors.log';
'git ls-files'.start(progress: Progress(print, stderr: errorLog.append));
```

## Handle a non-zero exit code

By default, DCli throws a `RunException` when an application exits with a
non-zero code. Set `nothrow: true` to inspect the exit code yourself.
In this example, Git returns 1 when it finds differences and 0 when the
working tree matches the index.

```dart
final result = 'git diff --quiet'.start(nothrow: true);
if (result.exitCode == 1) {
  print('There are unstaged changes.');
} else if (result.exitCode != 0) {
  print('Git failed with exit code ${result.exitCode}.');
}
```
