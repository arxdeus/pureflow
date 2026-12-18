// ignore_for_file: unawaited_futures, invalid_use_of_internal_member, cancel_subscriptions, implementation_imports
import 'dart:async';

import 'package:pureflow/pureflow.dart';
import 'package:pureflow/src/internal/pipeline/single_event_stream.dart';
import 'package:pureflow/src/internal/pipeline/source_stream.dart';
import 'package:pureflow/src/internal/pipeline/task_stream.dart';
import 'package:test/test.dart';

void main() {
  // ==========================================================================
  // D. Transformer onPause/onResume and synchronous-throw catch paths
  // ==========================================================================

  group('D. concurrent() transformer', () {
    test('D1: onPause/onResume called while inner subscriptions active',
        () async {
      final transformer = concurrent<String, String>();
      final sourceController = StreamController<String>();

      final innerMayComplete = Completer<void>();
      final results = <String>[];
      final errors = <Object>[];

      final resultStream = transformer(
        sourceController.stream,
        (event) => Stream<String>.fromFuture(
          innerMayComplete.future.then((_) => event),
        ),
      );

      final sub = resultStream.listen(
        results.add,
        onError: errors.add,
        cancelOnError: false,
      );

      // Send event so an inner subscription is active
      sourceController.add('hello');
      await Future<void>.delayed(Duration.zero);

      // Pause outer stream — exercises onPause which pauses innerSubscriptions
      sub.pause();
      await Future<void>.delayed(Duration.zero);

      // Resume — exercises onResume
      sub.resume();

      // Let the inner task complete
      innerMayComplete.complete();
      await Future<void>.delayed(Duration.zero);

      expect(results, ['hello']);
      expect(errors, isEmpty);

      await sub.cancel();
      await sourceController.close();
    });

    test('D2: process throws synchronously — error propagated via stream',
        () async {
      final transformer = concurrent<String, String>();
      final sourceController = StreamController<String>();
      final errors = <Object>[];

      final resultStream = transformer(
        sourceController.stream,
        (event) => throw StateError('boom-concurrent'),
      );

      final sub = resultStream.listen(
        null,
        onError: errors.add,
        cancelOnError: false,
      );

      sourceController.add('trigger');
      await Future<void>.delayed(Duration.zero);

      expect(errors, hasLength(1));
      expect(errors.first, isA<StateError>());

      await sub.cancel();
      await sourceController.close();
    });
  });

  group('D. droppable() transformer', () {
    test('D3: onPause/onResume called while inner subscription active',
        () async {
      final transformer = droppable<String, String>();
      final sourceController = StreamController<String>();

      final innerMayComplete = Completer<void>();
      final results = <String>[];
      final errors = <Object>[];

      final resultStream = transformer(
        sourceController.stream,
        (event) => Stream<String>.fromFuture(
          innerMayComplete.future.then((_) => event),
        ),
      );

      final sub = resultStream.listen(
        results.add,
        onError: errors.add,
        cancelOnError: false,
      );

      sourceController.add('first');
      await Future<void>.delayed(Duration.zero);

      // Pause while inner subscription is active → exercises onPause (droppable)
      sub.pause();
      await Future<void>.delayed(Duration.zero);
      sub.resume();

      innerMayComplete.complete();
      await Future<void>.delayed(Duration.zero);

      expect(results, ['first']);
      expect(errors, isEmpty);

      await sub.cancel();
      await sourceController.close();
    });

    test('D4: busy droppable never calls process for the second event',
        () async {
      final transformer = droppable<String, String>();
      final sourceController = StreamController<String>();

      final firstCompleter = Completer<void>();
      final errors = <Object>[];
      var callCount = 0;

      final resultStream = transformer(
        sourceController.stream,
        (event) {
          callCount++;
          if (callCount == 1) {
            // First event: long stream (keeps innerSubscription active)
            return Stream<String>.fromFuture(
              firstCompleter.future.then((_) => event),
            );
          }
          // Second event while inner active: throws synchronously
          throw StateError('boom-droppable');
        },
      );

      final sub = resultStream.listen(
        null,
        onError: errors.add,
        cancelOnError: false,
      );

      // Send first event — starts inner subscription
      sourceController.add('first');
      await Future<void>.delayed(Duration.zero);

      // The second event must not reach the throwing mapper.
      sourceController.add('second');
      await Future<void>.delayed(Duration.zero);

      expect(callCount, 1);
      expect(errors, isEmpty);

      firstCompleter.complete();
      await Future<void>.delayed(Duration.zero);

      await sub.cancel();
      await sourceController.close();
    });
  });

  group('D. restartable() transformer', () {
    test('D5: onPause/onResume called while inner subscription active',
        () async {
      final transformer = restartable<String, String>();
      final sourceController = StreamController<String>();

      final innerMayComplete = Completer<void>();
      final results = <String>[];

      final resultStream = transformer(
        sourceController.stream,
        (event) => Stream<String>.fromFuture(
          innerMayComplete.future.then((_) => event),
        ),
      );

      final sub = resultStream.listen(results.add);

      sourceController.add('first');
      await Future<void>.delayed(Duration.zero);

      // Pause → exercises onPause (restartable)
      sub.pause();
      await Future<void>.delayed(Duration.zero);
      // Resume → exercises onResume
      sub.resume();

      innerMayComplete.complete();
      await Future<void>.delayed(Duration.zero);

      expect(results, ['first']);

      await sub.cancel();
      await sourceController.close();
    });

    test('D6: process throws synchronously — error propagated via stream',
        () async {
      final transformer = restartable<String, String>();
      final sourceController = StreamController<String>();
      final errors = <Object>[];

      final resultStream = transformer(
        sourceController.stream,
        (event) => throw StateError('boom-restartable'),
      );

      final sub = resultStream.listen(
        null,
        onError: errors.add,
        cancelOnError: false,
      );

      sourceController.add('trigger');
      await Future<void>.delayed(Duration.zero);

      expect(errors, hasLength(1));
      expect(errors.first, isA<StateError>());

      await sub.cancel();
      await sourceController.close();
    });
  });

  // ==========================================================================
  // E. SinglePipelineEventSubscription internals
  // ==========================================================================

  group('E. SinglePipelineEventSubscription', () {
    /// Helper: create a TaskStream + PipelineEventContext + subscription
    /// for testing internal paths.
    ({
      TaskStream taskStream,
      SinglePipelineEventSubscription sub,
      Future<dynamic> result,
    }) makeSubscription({
      required Future<dynamic> Function(PipelineEventContext ctx) task,
      void Function(dynamic)? onData,
      void Function()? onDone,
    }) {
      final taskStream = TaskStream(transformer: sequential());
      final completer = Completer<dynamic>();
      final ctx = PipelineEventContext(
        task: task,
        completer: completer,
        taskStream: taskStream,
      );
      final sub = SinglePipelineEventSubscription(
        ctx,
        (_) {}, // onStreamClosed no-op
        onData,
        onDone,
      );
      return (taskStream: taskStream, sub: sub, result: completer.future);
    }

    test('E1: cancel() when already canceled is safe (idempotent)', () async {
      final r = makeSubscription(
        task: (ctx) async => 42,
      );
      // Wait for task to complete first
      await r.result.catchError((_) => null);
      await Future<void>.delayed(Duration.zero);

      r.sub.cancel();
      // Second cancel should return normally
      expect(r.sub.cancel, returnsNormally);
      await r.taskStream.dispose(force: true);
    });

    test('E2: onData setter replaces data handler', () async {
      final received = <dynamic>[];
      final received2 = <dynamic>[];

      final r = makeSubscription(
        task: (ctx) async => 99,
        onData: received.add,
      );

      // Replace onData before task completes
      r.sub.onData(received2.add);

      await r.result;
      await Future<void>.delayed(Duration.zero);

      expect(received, isEmpty, reason: 'old handler replaced');
      expect(received2, [99], reason: 'new handler received value');
      await r.taskStream.dispose(force: true);
    });

    test('E3: onError setter is no-op (does not crash)', () async {
      final r = makeSubscription(task: (ctx) async => 1);
      expect(() => r.sub.onError((e, s) {}), returnsNormally);
      await r.result;
      await r.taskStream.dispose(force: true);
    });

    test('E4: onDone setter replaces done handler', () async {
      var oldFired = 0;
      var newFired = 0;

      final r = makeSubscription(
        task: (ctx) async => 7,
        onDone: () => oldFired++,
      );

      r.sub.onDone(() => newFired++);

      await r.result;
      await Future<void>.delayed(Duration.zero);

      expect(oldFired, 0, reason: 'old onDone was replaced');
      expect(newFired, 1, reason: 'new onDone fired');
      await r.taskStream.dispose(force: true);
    });

    test('E5: isPaused reflects pause/resume state', () async {
      final r = makeSubscription(task: (ctx) async {
        // Long task so we can observe pause state
        await Future<void>.delayed(const Duration(milliseconds: 50));
        return null;
      });

      expect(r.sub.isPaused, isFalse);
      r.sub.pause();
      expect(r.sub.isPaused, isTrue);
      r.sub.resume();
      expect(r.sub.isPaused, isFalse);

      await r.result;
      await r.taskStream.dispose(force: true);
    });

    test('E6: pause then resume — resumeCompleter await path exercised',
        () async {
      final data = <dynamic>[];
      final doneCalled = <bool>[];

      final r = makeSubscription(
        task: (ctx) async => 'value',
        onData: data.add,
        onDone: () => doneCalled.add(true),
      );

      // Pause the subscription before the task's result is delivered
      r.sub.pause();

      // Wait for task to complete (it will block in _completeWithResult
      // waiting for resumeCompleter since we're paused)
      await Future<void>.delayed(const Duration(milliseconds: 20));

      // Data not yet delivered (still paused)
      expect(data, isEmpty);

      // Resume — triggers _completeResumeCompleter → data/done delivered
      r.sub.resume();

      await Future<void>.delayed(Duration.zero);

      expect(data, ['value']);
      expect(doneCalled, [true]);
      await r.taskStream.dispose(force: true);
    });

    test('E7: asFuture resolves pending and late requests independently',
        () async {
      final r = makeSubscription(task: (ctx) async => 'result');
      addTearDown(() => r.taskStream.dispose(force: true));

      final first = r.sub.asFuture<String>('futureValue');
      final second = r.sub.asFuture<String>();
      expect(await first, 'futureValue');
      expect(await second, 'result');
      expect(await r.sub.asFuture<String>(), 'result');
    });

    test('E8: first asFuture after close returns the value or override',
        () async {
      final done = Completer<void>();
      final r = makeSubscription(
        task: (ctx) async => 'done',
        onDone: done.complete,
      );
      addTearDown(() => r.taskStream.dispose(force: true));

      await done.future;
      expect(await r.sub.asFuture<String>('afterValue'), 'afterValue');
      expect(await r.sub.asFuture<String>(), 'done');
    });

    test('E9: task and pending asFuture report the same error', () async {
      final error = StateError('task-error');
      final r = makeSubscription(task: (ctx) async => throw error);
      addTearDown(() => r.taskStream.dispose(force: true));

      // Attach both handlers before the task can fail.
      await Future.wait([
        expectLater(r.result, throwsA(same(error))),
        expectLater(r.sub.asFuture<void>(), throwsA(same(error))),
      ]);
      await expectLater(r.sub.asFuture<void>(), throwsA(same(error)));
    });

    test('E10: first asFuture after close preserves the error and stack',
        () async {
      final error = StateError('task-error-2');
      final stack = StackTrace.current;
      final done = Completer<void>();
      final r = makeSubscription(
        task: (ctx) => Future<void>.error(error, stack),
        onDone: done.complete,
      );
      addTearDown(() => r.taskStream.dispose(force: true));

      await expectLater(r.result, throwsA(same(error)));
      await done.future;
      try {
        await r.sub.asFuture<String>('unused');
        fail('Expected the task error, not the override');
      } catch (caught, trace) {
        expect(caught, same(error));
        expect(trace, same(stack));
      }
    });

    test('E11: pause with resumeSignal future auto-resumes', () async {
      final data = <dynamic>[];

      final r = makeSubscription(
        task: (ctx) async => 'sig-value',
        onData: data.add,
      );

      final signal = Completer<void>();
      r.sub.pause(signal.future);

      await Future<void>.delayed(Duration.zero);

      signal.complete();
      await Future<void>.delayed(const Duration(milliseconds: 10));

      expect(data, ['sig-value']);
      await r.taskStream.dispose(force: true);
    });

    test('E12: pause when already paused+canceled is no-op', () async {
      final r = makeSubscription(task: (ctx) async => null);

      r.sub.cancel(); // sets canceledBit
      // pause when canceledBit set → early return (line 211)
      expect(r.sub.pause, returnsNormally);

      await r.result.catchError((_) => null);
      await r.taskStream.dispose(force: true);
    });

    test('E13: resume when not paused is no-op', () async {
      final r = makeSubscription(task: (ctx) async => null);
      // Not paused — resume should be no-op
      expect(r.sub.resume, returnsNormally);
      await r.result;
      await r.taskStream.dispose(force: true);
    });
  });

  // ==========================================================================
  // F. SourceStreamSubscription internals
  // ==========================================================================

  group('F. SourceStreamSubscription', () {
    TaskStream makeTaskStream() => TaskStream(transformer: sequential());

    test('waiting listeners can re-register during synchronous delivery', () async {
      final ts = makeTaskStream();
      final log = <int>[];
      void first() {
        log.add(1);
        ts.waitForEvent(first);
      }
      void second() => log.add(2);
      ts.waitForEvent(first);
      ts.waitForEvent(second);
      ts.waitForEvent(second);
      for (var i = 0; i < 2; i++) {
        final result = Completer<dynamic>();
        ts.add(PipelineEventContext(
          task: (ctx) async => i,
          completer: result,
          taskStream: ts,
        ));
        await result.future;
      }
      expect(log, [1, 2, 1]);
      await ts.dispose();
    });

    test('F1: pause sets isPaused; resume clears it', () {
      final ts = makeTaskStream();
      final sub = SourceStreamSubscription(ts, null, null);

      expect(sub.isPaused, isFalse);
      sub.pause();
      expect(sub.isPaused, isTrue);
      sub.resume();
      expect(sub.isPaused, isFalse);

      sub.cancel();
      ts.dispose(force: true);
    });

    test('F2: pause when already paused is no-op', () {
      final ts = makeTaskStream();
      final sub = SourceStreamSubscription(ts, null, null);

      sub.pause();
      expect(sub.isPaused, isTrue);
      sub.pause(); // second pause — idempotent for SourceStreamSubscription
      expect(sub.isPaused, isTrue);

      sub.resume();
      sub.cancel();
      ts.dispose(force: true);
    });

    test('F3: resume when not paused is no-op', () {
      final ts = makeTaskStream();
      final sub = SourceStreamSubscription(ts, null, null);

      expect(sub.resume, returnsNormally);
      expect(sub.isPaused, isFalse);

      sub.cancel();
      ts.dispose(force: true);
    });

    test('F4: pause with resumeSignal future auto-resumes', () async {
      final ts = makeTaskStream();
      final sub = SourceStreamSubscription(ts, null, null);

      final signal = Completer<void>();
      sub.pause(signal.future);
      expect(sub.isPaused, isTrue);

      signal.complete();
      await Future<void>.delayed(Duration.zero);
      expect(sub.isPaused, isFalse);

      sub.cancel();
      ts.dispose(force: true);
    });

    test('F5: onData setter replaces handler', () {
      // Keep TaskStream active without a second consumer of its source queue.
      final idle = StreamController<dynamic>();
      final ts = TaskStream(transformer: (_, __) => idle.stream);
      final received1 = <dynamic>[];
      final received2 = <dynamic>[];
      final sub = SourceStreamSubscription(ts, received1.add, null);
      addTearDown(() async {
        await sub.cancel();
        await ts.dispose(force: true);
        await idle.close();
      });

      sub.onData(received2.add);
      final ctx = PipelineEventContext(
        task: (ctx) async => 'test',
        completer: Completer<dynamic>(),
        taskStream: ts,
      );
      // add wakes the waiting subscription synchronously.
      ts.add(ctx);
      expect(received1, isEmpty, reason: 'old handler was replaced');
      expect(received2, [same(ctx)]);
    });

    test('F6: onError setter is no-op (does not crash)', () {
      final ts = makeTaskStream();
      final sub = SourceStreamSubscription(ts, null, null);
      expect(() => sub.onError(null), returnsNormally);
      sub.cancel();
      ts.dispose(force: true);
    });

    test('F7: onDone setter replaces handler', () async {
      var oldFired = 0;
      var newFired = 0;

      final ts = makeTaskStream();
      final sub = SourceStreamSubscription(ts, null, () => oldFired++);
      sub.onDone(() => newFired++);

      await ts.dispose(); // triggers done

      await Future<void>.delayed(Duration.zero);

      expect(oldFired, 0, reason: 'old onDone was replaced');
      expect(newFired, 1, reason: 'new onDone fired');
      sub.cancel();
    });

    test('F8: asFuture() completes when source stream closes', () async {
      final ts = makeTaskStream();
      final sub = SourceStreamSubscription(ts, null, null);

      final f = sub.asFuture<String>('done');

      await ts.dispose();
      await Future<void>.delayed(Duration.zero);

      final v = await f;
      expect(v, 'done');
      sub.cancel();
    });

    test('F9: cancel when already canceled returns sync future safely', () {
      final ts = makeTaskStream();
      final sub = SourceStreamSubscription(ts, null, null);

      sub.cancel();
      expect(sub.cancel, returnsNormally);
      ts.dispose(force: true);
    });
  });
}
