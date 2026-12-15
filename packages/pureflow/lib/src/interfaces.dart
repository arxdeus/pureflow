import 'package:listen/listen.dart' show Listenable, ValueListenable;

/// Pureflow's compatibility name for [Listenable].
typedef Observable = Listenable;

/// Pureflow's compatibility name for [ValueListenable].
typedef ValueObservable<T> = ValueListenable<T>;

/// A [ValueObservable] that also implements [Stream] for reactive data binding.
///
/// This interface extends [ValueObservable] with [Stream] capabilities,
/// enabling use with `StreamBuilder` and other stream-based consumers.
/// It provides a bridge between the synchronous listener pattern and
/// Dart's asynchronous stream pattern.
///
/// ## Type Parameters
/// - [T]: The type of value emitted by this reactive holder.
///
/// ## Stream Behavior
///
/// The stream is a broadcast stream that emits the current value
/// immediately upon subscription and then emits new values whenever
/// the underlying value changes.
///
/// ## Usage
///
/// ```dart
/// final counter = Store<int>(0);
///
/// // As a Stream
/// counter.listen((value) {
///   print('Stream received: $value');
/// });
///
/// // With StreamBuilder in Flutter
/// StreamBuilder<int>(
///   stream: counter,
///   builder: (context, snapshot) => Text('Count: ${snapshot.data}'),
/// );
/// ```
abstract class ReactiveValueObservable<T> = ValueListenable<T> with Stream<T>;
