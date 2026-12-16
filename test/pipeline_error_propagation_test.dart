import 'dart:async';

import 'package:pureflow/pureflow.dart';
import 'package:test/test.dart';

void main() {
  // ============================================================================
  // Error Propagation Tests
  // ============================================================================
  // These tests verify that errors thrown in pipeline tasks propagate
  // to the caller through the Future without uncaught zone errors.

  group('Pipeline - Error Propagation', () {
    test('task throws error propagates to caller', () async {
      final pipeline = Pipeline(transformer: sequential());
      await expectLater(pipeline.run<Never>((context) {
        throw Exception('test error');
      }), throwsException);

      await pipeline.dispose();
    });

    test('error does not affect subsequent tasks', () async {
      final pipeline = Pipeline(transformer: sequential());

      await expectLater(
        pipeline.run<Never>((context) {
          throw Exception('error');
        }),
        throwsException,
      );

      final result = await pipeline.run((context) {
        return Future.value(42);
      });

      expect(result, 42);
      await pipeline.dispose();
    });

    test('multiple tasks with errors', () async {
      final pipeline = Pipeline(transformer: sequential());
      var errorCount = 0;
      var successResult = 0;

      await Future.wait([
        pipeline.run<void>((context) {
          throw Exception('error 1');
        }).then((_) {}, onError: (Object _) {
          errorCount++;
        }),
        pipeline.run<void>((context) {
          throw Exception('error 2');
        }).then((_) {}, onError: (Object _) {
          errorCount++;
        }),
        pipeline.run((context) async {
          return 42;
        }).then((v) {
          successResult = v;
        }),
      ]);

      expect(errorCount, 2);
      expect(successResult, 42);
      await pipeline.dispose();
    });

    test('error with stack trace', () async {
      final pipeline = Pipeline(transformer: sequential());
      StackTrace? caughtStackTrace;
      Object? caughtError;

      try {
        await pipeline.run<void>((context) {
          throw StateError('test state error');
        });
      } catch (e, st) {
        caughtError = e;
        caughtStackTrace = st;
      }

      expect(caughtError, isA<StateError>());
      expect(caughtStackTrace, isNotNull);
      await pipeline.dispose();
    });

    test('async error in task', () async {
      final pipeline = Pipeline(transformer: sequential());

      await expectLater(
        pipeline.run((context) async {
          await Future<void>.delayed(const Duration(milliseconds: 10));
          throw Exception('async error');
        }),
        throwsException,
      );

      await pipeline.dispose();
    });

    test('error type is preserved', () async {
      final pipeline = Pipeline(transformer: sequential());
      Object? caughtError;

      try {
        await pipeline.run<void>((context) {
          throw ArgumentError('invalid argument');
        });
      } catch (e) {
        caughtError = e;
      }

      expect(caughtError, isA<ArgumentError>());
      await pipeline.dispose();
    });

    test('multiple sequential errors', () async {
      final pipeline = Pipeline(transformer: sequential());
      var errorCount = 0;

      for (var i = 0; i < 3; i++) {
        try {
          await pipeline.run<void>((context) {
            throw Exception('error $i');
          });
        } catch (_) {
          errorCount++;
        }
      }

      expect(errorCount, 3);
      await pipeline.dispose();
    });

    test('error in concurrent tasks all propagate', () async {
      final pipeline = Pipeline(transformer: concurrent());
      var errorCount = 0;

      await Future.wait([
        pipeline.run<void>((context) {
          throw Exception('error 1');
        }).then((_) {}, onError: (Object _) {
          errorCount++;
        }),
        pipeline.run<void>((context) {
          throw Exception('error 2');
        }).then((_) {}, onError: (Object _) {
          errorCount++;
        }),
        pipeline.run<void>((context) {
          throw Exception('error 3');
        }).then((_) {}, onError: (Object _) {
          errorCount++;
        }),
      ]);

      expect(errorCount, 3);
      await pipeline.dispose();
    });

    test('error message is preserved', () async {
      final pipeline = Pipeline(transformer: sequential());
      String? errorMessage;

      try {
        await pipeline.run<void>((context) {
          throw Exception('specific error message');
        });
      } catch (e) {
        errorMessage = e.toString();
      }

      expect(errorMessage, contains('specific error message'));
      await pipeline.dispose();
    });

    test('error during long-running task propagates', () async {
      final pipeline = Pipeline(transformer: sequential());
      var errorCaught = false;

      try {
        await pipeline.run((context) async {
          await Future<void>.delayed(const Duration(milliseconds: 50));
          throw Exception('delayed error');
        });
      } catch (_) {
        errorCaught = true;
      }

      expect(errorCaught, true);
      await pipeline.dispose();
    });
  });
}
