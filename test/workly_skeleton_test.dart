import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workly_farm/workly_skeleton.dart';

void main() {
  testWidgets('Home product skeleton renders stable card placeholders', (tester) async {
    await tester.view.setPhysicalSize(const Size(393, 852));
    await tester.view.setDevicePixelRatio(1);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: Padding(
            padding: EdgeInsets.all(18),
            child: GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              childAspectRatio: .62,
              children: [
                WorklyProductSkeleton(index: 0),
                WorklyProductSkeleton(index: 1),
              ],
            ),
          ),
        ),
      ),
    );

    expect(find.byType(WorklyProductSkeleton), findsNWidgets(2));
    await tester.pump(const Duration(milliseconds: 250));
    expect(tester.getSize(find.byType(WorklyProductSkeleton).first).height, greaterThan(100));
  });
}
