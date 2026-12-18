import 'dart:async';

import 'package:meta/meta.dart';
import 'package:pureflow/src/internal/pipeline/task_stream.dart';
import 'package:pureflow/src/pipeline.dart'
    show PipelineSkippedException, SkippableEvent;

/// Context object passed to pipeline tasks providing access to cancellation state.
///
/// [PipelineEventContext] is the primary way for tasks running in a `Pipeline`
/// to check whether they should continue execution or abort early. This enables
/// cooperative cancellation where long-running tasks can periodically check
/// their status and exit gracefully.
///
/// ## Usage Pattern
///
/// Tasks should check [isActive] before and during expensive operations:
///
/// ```dart
/// await pipeline.run((context) async {
///   // Check before starting
///   if (!context.isActive) return null;
///
///   final data = await expensiveFetch();
///
///   // Check after each async operation
///   if (!context.isActive) return null;
///
///   return processData(data);
/// });
/// ```
///
/// ## Cancellation Reasons
///
/// A task becomes inactive when:
/// 1. **Pipeline disposed**: `Pipeline.dispose` was called
/// 2. **Task superseded**: A newer task cancelled this one (with restartable transformer)
/// 3. **Explicit cancellation**: The task was cancelled by the pipeline
///
/// ## Properties
///
/// - [isActive]: Combined check - task not cancelled AND pipeline active
///
/// ## Example with Loop
///
/// ```dart
/// await pipeline.run((context) async {
///   final results = <Item>[];
///
///   for (final id in itemIds) {
///     // Exit loop early if cancelled
///     if (!context.isActive) break;
///
///     final item = await fetchItem(id);
///     results.add(item);
///   }
///
///   return results;
/// });
/// ```
final class PipelineEventContext implements SkippableEvent {
  /// The async task function to be executed.
  @internal
  final Future<dynamic> Function(PipelineEventContext context) task;

  /// The completer that will be completed with the task's result.
  @internal
  final Completer<dynamic> completer;

  final TaskStream _taskStream;

  bool _isCancelled = false;

  /// Creates a new pipeline event context.
  @internal
  PipelineEventContext({
    required this.task,
    required this.completer,
    required TaskStream taskStream,
  }) : _taskStream = taskStream;

  /// Returns whether this task is still active and should continue execution.
  ///
  /// A task is active when:
  /// - It has not been cancelled
  /// - The pipeline has not been disposed
  ///
  /// Tasks should check this property:
  /// - Before starting expensive operations
  /// - After each `await` in long-running operations
  /// - In loop iterations when processing multiple items
  ///
  /// ## Returns
  /// `true` if the task should continue, `false` if it should abort.
  ///
  /// ## Example
  /// ```dart
  /// await pipeline.run((context) async {
  ///   for (var i = 0; i < 1000; i++) {
  ///     if (!context.isActive) {
  ///       print('Cancelled at iteration $i');
  ///       return null;
  ///     }
  ///     await processItem(i);
  ///   }
  ///   return 'Completed all items';
  /// });
  /// ```
  ///
  /// ## Thread Safety
  ///
  /// This property can be safely read at any time during task execution.
  /// The value may change from `true` to `false` between reads if the
  /// pipeline is disposed or the task is cancelled.
  @pragma('vm:prefer-inline')
  bool get isActive => !_isCancelled && _taskStream.isActive;

  @internal
  @pragma('vm:prefer-inline')
  void cancel() => _isCancelled = true;

  @override
  void skip() {
    if (_isCancelled || completer.isCompleted) return;
    cancel();
    // Completer retains the run's result type. Only non-nullable results
    // are subtypes of Object, so void and nullable runs need no fallback.
    if (completer is! Completer<Object>) {
      completer.complete();
    } else {
      // Skipping is expected for fire-and-forget runs. Mark the error handled
      // before completing synchronously. Awaiters still receive the exception.
      completer.future.ignore();
      // A skip is a scheduling decision, not a failure inside the task.
      completer.completeError(
        const PipelineSkippedException(),
        StackTrace.empty,
      );
    }
  }

  /// Cancels this event and resolves its [completer] for an event that never
  /// entered the processing stream (rejected by a disposed/inactive pipeline,
  /// or dropped from the queue during a forced dispose).
  ///
  /// The task is still invoked once with an inactive context so well-behaved
  /// tasks observe `isActive == false` and return early — matching the
  /// behaviour of tasks cancelled after they start. Without this the future
  /// returned by `Pipeline.run` would never complete.
  @internal
  Future<void> completeCancelled() async {
    _isCancelled = true;
    final eventCompleter = completer;
    if (eventCompleter.isCompleted) return;
    try {
      final result = await Future<dynamic>.sync(() => task(this));
      if (!eventCompleter.isCompleted) eventCompleter.complete(result);
    } catch (error, stackTrace) {
      if (!eventCompleter.isCompleted) {
        eventCompleter.completeError(error, stackTrace);
      }
    }
  }
}
