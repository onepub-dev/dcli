// @dart=3.0

import 'package:dcli_core/dcli_core.dart';

import '../environment.dart';

class ProcessSettings {
  final String command;

  final List<String> args;

  late final String workingDirectory;

  // environment variables
  ProcessEnvironment environment;

  var runInShell = false;

  var detached = false;

  var terminal = false;

  var includeParentEnvironment = true;

  ProcessSettings(this.command,
      {this.args = const <String>[],
      String? workingDirectory,
      this.runInShell = false,
      this.detached = false,
      this.terminal = false,
      this.includeParentEnvironment = true,
      ProcessEnvironment? environment})
      : environment = environment ?? ProcessEnvironment() {
    this.workingDirectory = workingDirectory ??= pwd;
  }

  /// If we are running with mode terminal or detached then
  /// we don't have access to the stdio streams.
  bool get hasStdio => !(terminal | detached);
}
