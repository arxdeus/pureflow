import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:pureflow/pureflow.dart' show Computed, Store;

void main() {
  testWidgets('Store and Computed update builders and detach on unmount', (
    tester,
  ) async {
    final count = Store(1);
    final doubled = Computed(() => count.value * 2);
    addTearDown(count.dispose);
    addTearDown(doubled.dispose);

    Widget label(ValueListenable<int> source) => ValueListenableBuilder<int>(
      valueListenable: source,
      builder: (_, value, __) => Text('$value'),
    );

    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Column(children: [label(count), label(doubled)]),
      ),
    );
    expect(find.text('1'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    count.value = 3;
    await tester.pump();
    expect(find.text('3'), findsOneWidget);
    expect(find.text('6'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    // A retained builder callback would call setState after disposal.
    count.value = 4;
    await tester.pump();
    expect(tester.takeException(), isNull);
  });
}
