import 'dart:io';

import 'package:dcli_core/dcli_core.dart';

import '../process_settings.dart';

class ProcessRunner {
  final ProcessSettings settings;

  Process? process;

  ProcessRunner(this.settings);

  /// RunnableProcess has already resolved the command and expanded arguments.
  /// Re-parsing here can strip quotes or expand a literal glob a second time.
  Future<void> start() async {
    assert(
      !(settings.terminal && settings.detached),
      'You cannot enable terminal and detached at the same time.',
    );

    var mode = settings.detached
        ? ProcessStartMode.detached
        : ProcessStartMode.normal;

    if (settings.terminal) {
      mode = ProcessStartMode.inheritStdio;
    }

    try {
      process = await Process.start(
        settings.command,
        settings.args,
        runInShell: settings.runInShell,
        workingDirectory: settings.workingDirectory,
        mode: mode,
        environment: settings.environment.envVars,
        includeParentEnvironment: settings.includeParentEnvironment,
      );
    } on ProcessException catch (e) {
      if (e.errorCode == 2) {
        final ep = e;
        throw RunException.withArgs(
          ep.executable,
          ep.arguments,
          ep.errorCode,
          'Could not find ${ep.executable} on the path.',
        );
      } else {
        throw RunException.withArgs(
          e.executable,
          e.arguments,
          e.errorCode,
          e.message,
        );
      }
    }
  }
}
