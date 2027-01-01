import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workly_farm/workly_skeleton.dart';

void main() {
  testWidgets('Home product skeleton renders stable card placeholders', (tester) async {
    tester.view.physicalSize = const Size(393, 852);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: const EdgeInsets.all(18),
            child: GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: .62,
              children: const [
                WorklyProductSkeleton(index: 0),
                WorklyProductSkeleton(index: 1),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(WorklyProductSkeleton), findsNWidgets(2));
    expect(tester.getSize(find.byType(WorklyProductSkeleton).first).height, greaterThan(100));
  });

  testWidgets('handoff staggers cards and skips animation when disabled', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: Column(children: [
          WorklyHandoff(index: 0, enabled: true, child: Text('First')),
          WorklyHandoff(index: 1, enabled: true, child: Text('Second')),
        ]),
      ),
    ));
    final opacity = find.byType(AnimatedOpacity);
    expect(opacity, findsNWidgets(2));
    expect(tester.widget<AnimatedOpacity>(opacity.at(1)).opacity, 0);
    await tester.pump(const Duration(milliseconds: 50));
    expect(tester.widget<AnimatedOpacity>(opacity.at(1)).opacity, 1);

    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: WorklyHandoff(index: 0, enabled: false, child: Text('Immediate')),
      ),
    ));
    expect(find.byType(AnimatedOpacity), findsNothing);
    expect(find.text('Immediate'), findsOneWidget);
  });
}
