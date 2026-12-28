/*
 * Copyright (c) 2025 S. Brett Sutton 2022+
 *
 * This software is licensed under the MIT License.
 * SPDX-License-Identifier: MIT
 */

import 'dart:async';
import 'dart:developer';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:path/path.dart';
import 'package:stack_trace/stack_trace.dart';

import '../../dcli.dart';
import 'isolate_id.dart';

/// A [NamedLock] can be used to control access to a resource
/// across processes and isolates.
///
/// A [NamedLock] uses a combination of a UDP socket and a files
/// to provide a locking mechanism that is guarenteed to work across
/// isolates in the same process as well as between processes.
///
/// If you only need locking 'within' an isolate that you should
/// avoid using [NamedLock] as it is a realitively slow locking
/// mechanism as it creates a file to represent a lock.
///
/// To ensure that [NamedLock]s hold across processes and isolates
/// we use a two part locking mechanism.
/// The first part is a UDP socket (on port 63424) that we
/// refere to a hard lock.  The same hard lock is used for all
/// [NamedLock]s and as such is a potential bottle neck. To limit
/// this bottle neck we hold the hard lock for as short a period as possible.
/// The hard lock is only used to create and delete the file based lock.
/// As soon as a file based lock transition completes the hard lock is released.
///
/// On linux a traditional file lock will not block isolates
/// in the same process from locking the same file hence we need
class NamedLock {
  static const _processStartIdentityPrefix = 'process-start-identity:';

  /// The tcp socket  port we use to implement
  /// a hard lock. A port can only be opened once
  /// so its the perfect way to create a lock that works
  /// across processes and isolates.
  final port = 9003;

  late String _lockPath;

  /// The name of the lock.
  final String name;

  final String _description;

  /// We use this to allow a lock to be-reentrant within an isolate.
  /// A non-zero value means we have the lock.
  /// We maintain a lock count per absolute lock file path, so two locks with
  /// the same name in different directories do not share ownership.
  static final Map<String, int> _lockCounts = {};

  /// A final release can suspend while waiting for the serialization socket.
  /// Do not admit another callback as reentrant during that transition.
  static final Map<String, Future<void>> _releasing = {};

  /// If an unrecoverable/timeout release failed, retain ownership until a
  /// subsequent call retries cleanup or the owning process exits.
  static final Set<String> _pendingReleases = {};

  /// The duration to wait for a lock before timing out.
  final Duration _timeout;

  /// [lockPath] is the path of the directory used
  /// to store the lock file.
  /// If no lockPath is given then [Directory.systemTemp]/dcli/locks is used
  /// to store locks.
  /// All code that shares the lock MUST use the
  /// same [lockPath]. It is recommended that you
  /// pass an absolute path to ensure that the
  /// same path is used.
  /// The [name] is used as the suffix of the lockfile.
  /// The suffix allows multiple locks to share a single
  /// lockPath.
  /// The [description], if passed, is used in error messages
  /// to describe the lock.
  /// The [timeout] defines how long we will wait for
  /// a lock to become available. The default [timeout] is
  /// infinite (null).
  ///
  /// ```dart
  /// NamedLock(name: 'update-catalog').withLock(() {
  ///   if (!exists('catalog'))
  ///     createDir('catalog');
  ///   updateCatalog();
  /// });
  /// ```
  ///
  /// @Throwing(ArgumentError)
  NamedLock({
    required this.name,
    String? lockPath,
    String description = '',
    Duration timeout = const Duration(seconds: 30),
  }) : _timeout = timeout,
       _description = description {
    _lockPath = normalize(
      absolute(
        lockPath ?? join(rootPath, Directory.systemTemp.path, 'dcli', 'locks'),
      ),
    );
  }

  /// creates a lock file and then calls [fn]
  /// once [fn] returns the lock is released.
  /// If [waiting] is passed it will be used to write
  /// a log message to the console.
  ///
  /// @Throwing(ArgumentError)
  /// @Throwing(FormatException)
  /// @Throwing(LockException)
  /// @Throwing(TouchException)
  Future<void> withLockAsync(
    Future<void> Function() fn, {
    String? waiting,
  }) async {
    var lockHeld = false;
    try {
      verbose(() => 'lockcount = $_lockCountForName');

      _createLockPath();

      final releasing = _releasing[_lockKey];
      if (releasing != null) {
        await releasing;
      }
      if (_pendingReleases.contains(_lockKey)) {
        await _releaseLock();
      }

      if (_lockCountForName > 0 || (await _takeLock(waiting))) {
        lockHeld = true;
        incLockCount;

        await fn();
      }
    } finally {
      if (lockHeld) {
        await _releaseLock();
      }
      // just in case an async exception can be thrown
      // I'm uncertain if this is a reality.
      lockHeld = false;
    }
  }

  /// Returns a point-in-time observation of this lock.
  ///
  /// Observation does not acquire the lock and cannot prevent another process
  /// from acquiring or releasing it. Do not use this method to coordinate
  /// access to a resource; use [withLockAsync] for that purpose.
  ///
  /// A lock is reported as held only when its owner PID and process-start
  /// identity identify a currently running process. Orphaned and malformed
  /// lock files are ignored but are not deleted by this read-only operation.
  NamedLockObservation observe() {
    if (!exists(_lockPath)) {
      return NamedLockObservation.notHeld(name: name);
    }

    final locks = find(
      '*.$name',
      workingDirectory: _lockPath,
      includeHidden: true,
      recursive: false,
    ).toList();

    for (final lock in locks) {
      final parts = _lockFileParts(lock);
      if (parts == null || !_isOwnerLive(lock, parts.pid)) {
        continue;
      }

      final lockStat = stat(lock);
      if (lockStat.type == FileSystemEntityType.notFound) {
        continue;
      }
      return NamedLockObservation.held(
        name: name,
        ownerPid: parts.pid,
        ownerIsolateId: parts.isolateId,
        acquiredAt: lockStat.modified,
      );
    }

    return NamedLockObservation.notHeld(name: name);
  }

  /// @Throwing(ArgumentError)
  void _createLockPath() {
    if (!exists(_lockPath)) {
      try {
        createDir(_lockPath, recursive: true);
      } on CreateDirException catch (_) {
        /// we can get a race condition on the
        /// create so just ignore it because
        /// if the path already exists our job
        /// is down.
      }
    }
  }

  Future<void> _releaseLock() async {
    if (_lockCountForName == 0) {
      return;
    }
    if (_lockCountForName > 1) {
      decLockCount;
      return;
    }

    final existing = _releasing[_lockKey];
    if (existing != null) {
      await existing;
      return;
    }
    final release = _finishRelease();
    _releasing[_lockKey] = release;
    try {
      await release;
    } finally {
      unawaited(_releasing.remove(_lockKey));
    }
  }

  Future<void> _finishRelease() async {
    try {
      await _releaseLastLock();
      decLockCount;
      _pendingReleases.remove(_lockKey);
    } catch (_) {
      // A release failure is visible to the caller and must not convert an
      // on-disk held lock to a fictitious unheld in-memory lock.
      _pendingReleases.add(_lockKey);
      rethrow;
    }
  }

  Future<void> _releaseLastLock() async {
    final stopwatch = Stopwatch()..start();
    FileSystemException? sharingError;
    while (true) {
      try {
        final released = await _withHardLock(
          fn: () async => _deleteLockFile(_lockFilePath),
        );
        if (released) {
          verbose(() => 'Released lock: $_lockFilePath');
          return;
        }
      } on FileSystemException catch (error) {
        // _deleteLockFile only rethrows a Windows sharing violation. Keep
        // ownership, but let other names use the socket between attempts.
        sharingError = error;
      }
      if (stopwatch.elapsed >= _timeout) {
        break;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
    if (sharingError != null) {
      throw DeleteException(
        'NamedLock timed out deleting $_lockFilePath. Error: $sharingError',
      );
    }
    throw LockException('NamedLock timed out releasing $_lockFilePath');
  }

  /// A read-only observer or other OS process may briefly hold a file without
  /// delete sharing on Windows. Retain the error code instead of obscuring it
  /// in the general-purpose delete wrapper. The caller retries this one error
  /// only; every deletion attempt is serialized by the hard lock.
  void _deleteLockFile(String path) {
    try {
      File(path).deleteSync();
    } on FileSystemException catch (error) {
      if (Platform.isWindows && error.osError?.errorCode == 32) {
        rethrow;
      }
      throw DeleteException('An error occurred deleting $path. Error: $error');
    }
  }

  String get _lockKey => normalize(absolute(_lockFilePath));

  int get _lockCountForName => _lockCounts[_lockKey] ?? 0;

  /// increments the lock count and returns
  /// the new lock count.
  int get incLockCount {
    var lockCount = _lockCountForName;
    lockCount++;
    _lockCounts[_lockKey] = lockCount;
    verbose(() => 'Incremented lock: $lockCount');
    return lockCount;
  }

  /// decrements the lock count and returns
  /// the new lock count.
  int get decLockCount {
    var lockCount = _lockCountForName;
    lockCount--;
    if (lockCount == 0) {
      _lockCounts.remove(_lockKey);
    } else {
      _lockCounts[_lockKey] = lockCount;
    }

    verbose(() => 'Decremented lock: $_lockCountForName');
    return lockCount;
  }

  /// @Throwing(ArgumentError)
  String get _lockFilePath {
    // lock file is in the directory above the project
    // as during preparing we delete the project directory.

    final isolate = isolateID;

    return join(_lockPath, 'pid.$pid.isolate.$isolate.name.$name');
  }

  _LockFileParts? _lockFileParts(String lockfilePath) {
    final parts = basename(lockfilePath).split('.');

    if (parts.length >= 6 &&
        parts[0] == 'pid' &&
        parts[2] == 'isolate' &&
        parts[4] == 'name') {
      final pid = int.tryParse(parts[1]) ?? 0;
      final isolateId = int.tryParse(parts[3]) ?? 0;

      return _LockFileParts(pid, isolateId);
    }

    // Older versions created hidden lock files with a leading dot.
    final offset = parts.first.isEmpty ? 1 : 0;
    // It can't actually be one of our legacy lock files.
    if (parts.length < offset + 3) {
      return null;
    }

    final pid = int.tryParse(parts[offset]) ?? 0;
    final isolateId = int.tryParse(parts[offset + 1]) ?? 0;

    return _LockFileParts(pid, isolateId);
  }

  /// Attempts to take a project lock.
  /// We wait for upto 30 seconds for an existing lock to
  /// be released and then give up.
  ///
  /// We create the lock file in the virtual project directory
  /// in the form:
  /// `pid.<pid>.isolate.<isolate>.name.<name>`
  ///
  /// The file contains the process start identity so a recycled PID is not
  /// mistaken for the process that originally created the lock.
  ///
  /// If we find an existing lock file we check if the process
  /// that owns it is still running. If it isn't we
  /// take a lock and delete the orphaned lock.
  /// Throws [LockException].
  /// @Throwing(ArgumentError)
  /// @Throwing(FormatException)
  /// @Throwing(LockException)
  /// @Throwing(TouchException)
  Future<bool> _takeLock(String? waiting) async {
    var taken = false;
    verbose(() => '_takeLock called');

    var finalwaiting = waiting;

    // wait for the lock to release or the timeout to expire
    var waitCount = 1;

    // we will be retrying every 100 ms.
    waitCount = _timeout.inMilliseconds ~/ 100;
    // ensure at least one retry
    if (waitCount == 0) {
      waitCount = 1;
    }

    /// If a valid lock file exists we don't even try to take
    /// a hard lock.
    /// This is to avoid a pseudp race condition under heavy load
    /// where the lock owner can't get the hardlock as
    /// all of the contenders constantly have it locked.
    /// On Windows, reading the file outside the socket can prevent the owner
    /// from deleting it, so contender reads must serialize with deletion.
    while (!taken && waitCount > 0) {
      if (Platform.isWindows || !_validLockFileExists) {
        verbose(() => 'entering withHardLock waitCount: $waitCount');

        /// Take a hard lock and attempt to create a lock file.
        await _withHardLock(
          fn: () async {
            // check for a lock files again as one may have
            // been created between checking for their existence
            // and the hard lock been taken.
            final locks = find(
              '*.$name',
              workingDirectory: _lockPath,
              includeHidden: true,
              recursive: false,
            ).toList();
            verbose(() => red('found lock files $locks'));

            var lockFiles = locks.length;

            if (lockFiles == 0) {
              // no other lock exists so we have taken a lock.
              taken = true;
            } else {
              // we have found another lock file so check if it is held
              // be a running process
              lockFiles = _clearStaleLocks(locks, lockFiles);
              if (lockFiles == 0) {
                taken = true;
              }
            }

            if (taken) {
              verbose(
                () => 'Taking lock ${basename(_lockFilePath)} for $isolateID',
              );

              verbose(
                () =>
                    'Lock Source: '
                    '''${Trace.current().frames.length > 1 ? Trace.current().frames[min(Trace.current().frames.length - 1, 8)] : 'Unknown'}''',
              );
              _createLockFile();
            }
          },
        );
      } else {
        verbose(() => 'existing lock file exist so waiting');
      }

      /// sleep for 100ms and then we will try again.
      await Future.delayed(const Duration(milliseconds: 100), () {});
      if (finalwaiting != null) {
        // only print waiting message once.
        finalwaiting = null;
      }

      waitCount--;
    }

    if (!taken) {
      if (waitCount == 0) {
        throw LockException(
          'NamedLock timed out on $_description '
          '${truepath(_lockPath)} as it is currently held',
        );
      } else {
        throw LockException(
          'Unable to lock $_description '
          '${truepath(_lockPath)} as it is currently held',
        );
      }
    }

    return taken;
  }

  /// Check if there is a valid lock file and if so
  /// if it has a live owner.
  bool get _validLockFileExists {
    // check for other lock files
    final locks = find(
      '*.$name',
      workingDirectory: _lockPath,
      includeHidden: true,
      recursive: false,
    ).toList();

    for (final lock in locks) {
      final lockFileParts = _lockFileParts(lock);
      if (lockFileParts == null) {
        /// isn't a valid lock file so ignore.
        continue;
      }
      if (_isSelf(lockFileParts.pid, lockFileParts.isolateId)) {
        continue;
      }

      if (_isOwnerLive(lock, lockFileParts.pid)) {
        return true;
      }
    }
    return false;
  }

  bool _isSelf(int lockPid, int lockIsolateId) =>
      lockIsolateId == isolateID && lockPid == pid;

  /// @Throwing(ArgumentError)
  int _clearStaleLocks(List<String> locks, int lockFiles) {
    var lockFiles0 = lockFiles;
    for (final lock in locks) {
      final lockFileParts = _lockFileParts(lock);
      if (lockFileParts == null) {
        /// isn't a valid lock file so ignore.
        continue;
      }
      if (_isSelf(lockFileParts.pid, lockFileParts.isolateId)) {
        // ignore our own lock.
        lockFiles0--;
        continue;
      }

      if (!_isOwnerLive(lock, lockFileParts.pid)) {
        // If the foreign lock file was left orphaned
        // then we delete it.
        if (exists(lock)) {
          verbose(() => red('Clearing old lock file: $lock'));
          try {
            _deleteLockFile(lock);
          } on FileSystemException {
            // This stale file still has an open Windows handle. Do not count
            // it as removed; retry on the next acquisition attempt instead
            // of blocking all named locks on this socket.
            continue;
          }
        }
        lockFiles0--;
      }
    }
    return lockFiles0;
  }

  void _createLockFile() {
    final identity = ProcessHelper().getProcessStartIdentity(pid);
    if (identity == null) {
      touch(_lockFilePath, create: true);
      return;
    }

    _lockFilePath.write('$_processStartIdentityPrefix$identity', newline: '');
  }

  bool _isOwnerLive(String lockFile, int lockOwnerPid) {
    final processHelper = ProcessHelper();
    String lockContents;
    try {
      lockContents = File(lockFile).readAsStringSync().trim();
    } on FileSystemException catch (error) {
      // A failed read is not evidence of a dead owner. Only an explicit
      // file/path-not-found error proves the lock has vanished. For sharing
      // or permission errors retain it while its PID is live; a later
      // successful read checks start identity as usual.
      final code = error.osError?.errorCode;
      if (code == 2 || (Platform.isWindows && code == 3)) {
        return false;
      }
      return processHelper.isRunning(lockOwnerPid);
    } on FormatException {
      return processHelper.isRunning(lockOwnerPid);
    }
    if (!lockContents.startsWith(_processStartIdentityPrefix)) {
      // Legacy lock files contain no process start identity.
      return processHelper.isRunning(lockOwnerPid);
    }

    final lockIdentity = lockContents.substring(
      _processStartIdentityPrefix.length,
    );
    final currentIdentity = processHelper.getProcessStartIdentity(lockOwnerPid);

    // If the OS won't expose the identity, fall back to a liveness probe and
    // conservatively retain a lock owned by a running process.
    return currentIdentity == null
        ? processHelper.isRunning(lockOwnerPid)
        : currentIdentity == lockIdentity;
  }

  /// Call [fn] with a hard lock held.
  Future<bool> _withHardLock({required Future<void> Function() fn}) async {
    ServerSocket? socket;

    try {
      verbose(() => 'attempt bindSocket');
      socket = await _bindSocket();
      if (socket != null) {
        verbose(
          () => blue('''
Hardlock taken for $name in ${Service.getIsolateId(Isolate.current)}'''),
        );
        await fn();
        return true;
      }
      return false;
    } finally {
      if (socket != null) {
        await socket.close();
        verbose(
          () => blue('''
Hardlock released  for $name in ${Service.getIsolateId(Isolate.current)}'''),
        );
      }
    }
  }

  Future<ServerSocket?> _bindSocket() async {
    ServerSocket? socket;
    try {
      socket = await ServerSocket.bind('127.0.0.1', port);
    } on SocketException catch (e) {
      /// no op. We expect this if the hardlock is already held.
      verbose(e.toString);
    }
    return socket;
  }
}

class _LockFileParts {
  int pid;

  int isolateId;

  _LockFileParts(this.pid, this.isolateId);
}

/// A read-only, point-in-time observation of a [NamedLock].
///
/// The observed state may change immediately after [NamedLock.observe]
/// returns. It is suitable for diagnostics and monitoring, not coordination.
class NamedLockObservation {
  /// The name of the observed lock.
  final String name;

  /// Whether the lock had a live owner when it was observed.
  final bool isHeld;

  /// The process that owned the lock when it was observed.
  final int? ownerPid;

  /// The isolate that owned the lock when it was observed.
  final int? ownerIsolateId;

  /// The approximate time at which the lock was acquired.
  ///
  /// This is derived from the lock file's modification time.
  final DateTime? acquiredAt;

  /// Creates an observation of a lock held by a live owner.
  const NamedLockObservation.held({
    required this.name,
    required int this.ownerPid,
    required int this.ownerIsolateId,
    required DateTime this.acquiredAt,
  }) : isHeld = true;

  /// Creates an observation of a lock without a live owner.
  const NamedLockObservation.notHeld({required this.name})
    : isHeld = false,
      ownerPid = null,
      ownerIsolateId = null,
      acquiredAt = null;
}

///
class LockException extends DCliException {
  ///
  LockException(super.message);
}
