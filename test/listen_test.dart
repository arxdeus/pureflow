import 'package:listen/listen.dart' as listen;
import 'package:pureflow/pureflow.dart';
import 'package:test/test.dart';

void main() {
  test('Pureflow values work with listen and keep batch semantics', () {
    final count = Store(1);
    final doubled = Computed(() => count.value * 2);
    addTearDown(count.dispose);
    addTearDown(doubled.dispose);

    final ValueListenable<int> value = doubled;
    final streams = <Stream<int>>[count, doubled];
    expect(streams, everyElement(isA<listen.ValueListenable<int>>()));
    final changes = <int>[value.value];
    void record() => changes.add(value.value);

    value.addListener(record);
    batch(() {
      count.value = 2;
      count.value = 3;
    });
    value.removeListener(record);
    count.value = 4;

    expect(changes, [2, 6]);
    expect(value.value, 8);
  });

  test('listen can merge a Store with a native ValueNotifier', () {
    final count = Store(0);
    final other = listen.ValueNotifier(0);
    addTearDown(count.dispose);
    addTearDown(other.dispose);

    final ValueListenable<int> source = count;
    final Listenable merged = listen.Listenable.merge([source, other]);
    var calls = 0;
    void record() => calls++;

    merged.addListener(record);
    count.value++;
    other.value++;
    merged.removeListener(record);
    count.value++;
    other.value++;

    expect(calls, 2);
  });
}
