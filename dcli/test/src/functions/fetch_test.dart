@Timeout(Duration(seconds: 600))
library;

/* Copyright (C) S. Brett Sutton - All Rights Reserved
 * Unauthorized copying of this file, via any medium is strictly prohibited
 * Proprietary and confidential
 * Written by Brett Sutton <bsutton@onepub.dev>, Jan 2022
 */

import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:dcli/dcli.dart';
import 'package:dcli_core/dcli_core.dart' as core;
import 'package:path/path.dart' hide equals;
import 'package:test/test.dart';

/// @Throwing(ArgumentError)
/// @Throwing(CreateDirException)
/// @Throwing(DeleteDirException)
/// @Throwing(DeleteException)
/// @Throwing(core.TouchException)
void main() {
  late HttpServer fixtureServer;
  late HttpServer redirectServer;
  late String baseUrl;
  late Map<String, List<int>> fixtures;

  setUpAll(() async {
    final library = await Isolate.resolvePackageUri(
      Uri.parse('package:dcli/dcli.dart'),
    );
    final fixtureDirectory = join(
      dirname(dirname(library!.toFilePath())),
      'test',
      'src',
      'functions',
      'fetch_downloads',
    );
    fixtures = {
      for (final sample in ['sample.aac', 'sample.wav'])
        sample: File(join(fixtureDirectory, sample)).readAsBytesSync(),
    };
    fixtureServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    try {
      redirectServer = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    } catch (_) {
      await fixtureServer.close(force: true);
      rethrow;
    }
    baseUrl = 'http://127.0.0.1:${redirectServer.port}';

    // Serve the exact tracked WAV/AAC bytes. Preserve the previous external
    // GitHub raw URL's cross-origin redirect using a second ephemeral port.
    fixtureServer.listen((request) async {
      final bytes = fixtures[request.uri.path.substring(1)];
      if (bytes == null) {
        request.response.statusCode = HttpStatus.notFound;
      } else {
        request.response.headers.contentType = ContentType.binary;
        request.response.contentLength = bytes.length;
        // Exercise streaming rather than returning one synthesized payload.
        const chunkSize = 16 * 1024;
        for (var offset = 0; offset < bytes.length; offset += chunkSize) {
          final end = offset + chunkSize < bytes.length
              ? offset + chunkSize
              : bytes.length;
          request.response.add(bytes.sublist(offset, end));
          await request.response.flush();
        }
      }
      await request.response.close();
    });
    redirectServer.listen((request) async {
      final sample = request.uri.path.substring(1);
      if (fixtures.containsKey(sample)) {
        await request.response.redirect(
          Uri.parse('http://127.0.0.1:${fixtureServer.port}/$sample'),
        );
        return;
      }
      request.response.statusCode = sample == 'unavailable'
          ? HttpStatus.serviceUnavailable
          : HttpStatus.notFound;
      request.response.write('fixture HTTP error');
      await request.response.close();
    });
  });

  tearDownAll(() async {
    await redirectServer.close(force: true);
    await fixtureServer.close(force: true);
  });

  void expectFixture(String path, String sample, int expectedLength) {
    expect(fileLength(path), equals(expectedLength));
    expect(File(path).readAsBytesSync(), orderedEquals(fixtures[sample]!));
  }

  group('Fetch Single', () {
    // Don't know how to test this as it writes directly to stdout.
    // Need some way to hook Stdout
    test('Fetch One', () async {
      await core.withTempDirAsync((testRoot) async {
        await core.withTempFileAsync(
          (sampleAac) async {
            await fetch(url: '$baseUrl/sample.aac', saveToPath: sampleAac);
            expectFixture(sampleAac, 'sample.aac', 14951);
            delete(sampleAac);
          },
          create: false,
        );

        // await withTempFileAsync ((sampleWav) {
        //   fetch(url: '$baseUrl/sample.wav', saveToPath: sampleWav);
        //   expect(FileSync(sampleWav).length, equals(212948));
        //   delete(sampleWav);
        // }, create: false);
      });
    });

    test('Fetch One with Progress - acc', () async {
      await core.withTempDirAsync((testRoot) async {
        await core.withTempFileAsync(
          (sampleAac) async {
            await fetch(
              url: '$baseUrl/sample.aac',
              saveToPath: sampleAac,
              fetchProgress: (progress) {
                Terminal().overwriteLine('${progress.progress * 100} %');
              },
            );
            expectFixture(sampleAac, 'sample.aac', 14951);
            delete(sampleAac);
          },
          create: false,
        );
      });
    });
    test('Fetch One with Progress -wav', () async {
      await core.withTempFileAsync(
        (sampleWav) async {
          await fetch(
            url: '$baseUrl/sample.wav',
            saveToPath: sampleWav,
            fetchProgress: (progress) {
              Terminal().overwriteLine('${progress.progress * 100} %');
            },
          );
          expectFixture(sampleWav, 'sample.wav', 212948);
          delete(sampleWav);
        },
        create: false,
      );
    });
  });

  test('redirected stream reports complete progress and exact bytes', () async {
    final events = <FetchProgress>[];
    await core.withTempFileAsync((file) async {
      await fetch(
        url: '$baseUrl/sample.wav',
        saveToPath: file,
        fetchProgress: events.add,
      );
      expectFixture(file, 'sample.wav', 212948);
      expect(events.any((event) => event.status == FetchStatus.downloading),
          isTrue);
      expect(events.last.status, FetchStatus.complete);
      expect(events.last.progress, 1.0);
      expect(events.last.downloaded, 212948);
    }, create: false);
  });

  group('Fetch Multi', () {
    test('propagates a failed download', () async {
      final temp = Directory.systemTemp.createTempSync('dcli-fetch-');
      try {
        final existing = File(join(temp.path, 'existing'))
          ..writeAsStringSync('keep');
        await expectLater(
          fetchMultiple(urls: [
            FetchUrl(url: '$baseUrl/missing', saveToPath: existing.path)
          ]),
          throwsA(isA<FetchException>()),
        );
        expect(existing.readAsStringSync(), 'keep');
      } finally {
        temp.deleteSync(recursive: true);
      }
    });

    test('propagates an HTTP failure from a new download', () async {
      await core.withTempFileAsync((file) async {
        await expectLater(
          fetchMultiple(
            urls: [FetchUrl(url: '$baseUrl/unavailable', saveToPath: file)],
          ),
          throwsA(
            isA<FetchException>().having(
              (e) => e.errorCode,
              'HTTP status',
              HttpStatus.serviceUnavailable,
            ),
          ),
        );
      }, create: false);
    });

    test('Fetch  ', () async {
      await core.withTempDirAsync((testRoot) async {
        await core.withTempFileAsync(
          (sampleAac) async {
            await core.withTempFileAsync(
              (sampleWav) async {
                await capture(() async {
                  await fetchMultiple(
                    urls: [
                      FetchUrl(
                        url: '$baseUrl/sample.aac',
                        saveToPath: sampleAac,
                        progress: showProgress,
                      ),
                      FetchUrl(
                          url: '$baseUrl/sample.wav', saveToPath: sampleWav),
                    ],
                  );
                });
                expectFixture(sampleAac, 'sample.aac', 14951);
                expectFixture(sampleWav, 'sample.wav', 212948);

                delete(sampleAac);
                delete(sampleWav);
              },
              create: false,
            );
          },
          create: false,
        );
      });
    });

    test('Fetch With Progress ', () async {
      await core.withTempDirAsync((testRoot) async {
        await core.withTempFileAsync(
          (sampleAac) async {
            await core.withTempFileAsync(
              (sampleWav) async {
                await fetchMultiple(
                  urls: [
                    FetchUrl(
                      url: '$baseUrl/sample.aac',
                      saveToPath: sampleAac,
                      progress: showProgress,
                    ),
                    FetchUrl(
                      url: '$baseUrl/sample.wav',
                      saveToPath: sampleWav,
                      progress: showProgress,
                    )
                  ],
                );
                expectFixture(sampleAac, 'sample.aac', 14951);
                expectFixture(sampleWav, 'sample.wav', 212948);
              },
              create: false,
            );
          },
          create: false,
        );
      });
    });
  });

  test('Fetch - shutdown bug', () async {
    await core.withTempFileAsync(
      (sampleAac) async {
        await fetch(
          url: '$baseUrl/sample.aac',
          saveToPath: sampleAac,
          fetchProgress: (progress) {
            Terminal().overwriteLine('${progress.progress * 100} %');
          },
        );
        expectFixture(sampleAac, 'sample.aac', 14951);
      },
      suffix: 'acc',
      create: false,
    );

    final temp = await core.withTempFileAsync(
      (sampleWav) async {
        await fetch(
          url: '$baseUrl/sample.wav',
          saveToPath: sampleWav,
          fetchProgress: (progress) {
            Terminal().overwriteLine('${progress.progress * 100} %');
          },
        );
        expectFixture(sampleWav, 'sample.wav', 212948);
        print('finished');
        return sampleWav;
      },
      suffix: 'wav',
      create: false,
    );
    expect(exists(temp), isFalse);
  });

  group('error handling', () {
    test('host not found', () async {
      await core.withTempFileAsync((file) async {
        const url =
            'http://dcli-test.invalid/long/123456789012345678901234567890';

        expect(
          () => fetch(url: url, saveToPath: file),
          throwsA(
            predicate<FetchException>((e) =>
                e.message.contains('Failed host lookup') &&
                // DNS lookup error codes differ between supported platforms.
                [-5, -2, 8, 11001].contains(e.errorCode)),
          ),
        );
      }, create: false);
    });

    test('404', () async {
      await core.withTempFileAsync((file) async {
        final url = '$baseUrl/missing';

        expect(
          () => fetch(url: url, saveToPath: file),
          throwsA(
            predicate<FetchException>(
              (e) => e.message.contains('Not Found') && e.errorCode == 404,
            ),
          ),
        );
      }, create: false);
    });
  });

  group('progress', () {
    test('showBytes', () {
      const url =
          'http://dcli-test.invalid/long/123456789012345678901234567890';

      final fetchUrl = FetchUrl(url: url, saveToPath: '/tmp/me');

      const constrained = 'http://dcli-test.i...345678901234567890';
      final initializing = FetchProgress.initialising(fetchUrl);
      final downloading =
          FetchProgress.downloading(fetchUrl, 100, 100, prior: initializing);
      final downloading2 =
          FetchProgress.downloading(fetchUrl, 100, 100, prior: downloading);

      final complete =
          FetchProgress.complete(fetchUrl, 100, 100, prior: downloading);
      expect(FetchProgress.formatByteLine(initializing).value,
          'Initialising:      ?/?      $constrained');
      expect(FetchProgress.formatByteLine(downloading).value,
          'Downloading:    100B/100B');
      final downloadUpdate = FetchProgress.formatByteLine(downloading2);
      expect(downloadUpdate.value, '  100B/100B');
      expect(downloadUpdate.offset, 14);
      expect(FetchProgress.formatByteLine(complete).value,
          'Complete:       100B/100B');
    });

    test('Progress showBytes', () async {
      await core.withTempDirAsync((testRoot) async {
        await core.withTempFileAsync(
          (sampleAac) async {
            await fetch(
                url: '$baseUrl/sample.aac',
                saveToPath: sampleAac,
                fetchProgress: FetchProgress.showBytes);
            expectFixture(sampleAac, 'sample.aac', 14951);
            delete(sampleAac);
          },
          create: false,
        );
      });
    });
  });

  group('post data', () {
    late HttpServer server;
    late String url;
    late HttpHeaders headers;
    late String method;
    late List<int> body;

    setUp(() async {
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      addTearDown(() => server.close(force: true));
      url = 'http://127.0.0.1:${server.port}/';
      server.listen((request) async {
        method = request.method;
        headers = request.headers;
        body = await request.fold<List<int>>(
          [],
          (bytes, chunk) => bytes..addAll(chunk),
        );
        request.response.write('ok');
        await request.response.close();
      });
    });

    Future<void> checkPost(
      FetchData data,
      List<int> expected,
      String type,
    ) async {
      await core.withTempFileAsync((file) async {
        await fetch(
          url: url,
          method: FetchMethod.post,
          headers: {'Head1': 'value1', 'Head2': 'value2'},
          data: data,
          saveToPath: file,
        );
        expect(method, 'POST');
        expect(headers.value('Head1'), 'value1');
        expect(headers.value('Head2'), 'value2');
        expect(headers.value(HttpHeaders.contentTypeHeader), type);
        expect(body, expected);
        expect(File(file).readAsStringSync(), 'ok');
      }, create: false);
    }

    test('send string', () async {
      const text = 'Hello World';
      await checkPost(
        FetchData.fromString(text),
        utf8.encode(text),
        'text/plain',
      );
    });

    test('send file', () async {
      await core.withTempFileAsync((path) async {
        path.write('Hello World');
        await checkPost(
          FetchData.fromFile(path),
          File(path).readAsBytesSync(),
          'text/plain',
        );
      });
    });

    test('send stream', () async {
      await core.withTempFileAsync((path) async {
        path.write('Hello World');
        final file = File(path);
        await checkPost(
          FetchData.fromStream(file.openRead()),
          file.readAsBytesSync(),
          'application/octet-stream',
        );
      });
    });

    test('send bytes', () async {
      const bytes = [0, 1, 2, 3, 4, 5, 128, 255];
      await checkPost(
        FetchData.fromBytes(bytes),
        bytes,
        'application/octet-stream',
      );
    });

    test('bad data', () async {
      await core.withTempFileAsync((file) async {
        await expectLater(
          fetch(
            url: url,
            data: FetchData.fromString('invalid'),
            saveToPath: file,
          ),
          throwsA(
            isA<FetchException>().having(
              (e) => e.message,
              'message',
              contains('FetchData is not supported for the FetchMethod:'),
            ),
          ),
        );
      }, create: false);
    });

    test('custom headers', () async {
      await core.withTempFileAsync((file) async {
        await fetch(
          url: url,
          headers: {'X-Test-Header1': 'Value1', 'X-Test-Header2': 'Value2'},
          saveToPath: file,
        );
        expect(method, 'GET');
        expect(headers.value('X-Test-Header1'), 'Value1');
        expect(headers.value('X-Test-Header2'), 'Value2');
      }, create: false);
    });
  });

  group('FetchData', () {
    group('mime-type', () {
      test('by extension - png', () async {
        await withTempFileAsync((pathToData) async {
          expect(FetchData.fromFile(pathToData).mimeType, 'image/png');
        }, suffix: 'png');
      });
      test('explicity', () async {
        await withTempFileAsync((pathToData) async {
          expect(
              FetchData.fromFile(pathToData, mimeType: 'alphabet/soup')
                  .mimeType,
              'alphabet/soup');
        }, suffix: 'png');
      });
      test('by extension - csv', () async {
        await withTempFileAsync((pathToData) async {
          expect(FetchData.fromFile(pathToData).mimeType, 'text/csv');
        }, suffix: 'csv');
      });
      test('default', () async {
        await withTempFileAsync((pathToData) async {
          expect(FetchData.fromFile(pathToData).mimeType, 'text/plain');
        });
      });
    });

    test('FetchData.fromFile - missing file', () {
      expect(
          () => FetchData.fromFile(join('/tmp/path/to/nowhere')),
          throwsA(predicate<FetchException>(
            (e) => e.message.contains('does not exist'),
          )));
    });

    test('FetchData.fromFile - not a file', () async {
      await withTempDirAsync((tmpDir) async {
        expect(
            () => FetchData.fromFile(tmpDir),
            throwsA(predicate<FetchException>(
              (e) => e.message.contains('is not a file'),
            )));
      });
    });
  });
}

Future<void> showProgress(FetchProgress progress) async {
  Terminal().overwriteLine('${progress.progress * 100} %');
}
