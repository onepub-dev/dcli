import 'dart:io';

import 'package:dcli/dcli.dart';
import 'package:dcli/src/util/file_sort.dart' show ColumnComparator;
import 'package:path/path.dart';
import 'package:test/test.dart';

void main() {
  late Directory directory;
  late String input;
  late String output;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('dcli-file-sort-');
    input = join(directory.path, 'input.txt');
    output = join(directory.path, 'output.txt');
  });

  // A separate teardown keeps the test's original failure visible even if a
  // leaked Windows handle also makes fixture cleanup fail.
  tearDown(() => directory.deleteSync(recursive: true));

  for (final length in [10, 1000, 2500]) {
    for (final inPlace in [false, true]) {
      test('sorts $length lines (in-place: $inPlace)', () {
        final values = [for (var i = length - 1; i >= 0; i--) i];
        File(input).writeAsStringSync('${values.join('\n')}\n');
        final destination = inPlace ? input : output;
        FileSort(input, destination, [Column.parse('1n')], ',', '\n').sort();

        expect(
          File(destination).readAsStringSync(),
          '${[for (var i = 0; i < length; i++) i].join('\n')}\n',
        );
        _expectNoOpenInput(input);
        // Windows will reject this if the input handle is still open.
        File(input).deleteSync();
      });
    }
  }

  test('comparison failure while merging releases the input', () {
    // Comparison succeeds within each 1,000-line run but fails when merging.
    File(input).writeAsStringSync(
      '${List.filled(1000, 'a').join('\n')}\n'
      '${List.filled(1000, 'b').join('\n')}\n',
    );
    final comparator = _FailOnDifferentRuns();
    expect(
      () => FileSort(
        input,
        output,
        [Column(1, comparator, SortDirection.ascending)],
        ',',
        '\n',
      ).sort(),
      throwsA(isA<FormatException>()),
    );
    _expectNoOpenInput(input);
    if (Platform.isLinux) {
      expect(comparator.phaseFiles, hasLength(2));
      final openPaths = _openPaths();
      for (final path in comparator.phaseFiles) {
        expect(openPaths, isNot(contains(path)));
        expect(File(path).existsSync(), isFalse);
        expect(Directory(dirname(path)).existsSync(), isFalse);
      }
    }
    File(input).deleteSync();
  });

  test('a column range with equal ends is one column', () {
    expect(FileSort.expandColumns(['3-3']).map((c) => c.ordinal), [3]);
  });
}

// Linux permits unlinking open files, so verify the descriptor directly.
void _expectNoOpenInput(String input) {
  if (!Platform.isLinux) {
    return;
  }
  final canonical = File(input).resolveSymbolicLinksSync();
  expect(_openPaths(), isNot(contains(canonical)));
}

List<String> _openPaths() {
  final openPaths = <String>[];
  for (final entity in Directory(
    '/proc/self/fd',
  ).listSync(followLinks: false)) {
    try {
      openPaths.add(Link(entity.path).targetSync());
    } on FileSystemException {
      // The descriptor may have been closed during enumeration.
    }
  }
  return openPaths;
}

class _FailOnDifferentRuns implements ColumnComparator {
  List<String> phaseFiles = [];

  @override
  int compareTo(Column column, String? lhs, String? rhs) {
    if (lhs != rhs) {
      if (Platform.isLinux) {
        phaseFiles = _openPaths()
            .where((path) => basename(path).startsWith('phase1-'))
            .toList();
      }
      throw const FormatException('Comparison across merge runs failed.');
    }
    return 0;
  }
}
