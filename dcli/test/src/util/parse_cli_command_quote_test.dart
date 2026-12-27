import 'dart:io';

import 'package:dcli/src/util/parse_cli_command.dart';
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
}
