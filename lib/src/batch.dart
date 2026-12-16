import 'package:pureflow/src/common/bit_flags.dart';
import 'package:pureflow/src/internal/state/reactive_source.dart';

/// Current batch depth for batched updates.
int batchDepth = 0;

/// Whether the batch buffer is currently being flushed.
///
/// During the flush phase every dirty reactive has either already been
/// enqueued (and will be delivered) or already delivered its notification,
/// so recompute-driven notifications can be skipped (see ComputedImpl).
bool batchFlushing = false;

/// Initial batch buffer capacity.
const int _initialBatchCapacity = 64;

/// Pre-allocated batch buffer.
/// Non-final to allow replacement when shrinking after large batches.
List<ReactiveSource<Object?>?> batchBuffer = List.filled(
  _initialBatchCapacity,
  null,
  growable: true,
);
int batchCount = 0;

/// Runs a function within a batch context, deferring all notifications.
///
/// When multiple stores are updated within a batch, listeners and
/// dependent computed values are only notified once after the batch
/// completes. This improves performance and prevents intermediate
/// inconsistent states from being observed.
///
/// ## Parameters
/// - [action]: A function that performs multiple store updates.
///
/// ## Returns
/// The value returned by [action].
///
/// ## Example
/// ```dart
/// final firstName = Store<String>('');
/// final lastName = Store<String>('');
/// final updateCount = Store<int>(0);
///
/// // Without batching: 2 notifications
/// firstName.value = 'John';
/// lastName.value = 'Doe';
///
/// // With batching: 1 notification after both updates
/// batch(() {
///   firstName.value = 'Jane';
///   lastName.value = 'Smith';
/// });
/// ```
///
/// ## Nested Batches
///
/// Batches can be nested. Notifications are only sent when the outermost
/// batch completes:
///
/// ```dart
/// batch(() {
///   counter.value = 1;
///   batch(() {
///     counter.value = 2;
///   }); // No notification yet
///   counter.value = 3;
/// }); // Single notification with value 3
/// ```
///
/// ## Error Handling
///
/// If [action] throws an exception, the batch is still completed and
/// pending notifications are sent before the exception propagates.
@pragma('vm:prefer-inline')
R batch<R>(R Function() action) {
  batchDepth++;
  try {
    return action();
  } finally {
    if (--batchDepth == 0) _flushBatch();
  }
}

void _flushBatch() {
  // Temporarily increment batchDepth to prevent re-entrant flush.
  // Any batch() call from a listener during notification will see
  // batchDepth > 0, add items to buffer (after current range),
  // and NOT trigger recursive _flushBatch(). The while loop below
  // picks up these new items automatically.
  batchDepth++;
  batchFlushing = true;

  var processed = 0;
  try {
    while (processed < batchCount) {
      final end = batchCount;

      for (var i = processed; i < end; i++) {
        final store = batchBuffer[i]!;
        batchBuffer[i] = null;
        store.status = store.status.clearFlag(inBatchBit);
        if (!store.status.hasFlag(disposedBit)) {
          store.notifySubscribers();
        }
      }

      processed = end;
    }
  } finally {
    // A listener may have thrown mid-flush. Clear inBatchBit on any
    // unprocessed entries, otherwise they would never re-enqueue and the
    // global counters below would stay corrupted, deadlocking all future
    // notifications.
    for (var i = 0; i < batchCount; i++) {
      final source = batchBuffer[i];
      if (source != null) {
        source.status = source.status.clearFlag(inBatchBit);
        batchBuffer[i] = null;
      }
    }

    batchFlushing = false;
    batchCount = 0;
    batchDepth--;

    // Shrink buffer if it grew beyond 4x initial (256+) and this flush
    // used less than 25% of capacity. Replace entire buffer because
    // Dart VM's _GrowableList doesn't release backing array on .length
    // reduction.
    final bufferLength = batchBuffer.length;
    if (bufferLength > _initialBatchCapacity * 4 &&
        processed < bufferLength ~/ 4) {
      batchBuffer = List.filled(_initialBatchCapacity, null, growable: true);
    }
  }
}
