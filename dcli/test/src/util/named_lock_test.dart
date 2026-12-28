#! /usr/bin/env dcli

@Timeout(Duration(minutes: 10))
library;

/* Copyright (C) S. Brett Sutton - All Rights Reserved
 * Unauthorized copying of this file, via any medium is strictly prohibited
 * Proprietary and confidential
 * Written by Brett Sutton <bsutton@onepub.dev>, Jan 2022
 */

import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:async/async.dart';
import 'package:dcli/dcli.dart';
import 'package:dcli_core/dcli_core.dart' as core;
import 'package:ffi/ffi.dart';
import 'package:path/path.dart' hide equals;
import 'package:test/test.dart';
import 'package:win32/win32.dart';

/// Throws [DCliException].
/// @Throwing(ArgumentError)
/// @Throwing(CreateDirException)
/// @Throwing(core.DCliException)
/// @Throwing(DeleteDirException)
/// @Throwing(DeleteException)
/// @Throwing(core.TouchException)
void main() {
  group('NamedLock', () {
    test('callback', () async {
      var called = false;
      await NamedLock(
        name: 'exception',
      ).withLockAsync(() async => called = true);
      expect(called, isTrue);
    });

    test('lock file is visible', () async {
      await core.withTempDirAsync((lockPath) async {
        String? lockFile;
        String? lockContents;

        await NamedLock(name: 'visible-lock', lockPath: lockPath).withLockAsync(
          () async {
            lockFile = find(
              '*.visible-lock',
              workingDirectory: lockPath,
              recursive: false,
            ).toList().single;
            lockContents = read(lockFile!).toParagraph();
          },
        );

        expect(
          basename(lockFile!),
          matches(RegExp(r'^pid\.\d+\.isolate\.\d+\.name\.visible-lock$')),
        );
        expect(lockContents, startsWith('process-start-identity:'));
      });
    });

    test('observe reports a live owner without acquiring the lock', () async {
      await core.withTempDirAsync((lockPath) async {
        final lock = NamedLock(name: 'observed-lock', lockPath: lockPath);

        expect(lock.observe().isHeld, isFalse);

        await lock.withLockAsync(() async {
          final beforeObservation = DateTime.now();
          final observation = lock.observe();

          expect(observation.isHeld, isTrue);
          expect(observation.name, 'observed-lock');
          expect(observation.ownerPid, pid);
          expect(observation.ownerIsolateId, isNotNull);
          expect(observation.acquiredAt, isNotNull);
          expect(
            observation.acquiredAt!.isAfter(
              beforeObservation.subtract(const Duration(seconds: 1)),
            ),
            isTrue,
          );
        });

        expect(lock.observe().isHeld, isFalse);
      });
    });

    test('observe ignores a stale lock from a reused pid', () async {
      await core.withTempDirAsync((lockPath) async {
        final staleLock = join(
          lockPath,
          'pid.$pid.isolate.0.name.observed-stale-lock',
        )..write('process-start-identity:not-the-current-process', newline: '');

        final observation = NamedLock(
          name: 'observed-stale-lock',
          lockPath: lockPath,
        ).observe();

        expect(observation.isHeld, isFalse);
        expect(exists(staleLock), isTrue);
      });
    });

    test('stale lock from a reused pid is cleared', () async {
      await core.withTempDirAsync((lockPath) async {
        join(
          lockPath,
          'pid.$pid.isolate.0.name.reused-pid',
        ).write('process-start-identity:not-the-current-process', newline: '');

        var called = false;
        await NamedLock(
          name: 'reused-pid',
          lockPath: lockPath,
        ).withLockAsync(() async => called = true);

        expect(called, isTrue);
      });
    });

    test('run process', () async {
      String? line;
      await NamedLock(name: 'exception').withLockAsync(() async {
        line = '"${Platform.resolvedExecutable}" --version'.firstLine;
      });
      expect(line, startsWith('Dart SDK version:'));
    });

    test('exception catch', () {
      expect(
        NamedLock(
          name: 'exception',
        ).withLockAsync(() async => throw DCliException('fake exception')),
        throwsA(isA<DCliException>()),
      );
    });

    test(
      'release waits for the hard lock instead of orphaning ownership',
      () async {
        await core.withTempDirAsync((lockPath) async {
          final lock = NamedLock(name: 'release-gate', lockPath: lockPath);
          ServerSocket? gate;
          Future<void>? closeGate;
          try {
            await lock.withLockAsync(() async {
              // Simulate a contender holding the serialization socket when the
              // active owner starts releasing its file.
              gate = await bindTestGate(lock.port);
              closeGate = Future<void>.delayed(
                const Duration(milliseconds: 300),
                () async {
                  await gate!.close();
                },
              );
            });
            expect(lock.observe().isHeld, isFalse);
            expect(Directory(lockPath).listSync(), <FileSystemEntity>[]);
          } finally {
            await closeGate;
          }
        });
      },
    );

    test('release timeout retains ownership and can be retried', () async {
      await core.withTempDirAsync((lockPath) async {
        final lock = NamedLock(
          name: 'release-timeout',
          lockPath: lockPath,
          timeout: const Duration(seconds: 2),
        );
        ServerSocket? gate;
        try {
          await expectLater(
            lock.withLockAsync(() async {
              gate = await bindTestGate(lock.port);
            }),
            throwsA(isA<LockException>()),
          );
          expect(lock.observe().isHeld, isTrue);
          expect(Directory(lockPath).listSync(), hasLength(1));
        } finally {
          await gate?.close();
        }
        // The previous callback has ended, but cleanup failed. A subsequent
        // call must clean up the retained ownership before admitting work.
        await lock.withLockAsync(() async {
          expect(lock.observe().isHeld, isTrue);
          expect(Directory(lockPath).listSync(), hasLength(1));
        });
        expect(lock.observe().isHeld, isFalse);
        expect(Directory(lockPath).listSync(), <FileSystemEntity>[]);
      });
    });

    test(
      'same name in independent directories has independent ownership',
      () async {
        await core.withTempDirAsync((firstPath) async {
          await core.withTempDirAsync((secondPath) async {
            final first = NamedLock(name: 'same-name', lockPath: firstPath);
            final second = NamedLock(name: 'same-name', lockPath: secondPath);
            await first.withLockAsync(() async {
              await second.withLockAsync(() async {
                expect(first.observe().isHeld, isTrue);
                expect(second.observe().isHeld, isTrue);
              });
              expect(first.observe().isHeld, isTrue);
              expect(second.observe().isHeld, isFalse);
            });
            expect(first.observe().isHeld, isFalse);
          });
        });
      },
    );

    test('Windows release waits for a reader without delete sharing', () async {
      await core.withTempDirAsync((lockPath) async {
        final lock = NamedLock(name: 'reader-gate', lockPath: lockPath);
        Future<void>? closeReader;
        try {
          await lock.withLockAsync(() async {
            final path = Directory(lockPath).listSync().single.path;
            final widePath = path.toNativeUtf16();
            final handle = CreateFile(
              PCWSTR(widePath),
              GENERIC_READ,
              FILE_SHARE_READ | FILE_SHARE_WRITE,
              null,
              OPEN_EXISTING,
              FILE_ATTRIBUTE_NORMAL,
              null,
            ).value;
            calloc.free(widePath);
            expect(handle.isValid, isTrue);
            // Deliberately hold a handle with no FILE_SHARE_DELETE, proving
            // the deletion race without relying on timing between isolates.
            closeReader = Future<void>.delayed(
              const Duration(milliseconds: 50),
              () async {
                try {
                  // Keep the reader open until an unrelated named lock
                  // acquires and releases. Retry must not monopolize the
                  // global serialization socket.
                  final unrelated = NamedLock(
                    name: 'unrelated-reader-gate',
                    lockPath: lockPath,
                    timeout: const Duration(seconds: 2),
                  );
                  await unrelated.withLockAsync(() async {
                    expect(lock.observe().isHeld, isTrue);
                  });
                } finally {
                  handle.close();
                }
              },
            );
          });
          expect(lock.observe().isHeld, isFalse);
          expect(Directory(lockPath).listSync(), <FileSystemEntity>[]);
        } finally {
          await closeReader;
        }
      });
    }, skip: !Platform.isWindows);

    test('Windows reader timeout retains lock for later cleanup', () async {
      await core.withTempDirAsync((lockPath) async {
        final lock = NamedLock(
          name: 'reader-timeout',
          lockPath: lockPath,
          timeout: const Duration(seconds: 2),
        );
        HANDLE? reader;
        final elapsed = Stopwatch();
        try {
          await expectLater(
            lock.withLockAsync(() async {
              final path = Directory(lockPath).listSync().single.path;
              final widePath = path.toNativeUtf16();
              try {
                reader = CreateFile(
                  PCWSTR(widePath),
                  GENERIC_READ,
                  FILE_SHARE_READ | FILE_SHARE_WRITE,
                  null,
                  OPEN_EXISTING,
                  FILE_ATTRIBUTE_NORMAL,
                  null,
                ).value;
              } finally {
                calloc.free(widePath);
              }
              expect(reader!.isValid, isTrue);
              elapsed.start();
            }),
            throwsA(isA<DeleteException>()),
          );
          expect(
            elapsed.elapsed,
            greaterThanOrEqualTo(const Duration(seconds: 2)),
          );
          expect(lock.observe().isHeld, isTrue);
          expect(Directory(lockPath).listSync(), hasLength(1));
        } finally {
          if (reader?.isValid ?? false) {
            reader!.close();
          }
        }
        await lock.withLockAsync(() async {
          expect(lock.observe().isHeld, isTrue);
        });
        expect(lock.observe().isHeld, isFalse);
        expect(Directory(lockPath).listSync(), <FileSystemEntity>[]);
      });
    }, skip: !Platform.isWindows);

    test(
      'Windows observation conservatively retains an unreadable live owner',
      () async {
        await core.withTempDirAsync((lockPath) async {
          final lock = NamedLock(name: 'exclusive-read', lockPath: lockPath);
          await lock.withLockAsync(() async {
            final path = Directory(lockPath).listSync().single.path;
            final widePath = path.toNativeUtf16();
            final handle = CreateFile(
              PCWSTR(widePath),
              GENERIC_READ,
              const FILE_SHARE_MODE(0),
              null,
              OPEN_EXISTING,
              FILE_ATTRIBUTE_NORMAL,
              null,
            ).value;
            calloc.free(widePath);
            expect(handle.isValid, isTrue);
            try {
              expect(lock.observe().isHeld, isTrue);
              expect(Directory(lockPath).listSync(), hasLength(1));
            } finally {
              handle.close();
            }
          });
          expect(Directory(lockPath).listSync(), <FileSystemEntity>[]);
        });
      },
      skip: !Platform.isWindows,
    );

    test('withLock', () async {
      await core.withTempDirAsync((fs) async {
        await core.withTempFileAsync((logFile) async {
          print('logfile: $logFile');
          logFile.truncate();

          final portBack = await spawn('background', logFile, fs);
          final portMid = await spawn('middle', logFile, fs);
          final portFore = await spawn('foreground', logFile, fs);

          await portBack.first;
          await portMid.first;
          await portFore.first;

          print('readling logfile');

          final actual = read(logFile).toList();

          expect(
            actual,
            unorderedEquals(<String>[
              'background + 0',
              'background + 1',
              'background + 2',
              'background + 3',
              'middle + 0',
              'middle + 1',
              'middle + 2',
              'middle + 3',
              'foreground + 0',
              'foreground + 1',
              'foreground + 2',
              'foreground + 3',
            ]),
          );
          for (var offset = 0; offset < actual.length; offset += 4) {
            final owner = actual[offset].split(' + ').first;
            expect(
              actual.sublist(offset, offset + 4),
              List.generate(4, (index) => '$owner + $index'),
            );
          }
          expect(Directory(fs).listSync(), <FileSystemEntity>[]);
        });
      });
    });

    test(
      'Thrash test',
      () async {
        if (exists(_lockCheckPath)) {
          deleteDir(_lockCheckPath);
        }

        createDir(_lockCheckPath, recursive: true);

        final group = FutureGroup<dynamic>();

        final workers = <Worker>[];
        for (var i = 0; i < 10; i++) {
          print('spawning worker $i');
          final workerIsolate = Isolate.spawn(worker, i, paused: true);
          final iWorker = Worker(await workerIsolate);
          workers.add(iWorker);
          group.add(iWorker.waitForExit());
        }
        group.close();

        await group.future;

        expect(exists(_lockFailedPath), equals(false));
      },
      timeout: const Timeout(Duration(minutes: 30)),
      skip: true,
    );
  });
}

// The serialization port is shared by every NamedLock, including parallel
// test files. Wait for it rather than failing the fixture on unrelated work.
Future<ServerSocket> bindTestGate(int port) async {
  final stopwatch = Stopwatch()..start();
  while (true) {
    try {
      return await ServerSocket.bind('127.0.0.1', port);
    } on SocketException {
      if (stopwatch.elapsed > const Duration(seconds: 5)) {
        rethrow;
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }
}

Future<ReceivePort> spawn(
  String message,
  String logFile,
  String lockPath,
) async {
  final back = await Isolate.spawn(writeToLog, (
    message,
    logFile,
    lockPath,
  ), paused: true);
  final port = ReceivePort();
  back
    ..addOnExitListener(port.sendPort)
    ..resume(back.pauseCapability!);
  return port;
}

Future<void> writeToLog((String, String, String) data) async {
  final (message, log, lockPath) = data;
  await NamedLock(name: 'test', lockPath: lockPath).withLockAsync(() async {
    var count = 0;
    for (var i = 0; i < 4; i++) {
      final l = '$message + ${count++}';
      print('isolate: $l');
      log.append(l);
      sleep(1);
    }
  });

  print('Finished Write to Log for $message');
}

const _lockCheckPath = '/tmp/lockcheck';
final String _lockFailedPath = join(_lockCheckPath, 'lock_failed');

/// must be a global function as we us it to spawn an isolate
/// Throws [DCliException].
/// @Throwing(ArgumentError)
/// @Throwing(core.DCliException)
/// @Throwing(core.TouchException)
Future<void> worker(int instance) async {
  print('starting worker instance $instance ${DateTime.now()}');
  await NamedLock(name: 'gshared-compile').withLockAsync(() async {
    print('acquired lock worker $instance  ${DateTime.now()}');
    final inLockPath = join(_lockCheckPath, 'inlock');

    /// If the [inLockPath] file exists
    /// then the lock has been breached.
    if (exists(inLockPath)) {
      touch(_lockFailedPath, create: true);
      throw DCliException(
        'NamedLock for $instance failed as another lock is active',
      );
    }

    touch(inLockPath, create: true);

    sleep(2);
    print('finished work $instance  ${DateTime.now()}');
    delete(inLockPath);
  });
  print('released lock $instance  ${DateTime.now()}');
}

class Worker {
  Isolate isolate;

  ReceivePort exitPort;

  Worker(this.isolate) : exitPort = ReceivePort() {
    isolate
      ..addOnExitListener(exitPort.sendPort)
      ..resume(isolate.pauseCapability!);
  }

  Future<dynamic> waitForExit() => exitPort.first;
}
