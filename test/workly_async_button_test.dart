import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workly_farm/workly_async_button.dart';

void main() {
  testWidgets('locks repeated taps and confirms only after async success', (tester) async {
    final completer = Completer<void>();
    var calls = 0;

    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: WorklyAsyncButton(
          label: 'Save workout',
          pendingLabel: 'Saving...',
          successMessage: 'Workout saved.',
          onPressed: () {
            calls++;
            return completer.future;
          },
        ),
      ),
    ));

    await tester.tap(find.text('Save workout'));
    await tester.pump();
    expect(find.text('Saving...'), findsOneWidget);
    expect(calls, 1);
    expect(tester.widget<FilledButton>(find.byType(FilledButton)).onPressed, isNull);

    await tester.tap(find.text('Saving...'), warnIfMissed: false);
    await tester.pump();
    expect(calls, 1);
    expect(find.text('Workout saved.'), findsNothing);

    completer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Workout saved.'), findsOneWidget);
    expect(find.text('Save workout'), findsOneWidget);
  });

  testWidgets('shows actionable failure and never shows success after error', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: WorklyAsyncButton(
          label: 'Submit',
          pendingLabel: 'Submitting...',
          successMessage: 'Submitted.',
          failurePrefix: 'Submission failed',
          onPressed: () async => throw StateError('network unavailable'),
        ),
      ),
    ));

    await tester.tap(find.text('Submit'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Submission failed:'), findsOneWidget);
    expect(find.text('Submitted.'), findsNothing);
    expect(find.text('Submit'), findsOneWidget);
  });

  testWidgets('respects reduced-motion preference for pending transition', (tester) async {
    final completer = Completer<void>();
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(disableAnimations: true),
        child: child!,
      ),
      home: Scaffold(
        body: WorklyAsyncButton(
          label: 'Save',
          pendingLabel: 'Saving...',
          onPressed: () => completer.future,
        ),
      ),
    ));

    await tester.tap(find.text('Save'));
    await tester.pump();
    expect(find.text('Saving...'), findsOneWidget);
    expect(tester.widget<AnimatedSwitcher>(find.byType(AnimatedSwitcher)).duration, Duration.zero);

    completer.complete();
    await tester.pumpAndSettle();
    expect(find.text('Save'), findsOneWidget);
  });
}
