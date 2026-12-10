import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:mind_mates/services/firebase/shared_latest_stream.dart';

void main() {
  test(
    'one upstream subscription, late listeners get the latest value',
    () async {
      var subscriptions = 0;
      final source = StreamController<int>.broadcast(
        onListen: () => subscriptions++,
      );
      final shared = SharedLatestStream<int>(() => source.stream);

      final first = <int>[];
      shared.stream.listen(first.add);
      await pumpEventQueue();
      source.add(1);
      await pumpEventQueue();

      final late = <int>[];
      shared.stream.listen(late.add);
      await pumpEventQueue();
      source.add(2);
      await pumpEventQueue();

      expect(subscriptions, 1);
      expect(first, [1, 2]);
      expect(late, [1, 2]);
      shared.dispose();
    },
  );

  test('upstream survives the idle grace window, then closes', () async {
    var cancels = 0;
    var subscriptions = 0;
    final source = StreamController<int>.broadcast(
      onListen: () => subscriptions++,
      onCancel: () => cancels++,
    );
    final shared = SharedLatestStream<int>(
      () => source.stream,
      idleGrace: const Duration(milliseconds: 200),
    );

    final sub = shared.stream.listen((_) {});
    await pumpEventQueue();
    source.add(1);
    await pumpEventQueue();
    await sub.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 50));
    expect(cancels, 0);

    final values = <int>[];
    final again = shared.stream.listen(values.add);
    await pumpEventQueue();
    expect(values, [1], reason: 'reused without re-subscribing');
    expect(subscriptions, 1);

    await again.cancel();
    await Future<void>.delayed(const Duration(milliseconds: 300));
    expect(cancels, 1);
    shared.dispose();
  });

  test('errors reach listeners and are not replayed to the next one', () async {
    var subscriptions = 0;
    final shared = SharedLatestStream<int>(() {
      subscriptions++;
      return subscriptions == 1
          ? Stream<int>.error(StateError('permission-denied'))
          : Stream<int>.value(7);
    });

    final errors = <Object>[];
    shared.stream.listen((_) {}, onError: errors.add);
    await pumpEventQueue();
    expect(errors, hasLength(1));

    final values = <int>[];
    shared.stream.listen(values.add);
    await pumpEventQueue();
    expect(values, [7]);
    expect(subscriptions, 2);
    shared.dispose();
  });
}
