import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:workly_farm/single_flight_action.dart';

void main() {
  test('50 rapid calls execute one in-flight action', () async {
    final gate = SingleFlightAction();
    final release = Completer<void>();
    var actionCount = 0;

    final calls = List.generate(50, (_) => gate.run(() async {
      actionCount++;
      await release.future;
    }));

    expect(gate.inFlight, isTrue);
    expect(actionCount, 1);
    release.complete();

    final results = await Future.wait(calls);
    expect(results.where((accepted) => accepted).length, 1);
    expect(actionCount, 1);
    expect(gate.inFlight, isFalse);
  });

  test('failed action releases the gate for a retry', () async {
    final gate = SingleFlightAction();
    await expectLater(
      gate.run(() async => throw StateError('network failed')),
      throwsStateError,
    );
    expect(gate.inFlight, isFalse);

    var retryCount = 0;
    final accepted = await gate.run(() async { retryCount++; });
    expect(accepted, isTrue);
    expect(retryCount, 1);
  });
}
