import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _keyboardScrollableForm() => MaterialApp(
      home: Scaffold(
        resizeToAvoidBottomInset: true,
        body: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(16),
          children: [
            for (var i = 1; i <= 8; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: TextField(
                  key: ValueKey('field-$i'),
                  decoration: InputDecoration(labelText: 'Field $i'),
                  scrollPadding: const EdgeInsets.only(bottom: 100),
                ),
              ),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {},
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ),
    );

void main() {
  for (final size in <Size>[const Size(320, 568), const Size(568, 320)]) {
    testWidgets('keyboard-safe scrolling at ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      tester.view.viewInsets = const FakeViewPadding(bottom: 240);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetViewInsets);

      await tester.pumpWidget(_keyboardScrollableForm());
      await tester.tap(find.byKey(const ValueKey('field-1')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.byKey(const ValueKey('field-8')),
        180,
        scrollable: scrollable,
      );
      await tester.tap(find.byKey(const ValueKey('field-8')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.text('Save'),
        180,
        scrollable: scrollable,
      );
      await tester.pumpAndSettle();
      expect(tester.getRect(find.text('Save')).bottom, lessThanOrEqualTo(size.height - 240));
      expect(tester.takeException(), isNull);
    });
  }
}
