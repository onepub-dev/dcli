/*
 * Copyright (c) 2025 S. Brett Sutton 2022+
 *
 * This software is licensed under the MIT License.
 * SPDX-License-Identifier: MIT
 */

import 'dart:io';

import 'package:file/local.dart';
import 'package:glob/glob.dart';
import 'package:path/path.dart';

import '../../dcli.dart';

/// Class to parse a OS command, contained in a string, which we need to pass
/// into the dart Process.start method as a application name and a series
/// of arguments.
class ParsedCliCommand {
  /// The commdand that we parsed from the command line
  late String cmd;

  /// The args that we parsed from the command line
  var args = <String>[];

  /// The escape character use for command lines
  static const escapeCharacter = '^';

  ///
  /// Throws [RunException].
  /// @Throwing(ArgumentError)
  /// @Throwing(InvalidArgumentException)
  /// @Throwing(PathException)
  /// @Throwing(RunException)
  ParsedCliCommand(String command, String? workingDirectory) {
    workingDirectory ??= pwd;
    if (!exists(workingDirectory)) {
      throw RunException(
        command,
        -1,
        "The workingDirectory ${truepath(workingDirectory)} doesn't exists.",
      );
    }
    final qargs = _parse(command);
    args = _expandGlobs(qargs, workingDirectory);
  }

  /// when passed individual args we respect any quotes that are
  /// passed as they have been put there with intent.
  /// Throws [RunException].
  /// @Throwing(ArgumentError)
  /// @Throwing(PathException)
  /// @Throwing(RunException)
  ParsedCliCommand.fromParsed(
    this.cmd,
    List<String> rawArgs,
    String? workingDirectory,
  ) {
    workingDirectory ??= pwd;
    if (!exists(workingDirectory)) {
      throw RunException(
        '$cmd ${rawArgs.join(' ')}',
        -1,
        "The workingDirectory ${truepath(workingDirectory)} doesn't exists.",
      );
    }

    final qargs = _QArg.translate(rawArgs);
    args = _expandGlobs(qargs, workingDirectory);
  }

  /// parses the given command breaking them done into words
  List<_QArg> _parse(String commandLine) {
    final parts = <_QArg>[];

    /// The word we are adding characters to, null when between words.
    String? currentWord;
    var wasQuoted = false;

    /// The quote character that we are currently inside of, if any.
    String? quote;
    var escaped = false;

    void endWord() {
      if (currentWord != null) {
        parts.add(_QArg.fromParsed(currentWord!, wasQuoted: wasQuoted));
      }
      currentWord = null;
      wasQuoted = false;
    }

    for (var i = 0; i < commandLine.length; i++) {
      final char = commandLine[i];

      if (escaped) {
        currentWord = (currentWord ?? '') + char;
        escaped = false;
      } else if (char == escapeCharacter) {
        escaped = true;
      } else if (quote != null) {
        /// Everything, including the other type of quote, is literal
        /// until we see the matching quote.
        if (char == quote) {
          quote = null;
        } else {
          currentWord = currentWord! + char;
        }
      } else if (char == ' ') {
        endWord();
      } else if (char == '"' || char == "'") {
        /// Quoted text is part of the current word, as it is in bash.
        quote = char;
        wasQuoted = true;
        currentWord ??= '';
      } else {
        currentWord = (currentWord ?? '') + char;
      }
    }
    endWord();

    if (parts.isEmpty) {
      throw InvalidArgumentException('The string did not contain a command.');
    }
    cmd = parts[0].arg;

    if (parts.length > 1) {
      return parts.sublist(1);
    } else {
      return <_QArg>[];
    }
  }

  ///
  /// to emulate bash and support what most cli apps support we expand
  /// globs.
  /// Any argument that contains *, ? or [ will
  /// be expanded.
  /// See https://github.com/onepub-dev/dcli/issues/56
  ///
  /// @Throwing(ArgumentError)
  /// @Throwing(PathException)
  List<String> _expandGlobs(List<_QArg> qargs, String? workingDirectory) {
    final expanded = <String>[];

    for (final qarg in qargs) {
      if (qarg.wasQuoted!) {
        expanded.add(qarg.arg);
      } else {
        expanded.addAll(qarg.expandGlob(workingDirectory));
      }
    }
    return expanded;
  }
}


class _QArg {
  bool? wasQuoted;

  late String arg;

  _QArg(String iarg) {
    wasQuoted = false;
    arg = iarg.trim();

    if (arg.startsWith('"') && arg.endsWith('"')) {
      wasQuoted = true;
    }
    if (arg.startsWith("'") && arg.endsWith("'")) {
      wasQuoted = true;
    }

    if (wasQuoted!) {
      arg = arg.substring(1, arg.length - 1);
    }
  }

  _QArg.fromParsed(this.arg, {required this.wasQuoted});

  /// We only do glob expansion if the arg contains at least one of
  /// *, [, ?
  ///
  /// Note: under Windows powershell does perform glob expansion so we need
  /// to supress glob expansion.
  bool get needsExpansion =>
      !Settings().isWindows &&
      (arg.contains('*') || arg.contains('[') || arg.contains('?'));

  static List<_QArg> translate(List<String?> args) {
    final qargs = <_QArg>[];
    for (final arg in args) {
      final qarg = _QArg(arg!);
      qargs.add(qarg);
    }
    return qargs;
  }

  /// @Throwing(ArgumentError)
  /// @Throwing(PathException)
  Iterable<String> expandGlob(String? workingDirectory) {
    final expanded = <String>[];
    if (arg == '~' ||
        arg.startsWith('~/') ||
        (Settings().isWindows && arg.startsWith('~\\'))) {
      arg = '$HOME${arg.substring(1)}';
    }
    if (needsExpansion) {
      final files = _expandGlob(workingDirectory!);

      /// translate the files to relative paths if appropriate.
      for (var file in files) {
        if (isWithin(workingDirectory, file!)) {
          file = relative(file, from: workingDirectory);
        }
        expanded.add(file);
      }
    } else {
      expanded.add(arg);
    }
    return expanded;
  }

  /// @Throwing(ArgumentError)
  /// @Throwing(PathException)
  Iterable<String?> _expandGlob(String workingDirectory) {
    final glob = Glob(arg);

    /// we are interested in the last part of the arg.
    /// e.g. of  path/.* we want the .*
    final includeHidden = basename(arg).startsWith('.');

    var files = <FileSystemEntity>[];

    files = glob.listFileSystemSync(
      const LocalFileSystem(),
      root: workingDirectory,
    );

    if (files.isEmpty) {
      // if no matches the bash spec says return
      // the original arg.
      return [arg];
    } else {
      return files
          .where((f) => includeHidden || !isHidden(workingDirectory, f))
          .map((f) => f.path);
    }
  }

  // check if the entity is a hidden file (.xxx) or
  // if lives in a hidden directory.
  /// @Throwing(ArgumentError)
  /// @Throwing(PathException)
  bool isHidden(String workingDirectory, FileSystemEntity entity) {
    final relativePath = truepath(
      relative(entity.path, from: workingDirectory),
    );

    final parts = relativePath.split(separator);

    var isHidden = false;
    for (final part in parts) {
      if (part.startsWith('.')) {
        isHidden = true;
        break;
      }
    }
    return isHidden;
  }
}
