import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workly_farm/main.dart';
import 'package:workly_farm/faq_page.dart';
import 'package:workly_farm/legal_pages.dart';
import 'package:workly_farm/customer_levels.dart';
import 'package:workly_farm/seller_levels.dart';

void main() {
  const viewports = <Size>[
    Size(320, 568), // compact Android
    Size(360, 740), // common Android
    Size(393, 852), // tall Android
    Size(600, 960), // small tablet / large phone
    Size(800, 1280), // tablet
  ];

  for (final size in viewports) {
    testWidgets('Workly Mart home fits ${size.width.toInt()}x${size.height.toInt()}', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      await tester.pumpWidget(const WorklyFarmApp());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 250));

      expect(find.text('Workly Mart'), findsOneWidget);
      final exception = tester.takeException();
      if (exception is FlutterError) debugPrint('LAYOUT_DIAGNOSTIC $size\\n${exception.toStringDeep()}');
      expect(exception, isNull, reason: 'Layout overflow or widget exception at $size');
    });
  }

  testWidgets('Workly Mart home remains usable with larger text', (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(320, 568);
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      MaterialApp(
        home: MediaQuery(
          data: const MediaQueryData(size: Size(320, 568), textScaler: TextScaler.linear(1.3)),
          child: const WorklyFarmApp(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    final exception = tester.takeException();
    if (exception is FlutterError) debugPrint('LAYOUT_DIAGNOSTIC 1.3x\\n${exception.toStringDeep()}');
    expect(exception, isNull, reason: 'Layout overflow with 1.3x text scaling');
  });
  testWidgets('Static information pages fit compact, standard and tablet viewports', (tester) async {
    const pageSizes = <Size>[
      Size(320, 568),
      Size(360, 740),
      Size(393, 852),
      Size(800, 1280),
    ];
    const pages = <Widget>[
      FaqPage(),
      LegalPoliciesPage(),
      CustomerLevelGuidePage(),
      SellerLevelGuidePage(),
    ];

    for (final page in pages) {
      for (final size in pageSizes) {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        await tester.pumpWidget(MaterialApp(home: page));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 100));
        expect(
          tester.takeException(),
          isNull,
          reason: '${page.runtimeType} overflowed or failed at $size',
        );
      }
    }
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });

}
