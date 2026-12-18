# Pureflow

[![Codecheck](https://github.com/arxdeus/pureflow/actions/workflows/code_check.yaml/badge.svg?branch=main)](https://github.com/arxdeus/pureflow/actions/workflows/code_check.yaml)
[![Dependabot Updates](https://github.com/arxdeus/pureflow/actions/workflows/dependabot/dependabot-updates/badge.svg?branch=main)](https://github.com/arxdeus/pureflow/actions/workflows/dependabot/dependabot-updates)

**`pureflow`**: [![pureflow](https://img.shields.io/pub/v/pureflow.svg)](https://pub.dev/packages/pureflow)

A Pipeline-first reactive state toolkit for Dart and Flutter

Pureflow starts from the problem most UI state libraries leave to you: async work. A `Pipeline` lets you choose how tasks run — sequentially, restartably, droppably, or concurrently — while `Store`, `Computed`, and batching keep the resulting state small and predictable.

---

## Features

- **🎛️ Pipeline-first async** - Make concurrency policy explicit for searches, saves, background jobs, and event flows
- **🔁 Built-in task strategies** - Use `sequential()`, `restartable()`, `droppable()`, or `concurrent()` without writing stream plumbing
- **🎯 Type-safe state** - Model values with `Store<T>` and derive read-only state with `Computed<T>`
- **🔗 Automatic dependency tracking** - Computed values track exactly what they read
- **🔄 Batching** - Group multiple state updates into a single notification
- **⚡ Lightweight listener system** - Linked list-based listener management with low allocation overhead
- **🌊 Stream integration** - Every reactive value is also a `Stream`

---

## Installation

Use the same package in Dart and Flutter. Pureflow requires Dart 3.10 or later.

```sh
dart pub add pureflow
```

---

## Core Concepts

### Pipeline (Controlled Async)

`Pipeline` is the main entry point when user actions can overlap: search boxes,
save buttons, auth refreshes, uploads, and background jobs. Instead of hiding
concurrency in callbacks, Pureflow makes the policy part of the object you run
work through.

```dart
import 'package:pureflow/pureflow.dart';

// Latest search wins; older in-flight searches are marked inactive.
final searchPipeline = Pipeline(transformer: restartable());

final results = await searchPipeline.run((context) async {
  final response = await fetchSearchResults('flutter');

  if (!context.isActive) return null; // Ignore stale work.
  return response.items;
});
```

#### Choose how tasks overlap

The `transformer` parameter defines what happens when new work arrives before
previous work finishes:

```dart
// Process one task at a time.
final sequentialPipeline = Pipeline(transformer: sequential());

// Keep only the latest task active.
final restartablePipeline = Pipeline(transformer: restartable());

// Ignore new tasks while one is running.
final droppablePipeline = Pipeline(transformer: droppable());

// Let every task run immediately.
final concurrentPipeline = Pipeline(transformer: concurrent());
```

`droppable()` skips new tasks **without calling them** while another task is
running. A skipped `run<void>` completes normally, `run<T?>` returns `null`,
and `run<T>` with a non-nullable result throws `PipelineSkippedException`.

Custom `EventTransformer`s can skip work the same way: call `event.skip()`
when `event is SkippableEvent` instead of calling `process(event)`.

#### Cancellation pattern

Tasks receive a `PipelineEventContext`. Check `context.isActive` before
expensive follow-up work or before applying results to state:

```dart
await searchPipeline.run((context) async {
  final data = await fetchData();
  if (!context.isActive) return null;

  return processData(data);
});
```

#### Graceful disposal

Pipeline supports both graceful and forced shutdown:

```dart
// Wait for all tasks to finish.
await searchPipeline.dispose();

// Cancel immediately.
await searchPipeline.dispose(force: true);
```

#### Bloc-style typed events

`Pipeline` runs untyped `Future Function(ctx)` tasks. If you want a `bloc`-like
ergonomic — an abstract event hierarchy plus per-subtype handlers registered
via `on<T>(...)` — you can wrap `Pipeline` in a small router that keeps a
table of `(type, handler)` registrations and dispatches incoming events to
the matching handler. The router still relies on a single `EventTransformer`,
so concurrency policy applies uniformly to every event subtype.

```dart
sealed class CounterEvent {}
class Incremented extends CounterEvent { final int by; const Incremented(this.by); }
class Reset       extends CounterEvent { const Reset(); }

final events = EventPipeline<CounterEvent>(
  transformer: (source, process) => source.asyncExpand(process),
);

events.on<Incremented>((event, ctx) async => counter.update((v) => v + event.by));
events.on<Reset>      ((event, ctx) async => counter.value = 0);

await events.add(const Incremented(2));
await events.add(const Reset());
```

Runnable, self-contained examples ship in this repo:

- [`example/typed_event_pipeline.dart`](example/typed_event_pipeline.dart) —
  the `EventPipeline<E>` abstraction plus a counter feature with a sealed
  event hierarchy and a sequential transformer.

---

### Store

`Store` is a reactive container for a single mutable value. When the value changes, all listeners and dependent computeds are automatically notified.

```dart
import 'package:pureflow/pureflow.dart';

// Create a store with an initial value
final counter = Store<int>(0);

// Read the current value
print(counter.value); // 0

// Listen to changes
counter.addListener(() {
  print('Counter changed to: ${counter.value}');
});

// Update the value
counter.value = 1; // Prints: Counter changed to: 1

// Update using a function
counter.update((current) => current + 1); // Prints: Counter changed to: 2
```

#### Equality Checking

Store performs smart equality checking to avoid unnecessary notifications:

```dart
final counter = Store<int>(1);
counter.value = 1; // No notification - same value
counter.value = 2; // Notification triggered
```

You can provide a custom equality function for advanced use cases:

```dart
// Deep list comparison
final items = Store<List<int>>([1, 2, 3],
  equality: (a, b) => listEquals(a, b),
);

// Custom object comparison
final user = Store<User>(User(name: 'Alice'),
  equality: (a, b) => a.name == b.name && a.id == b.id,
);
```

#### Read-only values and streams

`Store<T>` and `Computed<T>` implement both `ValueListenable<T>` and `Stream<T>`
directly. Pureflow re-exports `Listenable` and `ValueListenable` from `listen`.
Use `ValueListenable<T>` for read-only access and `Stream<T>` for stream consumers:

```dart
import 'package:pureflow/pureflow.dart';

final name = Store('Alice');
final ValueListenable<String> displayName = name;
final Stream<String> changes = name;

print(displayName.value); // Alice
final sub = changes.listen((value) => print('Name is now: $value'));
```

---

### Computed (Derived State)

`Computed` creates derived values that automatically track their dependencies and lazily recompute when those dependencies change.

```dart
final firstName = Store<String>('John');
final lastName = Store<String>('Doe');

// Computed automatically tracks firstName and lastName as dependencies
final fullName = Computed(() => '${firstName.value} ${lastName.value}');

print(fullName.value); // John Doe

firstName.value = 'Jane';
print(fullName.value); // Jane Doe (automatically recomputed)
```

#### Lazy Evaluation

Computations are lazy - they only run when their value is accessed:

```dart
final expensive = Computed(() {
  print('Computing...');
  return someExpensiveCalculation();
});

// Nothing printed yet - computation hasn't run

print(expensive.value); // Prints "Computing..." then the result
print(expensive.value); // Returns cached value, no recomputation
```

#### Chained Computeds

Computed values can depend on other computed values, creating a reactive computation graph:

```dart
final items = Store<List<int>>([1, 2, 3, 4, 5]);
final doubled = Computed(() => items.value.map((x) => x * 2).toList());
final sum = Computed(() => doubled.value.reduce((a, b) => a + b));

print(sum.value); // 30

items.value = [1, 2, 3];
print(sum.value); // 12 (both doubled and sum recomputed)
```

#### Custom Equality in Computed

You can provide a custom equality function to prevent notifications when the computed value hasn't actually changed:

```dart
final items = Store<List<int>>([1, 2, 3]);

// Without custom equality: creates new list each time, triggers notifications
final filtered = Computed(() => items.value.where((x) => x > 0).toList());

// With custom equality: only notifies if list contents actually changed
final filteredWithequality = Computed(
  () => items.value.where((x) => x > 0).toList(),
  equality: (a, b) => listEquals(a, b),
);
```

#### Conditional Dependencies

Dependencies are tracked per-computation, so conditional access works correctly:

```dart
final useMetric = Store<bool>(true);
final celsius = Store<double>(20.0);
final fahrenheit = Store<double>(68.0);

final temperature = Computed(() {
  if (useMetric.value) {
    return '${celsius.value}°C';  // Only celsius tracked
  } else {
    return '${fahrenheit.value}°F';  // Only fahrenheit tracked
  }
});
```

---

### Batching

Multiple store updates can be batched to defer notifications until all updates are complete. This improves performance and prevents intermediate inconsistent states from being observed.

```dart
final firstName = Store<String>('');
final lastName = Store<String>('');
final fullName = Computed(() => '${firstName.value} ${lastName.value}'.trim());

// Without batching: 2 notifications, fullName accessed mid-update
firstName.value = 'John';  // Notification 1: fullName = "John"
lastName.value = 'Doe';    // Notification 2: fullName = "John Doe"

// With batching: 1 notification after both updates
batch(() {
  firstName.value = 'Jane';
  lastName.value = 'Smith';
}); // Single notification: fullName = "Jane Smith"
```

#### Nested Batches

Batches can be nested. Notifications are only sent when the outermost batch completes:

```dart
batch(() {
  counter.value = 1;
  batch(() {
    counter.value = 2;
  }); // No notification yet
  counter.value = 3;
}); // Single notification with value 3
```

#### Return Values

`batch` returns the value from the action function:

```dart
final result = batch(() {
  firstName.value = 'John';
  lastName.value = 'Doe';
  return fullName.value;
});
print(result); // John Doe
```

### Real-world examples

- [`example/search_as_you_type.dart`](example/search_as_you_type.dart) —
  restartable search; run with `dart run example/search_as_you_type.dart`.
- [`example/form_validation.dart`](example/form_validation.dart) — reactive
  form validation; run with `dart run example/form_validation.dart`.
- [`example/cart_controller.dart`](example/cart_controller.dart) — shopping cart
  controller with read-only state; run with `dart run example/cart_controller.dart`.
- [`example/auth_session.dart`](example/auth_session.dart) — auth/session state
  with an async pipeline; run with `dart run example/auth_session.dart`.

Use the transformer helper style when choosing concurrency:

```dart
final search = Pipeline(transformer: restartable());
```

---

## Flutter Integration

`Store<T>` and `Computed<T>` implement `ValueListenable<T>` from
[`listen`](https://pub.dev/packages/listen). Flutter 3.50 and later use the same
interface, so you can pass either object directly to `ValueListenableBuilder`.

When migrating, import `package:pureflow/pureflow.dart` instead of the Flutter
adapter package. Replace both `source.asListenable` and
`ValueObservableAdapter(source)` with `source`. For explicitly typed read-only
fields, use `ValueListenable<T>` from `package:flutter/foundation.dart`.

```dart
import 'package:flutter/widgets.dart';
import 'package:pureflow/pureflow.dart';

Widget counterLabel(Store<int> counter) => ValueListenableBuilder<int>(
  valueListenable: counter,
  builder: (context, value, child) => Text('Count: $value'),
);
```

A computed value also works with any widget that takes a `Listenable`:

```dart
final firstName = Store('John');
final lastName = Store('Doe');
final fullName = Computed(() => '${firstName.value} ${lastName.value}');

// Inside build():
ListenableBuilder(
  listenable: fullName,
  builder: (context, child) => Text('Hello, ${fullName.value}!'),
);
```

See the [Flutter example](example/flutter/lib/main.dart) for a complete widget
with state ownership and disposal. Run `dart pub get` and `dart test` from the
repository root. To test Flutter integration, run `flutter pub get` and
`flutter test` inside `example/flutter`.

---

## Performance

Pureflow is engineered for maximum performance:

| Feature | Benefit |
|---------|---------|
| **Linked List Listeners** | O(1) add/remove, zero allocation |
| **Lazy Computation** | Only compute when accessed |
| **Dirty Tracking** | Skip unchanged dependencies |
| **Pooled Nodes** | Reduced GC pressure |
| **Batch Updates** | Minimize notification overhead |

See [benchmark results](benchmark/BENCHMARK_README.md) for detailed performance comparisons.

---

## License

MIT License - see [LICENSE](LICENSE) for details.
