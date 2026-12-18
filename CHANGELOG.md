# Changelog

---
## [2.0.1]

### Bug Fixes

- **(pipeline)** skip busy droppable events before invoking the mapper - ([10ccc08](https://github.com/arxdeus/pureflow/commit/10ccc08f8ed327e22b98cd8d8a1271ee812526ab))

### Performance

- **(pipeline)** reuse source wakeups and avoid capturing stacks on skips - ([3f3705e](https://github.com/arxdeus/pureflow/commit/3f3705eedcf75abc32cc41c43af151dd454ff6c4))

## [Unreleased]

- Fix `droppable()` invoking the mapper and task before cancelling them.
  Skipped runs complete without a value for `void` and nullable results, or
  with `PipelineSkippedException` for non-nullable results.

---
## [2.0.0]

### Upgrading from 1.x

- Use Dart 3.10 or later. For direct Flutter widget bindings, use Flutter 3.50 or later.
- Depend on `pureflow: ^2.0.0` and import `package:pureflow/pureflow.dart` in both Dart and Flutter. Remove the `pureflow_flutter` dependency and pass stores and computed values directly to `ValueListenableBuilder` without `.asListenable` or an adapter.
- Replace `Observable` with `Listenable` and `ValueObservable<T>` with `ValueListenable<T>`. For the removed `ReactiveValueObservable<T>`, use `ValueListenable<T>` for reads and callbacks or `Stream<T>` for stream subscriptions. `Store<T>` and `Computed<T>` implement both.

### Bug Fixes

- **(analysis)** exclude benchmark directory in analysis options - ([81592e5](https://github.com/arxdeus/pureflow/commit/81592e5fcbb9d7b6e3d18b6230c43f5f497493dd))
- **(example)** copy instead of symlink for examples - ([1157a90](https://github.com/arxdeus/pureflow/commit/1157a90593d708e94c51b5a95fab9c5475827d89))
- **(pipeline)** preserve subscription outcomes for late asFuture calls - ([ec5b9ed](https://github.com/arxdeus/pureflow/commit/ec5b9edf492f9bd9949c4251619c1dcd272b62fa))

### Documentation

- explain migration from both Flutter adapter entry points - ([5488976](https://github.com/arxdeus/pureflow/commit/54889764c8ed8c71355866e28a65bbb1de40c7ea))

### Features

- **(build)** add Makefile for benchmark management - ([250acc7](https://github.com/arxdeus/pureflow/commit/250acc72a6a08a6396316b43d9d2d8a1a3b0c099))
- depend on listen and remove the separate Flutter adapter package - ([2c171e3](https://github.com/arxdeus/pureflow/commit/2c171e3c8e2f148f8e728eb80b64f3523ad5d2a3))

### Miscellaneous Chores

- **(analysis)** sync exclude rules across all analysis_options.yaml - ([afee346](https://github.com/arxdeus/pureflow/commit/afee3464c39c20a8583bea38da32bf83f34cbbbd))
- **(benchmark)** remove benchmark package and update dependencies - ([9727dde](https://github.com/arxdeus/pureflow/commit/9727ddec6fde7d707c0da659cc0ce15ed27d22b1))
- add OIDC setup to dry publish, coverage boost tests, updated lcov - ([cb67412](https://github.com/arxdeus/pureflow/commit/cb6741251515238ef6cc13f95e98d8582d07dde4))

### Performance

- **(state,pipeline)** shrink hot paths in Store/Computed and pipeline event loop - ([cf74c91](https://github.com/arxdeus/pureflow/commit/cf74c9182c50dc80fdd1330a9f4adb50a48686d2))

### Refactoring

-  [**BREAKING CHANGE**] implement ValueListenable and Stream directly on Store and Computed - ([ed139d3](https://github.com/arxdeus/pureflow/commit/ed139d37646254049853c0c639d92b5a29c2c1d7))
- make pureflow a single Dart package at the repository root - ([c0dcb49](https://github.com/arxdeus/pureflow/commit/c0dcb498e10c36707d310126ac3a66efb4b46d3b))

### Tests

- verify direct listen interoperability in Dart and Flutter - ([59fbafb](https://github.com/arxdeus/pureflow/commit/59fbafb3cecb19f531e53e30ffcc8420d5968b0b))

---
## [1.2.0]

### Documentation

- **(readme)** add real-world example links - ([8671905](https://github.com/arxdeus/pureflow/commit/86719055df7edc9bf80d214b312f339536264f57))
- **(readme)** update description - ([bbdd56b](https://github.com/arxdeus/pureflow/commit/bbdd56b30e11a8971acf513132e983761c30c296))

### Features

- **(batch)** introduce batch flushing mechanism to optimize notification delivery and prevent double-firing during updates - ([e9ccf6a](https://github.com/arxdeus/pureflow/commit/e9ccf6acd3b1cbce894059c82263bd02659bd436))
- **(pipeline)** add pipeline transformer helpers - ([5cd24f5](https://github.com/arxdeus/pureflow/commit/5cd24f56b3c28349e0d9286a892049bb2edf0a36))
- **(pipeline)** handle event cancellation after dispose - ([543a413](https://github.com/arxdeus/pureflow/commit/543a413274906c9012c912f6410aa3c5ddce9dac))

### Miscellaneous Chores

- **(release)** bump version to 1.2.0 and update changelog - ([96601d1](https://github.com/arxdeus/pureflow/commit/96601d1301d233508248c1f4fef6480ba98dbf16))

### Performance

- **(state)** optimize hot paths and fix notification/recompute bugs - ([74a5974](https://github.com/arxdeus/pureflow/commit/74a597430c5bbaad2c4bde46bf7ae532f5cfd836))

### Refactoring

- **(batch)** replace StoreImpl with ReactiveSource in batch buffer - ([42496fc](https://github.com/arxdeus/pureflow/commit/42496fc9c23e8105ceefb1be2634f6b27603b4dd))
- remove unused equality and listener node implementations - ([c10d69b](https://github.com/arxdeus/pureflow/commit/c10d69b5d4d8bac8fcaea825f5e99476ece92e0b))

---
## [1.2.0]

### Bug Fixes

- **(observer)** docs corrected: observer callback exceptions propagate to call sites (`value` setter, constructor, `run()`); observers must not throw
- **(state)** `dispose()` on a `Store`/`Computed` now fires `onDone` on all live stream subscriptions and completes pending `asFuture()` calls, per the Dart `Stream` contract
- **(state)** `StreamSubscription.pause()` is now counted — `resume()` must be called once per `pause()` before delivery resumes, per the `StreamSubscription` contract

---
## [1.1.0]

### Bug Fixes

- **(batch)** fix flushBatch re-entrancy and add buffer shrink - ([e0527db](https://github.com/arxdeus/pureflow/commit/e0527db163f410a5dd4d36dc46510fde25c001b7))
- **(benchmark)** equals benchmarks - ([dbcb047](https://github.com/arxdeus/pureflow/commit/dbcb0470e4b2f691f77fa0a7229d08f9ad87bfd3))
- **(dependency_node)** remove stale methods - ([42ff561](https://github.com/arxdeus/pureflow/commit/42ff56141933482190bd9cc6dfaecf4f2eb80c44))
- **(observer)** fix export order and doc imports in observer - ([5e43d7f](https://github.com/arxdeus/pureflow/commit/5e43d7f0d3d0f5eac4e4d85512a985aef16cfe5f))
- styling fixes - ([b24b9b5](https://github.com/arxdeus/pureflow/commit/b24b9b5c4dd70c4e01a356d43ff42d35bfc49566))
- readability - ([9b319c3](https://github.com/arxdeus/pureflow/commit/9b319c3a0259cc7918059427aa0b0657ebcba4ac))

### Features

- **(computed)** add debugLabel and observer hooks to Computed - ([6f8623a](https://github.com/arxdeus/pureflow/commit/6f8623ae79c822cf1fca88f4e7b5d1597f3f95de))
- **(observer)** add FlowObserver class and Pureflow accessor - ([8e606ad](https://github.com/arxdeus/pureflow/commit/8e606ad658d3e196517919436dba559da8eb8276))
- **(pipeline)** add debugLabel and observer hooks to Pipeline - ([37259d4](https://github.com/arxdeus/pureflow/commit/37259d411adcfea56628b13e48d6feefa96e270f))
- **(store)** add debugLabel to Store with observer hooks - ([ec49b05](https://github.com/arxdeus/pureflow/commit/ec49b058e0be5826353b1456a21d328803c3e2e6))

### Miscellaneous Chores

- **(interfaces)** `ReactiveValueObservable` styling - ([7541b46](https://github.com/arxdeus/pureflow/commit/7541b4626cfdcff9da6e1a59031bfef580bcf4f0))
- styling - ([436dce0](https://github.com/arxdeus/pureflow/commit/436dce06eebeb30253377be309efa2f887168baf))

### Performance

- **(dependency_node)** remove DependencyNode object pool - ([1ab7257](https://github.com/arxdeus/pureflow/commit/1ab725733c092c31ccd3ddc06a4a640aa3a46034))
- **(pipeline)** use ListQueue and cache tear-offs in pipeline - ([cf04ae9](https://github.com/arxdeus/pureflow/commit/cf04ae9398ccda3ee49efca03f37e33a6535450c))
- **(pureflow)** remove prefer-inline from methods with loops - ([04f8ca5](https://github.com/arxdeus/pureflow/commit/04f8ca56ddd0431388d6b53b2c8b5b1ef9957499))
- **(reactive)** use O(1) listenernode removal in cancel() - ([ea9d831](https://github.com/arxdeus/pureflow/commit/ea9d8316e2767b146b544a57497ba8f295160639))
- **(state)** replace nullable _equality with non-nullable _equals - ([c63c5a2](https://github.com/arxdeus/pureflow/commit/c63c5a25e22295793e3846be90c192c34d8fea61))

### Refactoring

- **(state)** fold inBatch and _hasValue into bit flags - ([8775fb2](https://github.com/arxdeus/pureflow/commit/8775fb2538fad2582b67ac1e78aadd05dbf54c23))

---
## [1.0.2]

### Bug Fixes

- `ReactiveValueObservable` to exports - ([53a3c61](https://github.com/arxdeus/pureflow/commit/53a3c61064f7d8ce3ca7fe0512db2de667303294))

### Performance

- **(store_impl)** optimize notification logic to skip unnecessary notifications when there are no listeners - ([ee2ee43](https://github.com/arxdeus/pureflow/commit/ee2ee4365d4a78832e6cbd93bd429e047f457fe5))

---
## [1.0.1]

### Bug Fixes

- imports - ([5b2f1d1](https://github.com/arxdeus/pureflow/commit/5b2f1d1cd81b378ce36142fcfac8caf56ff94601))
- hide internal fields - ([aecfc99](https://github.com/arxdeus/pureflow/commit/aecfc9924c39c8a02bf6e0afae080d5c556aba60))
- symlinks - ([02c8ab5](https://github.com/arxdeus/pureflow/commit/02c8ab5eedfc00d05179a47984c7a14b27b9eb5a))
- meta any version - ([514e23d](https://github.com/arxdeus/pureflow/commit/514e23de1f1671f24cf200bdecac2c25e59328a9))
- naming issues - ([1968715](https://github.com/arxdeus/pureflow/commit/19687153d32a707b8eafae81d1a35a62945f40a0))
- meta version - ([e4689de](https://github.com/arxdeus/pureflow/commit/e4689de26e66323312743749afba448eec2fa299))

### Features

- custom equality - ([c9e3837](https://github.com/arxdeus/pureflow/commit/c9e38374f8b05f1711741dfb77ef63a7de1efdd0))
- prepare to initial release - ([99914a2](https://github.com/arxdeus/pureflow/commit/99914a2c0557f74fa0c5e83c950bba029f09ef6c))

### Miscellaneous Chores

- update .pubignore files for pureflow and pureflow_flutter packages - ([106baf7](https://github.com/arxdeus/pureflow/commit/106baf7afb2912bd6d51fc07ac2cd38c139b1a7f))
- symlinks - ([9e2bbb3](https://github.com/arxdeus/pureflow/commit/9e2bbb3a9a752b98ce95840478636f09108bbf49))

### Refactoring

- move `pureflow` to packages - ([a2c9d40](https://github.com/arxdeus/pureflow/commit/a2c9d4002cb5a5394899464c3b036e8546e36f56))
- replace `Store.batch` with `batch` for improved API consistency - ([787b6fc](https://github.com/arxdeus/pureflow/commit/787b6fc98a7b55a042beabd25f7b59a4a1980c88))

## 1.0.0

- Initial release
