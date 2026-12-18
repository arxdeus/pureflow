import 'dart:async';
import 'dart:collection';

import 'package:meta/meta.dart';
import 'package:pureflow/src/internal/pipeline/single_event_stream.dart';
import 'package:pureflow/src/internal/pipeline/source_stream.dart';
import 'package:pureflow/src/pipeline.dart';

/// Internal stream wrapper for processing pipeline tasks.
@internal
class TaskStream {
  final EventTransformer<dynamic, dynamic> transformer;
  final ListQueue<PipelineEventContext> eventQueue =
      ListQueue<PipelineEventContext>();
  // Use Set for O(1) removal instead of List O(n)
  final Set<PipelineEventContext> _activeEvents = {};
  late final void Function(PipelineEventContext) _removeActiveEvent =
      _activeEvents.remove;
  void Function()? _waiting;
  Set<void Function()>? _otherWaiters;
  bool isActive = true;
  bool _isDisposed = false;
  // ignore: cancel_subscriptions - cancelled in dispose()
  StreamSubscription<dynamic>? _subscription;

  TaskStream({required this.transformer}) {
    _initializeProcessing();
  }

  @pragma('vm:prefer-inline')
  void _initializeProcessing() {
    final sourceStream = SourceStream(this);
    final processedStream = transformer(sourceStream, _processEvent);
    _subscription = processedStream.listen(
      null, // Results are handled in SinglePipelineEventSubscription
      cancelOnError: false,
      onDone: _handleDone,
    );
  }

  @pragma('vm:prefer-inline')
  void _handleDone() {
    isActive = false;
    _cancelActiveEvents();
    _wakeSource();
  }

  @pragma('vm:prefer-inline')
  void waitForEvent(void Function() wake) {
    // Built-in transformers use one subscription. Reuse its bound callback
    // rather than allocating a synchronous completer and listener per task.
    final waiting = _waiting;
    if (waiting == null) {
      _waiting = wake;
    } else if (!identical(waiting, wake)) {
      (_otherWaiters ??= {}).add(wake);
    }
  }

  @pragma('vm:prefer-inline')
  void _wakeSource() {
    final wake = _waiting;
    if (wake == null) return;
    // Detach before delivery: a listener may register again synchronously.
    final others = _otherWaiters;
    _waiting = null;
    _otherWaiters = null;
    wake();
    if (others != null) {
      for (final other in others) {
        other();
      }
    }
  }

  @pragma('vm:prefer-inline')
  void _cancelActiveEvents() {
    final activeEvents = _activeEvents;
    if (activeEvents.isEmpty) return;
    // Iterate directly over Set without copying
    for (final event in activeEvents) {
      event.cancel();
    }
    activeEvents.clear();
  }

  @pragma('vm:prefer-inline')
  Stream<dynamic> _processEvent(dynamic event) {
    // Fast type check
    if (event is! PipelineEventContext) {
      return const Stream<dynamic>.empty();
    }
    _activeEvents.add(event);
    return SinglePipelineEventStream(event, _removeActiveEvent);
  }

  @pragma('vm:prefer-inline')
  void add(PipelineEventContext event) {
    // Optimize: check _isDisposed first (most common case)
    if (_isDisposed || !isActive) {
      // Event never enters the stream; resolve its completer so the future
      // returned by Pipeline.run does not hang.
      event.completeCancelled();
      return;
    }

    eventQueue.add(event);
    _wakeSource();
  }

  /// Disposes the task stream.
  ///
  /// If [force] is `true`, all events become inactive immediately.
  /// If [force] is `false`, new events are prevented and the method waits
  /// for all active events to complete.
  Future<void> dispose({bool force = false}) async {
    if (_isDisposed) return;
    _isDisposed = true;

    final queue = eventQueue;
    final activeEvents = _activeEvents;

    if (force) {
      // Force mode: make all events inactive immediately
      isActive = false;

      // Cancel all queued events (they haven't started yet)
      final queueLength = queue.length;
      for (var index = 0; index < queueLength; index++) {
        queue.removeFirst().cancel();
      }

      _cancelActiveEvents();
      _wakeSource();

      // Cancel the subscription
      final sub = _subscription;
      _subscription = null;
      await sub?.cancel();
      return;
    }

    // Non-force mode: prevent new events but keep existing ones active
    final queuedCount = queue.length;
    final activeCount = activeEvents.length;
    final totalCount = queuedCount + activeCount;

    if (totalCount == 0) {
      isActive = false;
      _wakeSource();
      final sub = _subscription;
      _subscription = null;
      await sub?.cancel();
      return;
    }

    // Pre-allocate futures list with known size
    final futures = queue
        .map((e) => e.completer.future)
        .followedBy(activeEvents.map((e) => e.completer.future));

    // Wake up the stream processor to start processing queued events
    _wakeSource();

    // Wait for all events to complete
    try {
      await Future.wait(futures);
    } catch (_) {}

    // After all events complete, mark as inactive
    isActive = false;
    _wakeSource();

    // Cancel the subscription
    final sub = _subscription;
    _subscription = null;
    await sub?.cancel();
  }
}
