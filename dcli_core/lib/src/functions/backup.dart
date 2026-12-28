/*
 * Copyright (c) 2025 S. Brett Sutton 2022+
 *
 * This software is licensed under the MIT License.
 * SPDX-License-Identifier: MIT
 */

import 'dart:io';

import 'package:dcli_common/dcli_common.dart';
import 'package:path/path.dart';

import '../../dcli_core.dart';

/// Provide a very simple mechanism to backup a single file.
///
/// The backup is placed in '.bak' subdirectory under the passed
/// [pathToFile]'s directory.
///
/// Be cautious that you don't nest backups of the same file
/// in your code as we always use the same backup target.
/// Instead use [withFileProtectionAsync].
///
/// We also renamed the backup to `<filename>.bak` to ensure
/// the backupfile doesn't interfere with dev tools
/// (e.g. we don't want an extra pubspec.yaml hanging about)
///
/// If a file at [pathToFile] doesn't exist then a [BackupFileException]
/// is thrown unless you pass the [ignoreMissing] flag.
///
/// See: [restoreFile]
///   [withFileProtectionAsync]
///
/// @Throwing(ArgumentError)
void backupFile(String pathToFile, {bool ignoreMissing = false}) {
  if (!exists(pathToFile)) {
    throw BackupFileException(
      'The backup file ${truepath(pathToFile)} is missing',
    );
  }
  final pathToBackupFile = _backupFilePath(pathToFile);
  if (exists(pathToBackupFile)) {
    delete(pathToBackupFile);
  }
  if (!exists(dirname(pathToBackupFile))) {
    createDir(dirname(pathToBackupFile));
  }

  verbose(() => 'Backing up ${truepath(pathToFile)}');
  copy(pathToFile, pathToBackupFile);
}

/// Designed to work with [backupFile] to restore
/// a file from backup.
/// The existing file is deleted and restored
/// from the `.bak/<filename>.bak` file created when
/// you called [backupFile].
///
/// Consider using [withFileProtectionAsync] for a more robust solution.
///
/// When the last .bak file is restored, the .bak directory
/// will be deleted. If you don't restore all files (your app crashes)
/// then a .bak directory and files may be left hanging around and you may
/// need to manually restore these files.
/// If the backup file doesn't exists this function throws
/// a [RestoreFileException] unless you pass the [ignoreMissing]
/// flag.
/// @Throwing(ArgumentError)
void restoreFile(String pathToFile, {bool ignoreMissing = false}) {
  final pathToBackupFile = _backupFilePath(pathToFile);

  if (exists(pathToBackupFile)) {
    if (exists(pathToFile)) {
      delete(pathToFile);
    }

    move(pathToBackupFile, pathToFile);

    if (isEmpty(dirname(pathToBackupFile))) {
      deleteDir(dirname(pathToBackupFile));
    }
    verbose(() => 'Restoring  ${truepath(pathToFile)}');
  } else {
    if (ignoreMissing) {
      verbose(
        () => 'Missing restoreFile ${truepath(pathToBackupFile)} ignored.',
      );
    } else {
      throw RestoreFileException(
        'The backup file ${truepath(pathToBackupFile)} is missing',
      );
    }
  }
}

/// EXPERIMENTAL - use with caution and the api may change.
///
/// Allows you to nominate a list of files to be backed up
/// before an operation commences
/// and then restored whether the operation succeeds or throws.
/// If restoration succeeds, the original action error is rethrown unchanged.
/// If restoration fails, remaining entries are still attempted and a
/// [RestoreFileException] reports the failures and retained backup location.
///
/// Currently the files a protected by making a copy of each file/directory
/// into a unique system temp directory and then moved back once the
/// [action] has completed.
///

///
/// [withFileProtectionAsync] is safe to use in a nested fashion as each call
/// to [withFileProtectionAsync] creates its own separate backup area.
///
/// If the VM aborts during execution of the [action] you will find
/// the backed up files in the system temp directory under a directory named
/// .withFileProtection'. You may need to use the time stamp to determine which
/// directory is the right one if you have had mulitple failures.
/// Under normal circumstances the temp directory is delete once the action
/// completes.
///
/// The [protected] list can contain files, directories.
///
/// If the entry is a directory then all children (files and directories)
/// are protected.
///
/// Entries in the [protected] list may be relative or absolute.
///
/// If [protected] contains a file or directory that doesn't exist
/// and the [action] subsequently creates those entities, then those files
/// and/or directories will be deleted after [action] completes.
///
/// This function can be useful for doing dry-run operations
/// where you need to ensure the filesystem is restore to its
/// prior state after the dry-run completes.
///
// ignore: flutter_style_todos
/// TODO(bsutton): make this work for other than current drive under Windows
///
/// @Throwing(BackupFileException)
Future<R> withFileProtectionAsync<R>(
  List<String> protected,
  Future<R> Function() action, {
  String? workingDirectory,
}) async {
  // removed glob support for the moment.
  // This is because if one of the protected entries is missing
  // then we are assuming its a glob.
  // We should probably change to accepting a Pattern
  // and the have the user pass an actual Glob.
  // Problem with this is that find uses a subset of Glob.
  // so for the moment, no glob support
  // a glob pattern as supported by the [find] command.
  // We only support searching for files by the glob pattern (not directories).
  // If the entry is a glob pattern then it is applied recusively.

  final workingDirectory0 = normalize(absolute(workingDirectory ?? pwd));
  final requested = List<String>.of(protected);
  final result = await withTempDirAsync((backupDir) async {
    verbose(() => 'withFileProtection: backing up to $backupDir');

    // Resolve/validate all paths before any backup or callback. The same
    // immutable snapshot drives restoration, even if the callback mutates
    // its input list or changes the current directory.
    final protectedPaths = <Paths>[];
    final sources = <String>{};
    for (final path in requested) {
      final paths = _protectedPaths(path, workingDirectory0, backupDir);
      if (sources.add(paths.sourcePath)) {
        protectedPaths.add(paths);
      }
    }

    /// backup the protected files
    /// to a backupDir
    for (final paths in protectedPaths) {
      if (!exists(paths.sourcePath)) {
        /// the file/directory doesn't exist.
        /// During the restore process this path will be deleted
        /// so that once again they don't exist.
        continue;
      }

      if (isFile(paths.sourcePath)) {
        if (!exists(dirname(paths.backupPath))) {
          createDir(dirname(paths.backupPath), recursive: true);
        }

        /// the entity is a simple file.
        copy(paths.sourcePath, paths.backupPath);
      } else if (isDirectory(paths.sourcePath)) {
        /// the entity is a directory so copy the whole tree
        /// recursively.
        if (!exists(paths.backupPath)) {
          createDir(paths.backupPath, recursive: true);
        }
        copyTree(paths.sourcePath, paths.backupPath, includeHidden: true);
      } else {
        throw BackupFileException(
          'Unsupported entity type for ${paths.sourcePath}. '
          'Only files and directories are supported',
        );
      }
      // else {
      //   /// Must be a glob.
      //   for (final file in find(paths.source, includeHidden: true)
      //        .toList()) {
      //     // we need to determine the paths for each [file]
      //     // as the can have a different relative path as we
      //     // do a recursive search.
      //     final paths = _determinePaths(
      //         path: file, sourceDir: sourceDir, backupDir: backupDir);

      //     if (!exists(dirname(paths.target))) {
      //       createDir(dirname(paths.target), recursive: true);
      //     }
      //     copy(paths.source, paths.target);
      //   }
      // }
    }
    late R result;
    Object? actionError;
    StackTrace? actionStackTrace;
    try {
      result = await action();
    } catch (error, stackTrace) {
      actionError = error;
      actionStackTrace = stackTrace;
    }

    // Restore on both success and failure. One failed restore must not
    // prevent the remaining entries from being restored.
    final failures = <Object>[];
    for (final paths in protectedPaths) {
      try {
        _restoreProtectedPath(paths);
      } catch (error) {
        failures.add('${paths.sourcePath}: $error');
      }
    }
    if (failures.isNotEmpty) {
      throw RestoreFileException(
        'Unable to restore protected files. Backups retained at $backupDir: '
        '${failures.join('; ')}'
        '${actionError == null ? '' : '. Action also failed: $actionError'}',
        actionError: actionError,
        actionStackTrace: actionStackTrace,
        restoreFailures: failures,
        backupDirectory: backupDir,
      );
    }
    if (actionError != null) {
      Error.throwWithStackTrace(actionError, actionStackTrace!);
    }
    return result;
  }, keep: true);

  return result;
}

/// Keep normal relative paths in the documented relative backup subtree.
/// A normalized relative path beginning with `..` would leave that subtree;
/// map it through the absolute-path layout instead. Validate the final backup
/// path before creating or removing anything at that location.
Paths _protectedPaths(String path, String workingDirectory, String backupDir) {
  if (path.isEmpty) {
    throw ArgumentError.value(path, 'protected path', 'must not be empty');
  }
  final normalized = normalize(path);
  final relativePath = isRelative(normalized);
  final source = normalize(
    absolute(relativePath ? join(workingDirectory, normalized) : normalized),
  );
  final parentRelative = relativePath && split(normalized).first == '..';
  final paths = determinePaths(
    path: parentRelative ? source : normalized,
    workingDirectory: workingDirectory,
    backupDir: backupDir,
  );
  final backup = normalize(absolute(paths.backupPath));
  if (!isWithin(backupDir, backup)) {
    throw BackupFileException(
      'Backup path escapes its unique directory: $path',
    );
  }
  return Paths(source, backup);
}

/// Restore a file or a whole directory, including empty directories, without
/// following an action-created symlink or discarding the changed entity until
/// its replacement succeeds.
void _restoreProtectedPath(Paths paths) {
  if (!exists(paths.backupPath, followLinks: false)) {
    _deleteEntity(paths.sourcePath);
    return;
  }

  final parent = dirname(paths.sourcePath);
  if (!isDirectory(parent)) {
    createDir(parent, recursive: true);
  }
  final currentType = FileSystemEntity.typeSync(
    paths.sourcePath,
    followLinks: false,
  );
  Directory? staging;
  String? previous;
  var staged = false;
  var copiedBackup = false;
  try {
    if (currentType != FileSystemEntityType.notFound) {
      // Use the source filesystem for rollback. Renaming an action-created
      // directory or symlink within this directory does not traverse it.
      staging = Directory(parent).createTempSync('.dcli-restore-');
      previous = join(staging.path, 'previous');
      _renameEntity(paths.sourcePath, previous, currentType);
      staged = true;
    }

    if (isDirectory(paths.backupPath)) {
      // A whole-tree rename preserves empty directories. If the backup is on
      // another filesystem, copy all contents before cleanup. Keep the
      // backup intact if copying fails.
      try {
        Directory(paths.backupPath).renameSync(paths.sourcePath);
      } on FileSystemException {
        createDir(paths.sourcePath, recursive: true);
        copyTree(paths.backupPath, paths.sourcePath, includeHidden: true);
        copiedBackup = true;
      }
    } else {
      move(paths.backupPath, paths.sourcePath);
    }
  } catch (error, stackTrace) {
    try {
      if (staged) {
        _deleteEntity(paths.sourcePath);
        _renameEntity(previous!, paths.sourcePath, currentType);
      } else if (currentType == FileSystemEntityType.notFound) {
        _deleteEntity(paths.sourcePath);
      }
      staging?.deleteSync(recursive: true);
    } catch (rollbackError) {
      throw RestoreFileException(
        'Restore failed: $error. Rollback also failed: $rollbackError. '
        'Changed entity retained at $previous; backup at ${paths.backupPath}.',
      );
    }
    Error.throwWithStackTrace(error, stackTrace);
  }
  // The replacement succeeded; only now remove the action-created entity
  // and a cross-filesystem backup. Cleanup errors must not roll back an
  // already restored original, especially if backup deletion was partial.
  staging?.deleteSync(recursive: true);
  if (copiedBackup) {
    deleteDir(paths.backupPath);
  }
}

void _renameEntity(String from, String to, FileSystemEntityType type) {
  if (type == FileSystemEntityType.directory) {
    Directory(from).renameSync(to);
  } else if (type == FileSystemEntityType.link) {
    Link(from).renameSync(to);
  } else {
    File(from).renameSync(to);
  }
}

/// @Throwing(ArgumentError)
String _backupFilePath(String pathToFile) {
  final sourcePath = dirname(pathToFile);
  final destPath = join(sourcePath, '.bak');
  final filename = basename(pathToFile);

  return '${join(destPath, filename)}.bak';
}

/// Thrown by the [restoreFile] function when
/// the backup file is missing.
class RestoreFileException extends DCliException {
  /// Creates a [RestoreFileException] with the given
  /// message.
  RestoreFileException(
    super.message, {
    this.actionError,
    this.actionStackTrace,
    this.restoreFailures = const [],
    this.backupDirectory,
  });

  /// The original action failure, when restoration also failed.
  final Object? actionError;

  /// The original action stack trace, when restoration also failed.
  final StackTrace? actionStackTrace;

  /// Details of each protected entry that could not be restored.
  final List<Object> restoreFailures;

  /// Directory containing backups retained for recovery after failure.
  final String? backupDirectory;
}

/// Thrown by the [backupFile] function when
/// the file to be backed up is missing.
class BackupFileException extends DCliException {
  /// Creates a [BackupFileException] with the given
  /// message.
  BackupFileException(super.message);
}

void _deleteEntity(String path) {
  final type = FileSystemEntity.typeSync(path, followLinks: false);
  if (type == FileSystemEntityType.directory) {
    deleteDir(path);
  } else if (type == FileSystemEntityType.link) {
    Link(path).deleteSync();
  } else if (type == FileSystemEntityType.file) {
    delete(path);
  }
}
