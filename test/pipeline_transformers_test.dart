import 'dart:async';

import 'package:pureflow/pureflow.dart';
import 'package:pureflow/src/common/synchronous_future.dart';
import 'package:test/test.dart';

void main() {
  group('Pipeline transformer helpers', () {
    test('repeated wakeups run tasks in the subscription zone', () async {
      final zone = Zone.current.fork(zoneValues: {#owner: 'pipeline'});
      final pipeline = zone.run(() => Pipeline(transformer: droppable()));
      for (var i = 0; i < 3; i++) {
        final owner = await pipeline.run((_) async => Zone.current[#owner]);
        expect(owner, 'pipeline');
      }
      await pipeline.dispose();
    });

    test('sequential completes delayed tasks in input order', () async {
      final pipeline = Pipeline(transformer: sequential());
      final firstMayComplete = Completer<void>();
      final events = <String>[];

      final first = pipeline.run((context) async {
        events.add('first-start');
        await firstMayComplete.future;
        events.add('first-end');
        return 1;
      });
      final second = pipeline.run((context) async {
        events.add('second-start');
        events.add('second-end');
        return 2;
      });

      await Future<void>.delayed(Duration.zero);
      expect(events, ['first-start']);

      firstMayComplete.complete();

      expect(await first, 1);
      expect(await second, 2);
      expect(events, [
        'first-start',
        'first-end',
        'second-start',
        'second-end',
      ]);
      await pipeline.dispose(force: true);
    });

    test('concurrent starts delayed tasks before either completes', () async {
      final pipeline = Pipeline(transformer: concurrent());
      final firstMayComplete = Completer<void>();
      final secondMayComplete = Completer<void>();
      final events = <String>[];

      final first = pipeline.run((context) async {
        events.add('first-start');
        await firstMayComplete.future;
        events.add('first-end');
        return 1;
      });
      final second = pipeline.run((context) async {
        events.add('second-start');
        await secondMayComplete.future;
        events.add('second-end');
        return 2;
      });

      await Future<void>.delayed(Duration.zero);
      expect(events, ['first-start', 'second-start']);

      secondMayComplete.complete();
      firstMayComplete.complete();

      expect(await first, 1);
      expect(await second, 2);
      await pipeline.dispose(force: true);
    });

    test('droppable skips new runs before invoking the callback', () async {
      final pipeline = Pipeline(transformer: droppable());
      final firstMayComplete = Completer<void>();
      final sideEffects = <String>[];

      final first = pipeline.run((context) async {
        await firstMayComplete.future;
        if (context.isActive) sideEffects.add('first');
        return 'first';
      });
      final second = pipeline.run<void>((context) async {
        sideEffects.add('second');
      });

      await second.timeout(const Duration(seconds: 2));
      expect(sideEffects, isEmpty);
      firstMayComplete.complete();

      expect(await first, 'first');
      expect(await pipeline.run((_) async => 'next'), 'next');
      expect(sideEffects, ['first']);
      await pipeline.dispose();
    });

    test('droppable releases a synchronously completed task', () async {
      final pipeline = Pipeline(transformer: droppable());
      final first = pipeline.run<int>((_) => const SynchronousFuture(1));
      final second = pipeline.run<int>((_) => const SynchronousFuture(2));
      expect(await first, 1);
      expect(await second, 2);
      await pipeline.dispose();
    });

    test('restartable cancels active run when a newer run starts', () async {
      final pipeline = Pipeline(transformer: restartable());
      final firstMayContinue = Completer<void>();
      final secondMayContinue = Completer<void>();
      final sideEffects = <String>[];
      var firstWasActiveAfterDelay = true;

      final first = pipeline.run((context) async {
        await firstMayContinue.future;
        firstWasActiveAfterDelay = context.isActive;
        if (context.isActive) sideEffects.add('first');
        return 'first';
      });
      final second = pipeline.run((context) async {
        await secondMayContinue.future;
        if (context.isActive) sideEffects.add('second');
        return 'second';
      });

      await Future<void>.delayed(Duration.zero);
      firstMayContinue.complete();
      secondMayContinue.complete();

      expect(await first, 'first');
      expect(await second, 'second');
      expect(firstWasActiveAfterDelay, isFalse);
      expect(sideEffects, ['second']);
      await pipeline.dispose(force: true);
    });

    test('helpers are exported from pureflow barrel', () async {
      final pipeline = Pipeline(transformer: sequential());

      await pipeline.dispose(force: true);
    });
  });
}
