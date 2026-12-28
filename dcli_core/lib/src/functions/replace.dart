/*
 * Copyright (c) 2025 S. Brett Sutton 2022+
 *
 * This software is licensed under the MIT License.
 * SPDX-License-Identifier: MIT
 */

import 'dart:ffi';
import 'dart:io';

import 'package:ffi/ffi.dart';

import '../../dcli_core.dart';

///
/// Does an insitu replacement on the file located at [path].
///
/// [replace] searches the file at [path] for any occurances
/// of [existing] and replaces them with [replacement].
///
/// By default we only replace the first occurance of [existing] on each line.
/// To replace every (non-overlapping) occurance of [existing] on a
/// line then set [all] to true;
///
/// The [replace] method returns the no. of lines modified.
/// Ordinary POSIX permission bits are preserved, including read-only modes.
/// Ownership, ACLs and privileged set-ID bits are not preserved.
///
/// The [existing] argument can be a simple String which or a regex.
///
/// ```dart
/// replace(pathToFile, 'change me', 'changed');
/// replace(pathToFile, RegExp(r'change \w+'), 'changed');
/// ```
///
/// During the process a temporary file called [path].tmp is created
/// in the directory of [path].
/// The modified file is written to [path].tmp.
/// Once the replacement completes successfully the file at [path]
/// is renamed to [path].bak, [path].tmp is renamed to [path] and then
/// [path].bak is deleted.
///
/// The above process essentially makes replace atomic so it should
/// be impossible to loose your file. If replace does crash you may
/// have to delete [path].tmp or [path].bak but this is highly unlikely.
///
int replace(
  String path,
  Pattern existing,
  String replacement, {
  bool all = false,
}) => _Replace().replace(path, existing, replacement, all: all);

class _Replace extends DCliFunction {
  int replace(
    String path,
    Pattern existing,
    String replacement, {
    bool all = false,
  }) {
    var changes = 0;
    final tmp = '$path.tmp';
    if (exists(tmp)) {
      delete(tmp);
    }
    // Create an empty staged file and make it private before writing data.
    // Apply the original ordinary POSIX permission bits only after writing.
    // Do not carry privileged set-ID bits to a newly owned file. Windows ACL
    // behaviour remains unchanged; POSIX mode bits do not model Windows ACLs.
    final originalMode =
        Platform.isWindows ? null : File(path).statSync().mode & 0x1ff;
    if (originalMode == null) {
      touch(tmp, create: true);
    } else {
      File(tmp).createSync(exclusive: true);
      _chmodReplace(tmp, 0x180); // 0600, before writing content.
    }
    withOpenLineFile(tmp, (tmpFile) {
      // readAll manages its own read-only stream. Do not open the source
      // with the default append-mode handle (read-only files are valid input).
      LineFile(path).readAll((line) {
        String newline;
        if (all) {
          newline = line.replaceAll(existing, replacement);
        } else {
          newline = line.replaceFirst(existing, replacement);
        }
        if (newline != line) {
          changes++;
        }

        tmpFile.append(newline);
        return true;
      });
    });

    if (changes != 0) {
      if (originalMode != null) {
        _chmodReplace(tmp, originalMode);
      }
      move(path, '$path.bak');
      move(tmp, path);
      delete('$path.bak');
    } else {
      delete(tmp);
    }
    return changes;
  }
}

/// Set POSIX permissions without an external command or a full-file copy.
/// Darwin uses a 16-bit mode_t; Linux/Android use a 32-bit mode_t.
void _chmodReplace(String path, int mode) {
  final pointer = path.toNativeUtf8();
  try {
    final libc = DynamicLibrary.process();
    final chmod =
        Platform.isMacOS || Platform.isIOS
            ? libc.lookupFunction<
              Int32 Function(Pointer<Utf8>, Uint16),
              int Function(Pointer<Utf8>, int)
            >('chmod')
            : libc.lookupFunction<
              Int32 Function(Pointer<Utf8>, Uint32),
              int Function(Pointer<Utf8>, int)
            >('chmod');
    if (chmod(pointer, mode) != 0) {
      throw FileSystemException('Unable to preserve file permissions', path);
    }
  } finally {
    calloc.free(pointer);
  }
}
