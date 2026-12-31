import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workly_farm/main.dart';
import 'package:workly_farm/workly_motion.dart';
import 'package:workly_farm/hold_to_confirm_button.dart';
import 'package:workly_farm/faq_page.dart';
import 'package:workly_farm/legal_pages.dart';
import 'package:workly_farm/customer_levels.dart';
import 'package:workly_farm/seller_levels.dart';

void _dumpLayoutFailure(Object? exception, String label) {
  if (exception == null) return;
  debugPrint('WORKLY_LAYOUT_FAILURE $label: $exception');
  debugDumpRenderTree();
}

void main() {
  const viewports = <Size>[
    Size(320, 568),
    Size(360, 740),
    Size(393, 852),
    Size(600, 960),
    Size(800, 1280),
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
      _dumpLayoutFailure(exception, '$size');
      expect(exception, isNull, reason: 'Layout overflow or widget exception at $size');
    });
  }

  testWidgets('Product shared-element transition returns to the same scroll position', (tester) async {
    final scrollController = ScrollController();
    addTearDown(scrollController.dispose);
    const heroTag = 'workly-product-test-1';
    const imageUrl = 'https://example.invalid/product.jpg';

    final navigatorKey = GlobalKey<NavigatorState>();
    await tester.pumpWidget(MaterialApp(
      navigatorKey: navigatorKey,
      home: Builder(builder: (context) => Scaffold(
        body: ListView(
          controller: scrollController,
          children: [
            const SizedBox(height: 320),
            GestureDetector(
              key: const ValueKey('product-source'),
              behavior: HitTestBehavior.opaque,
              onTap: () => Navigator.of(context).push(MaterialPageRoute<void>(
                builder: (_) => const Scaffold(
                  body: ProductMediaGallery(
                    images: [imageUrl],
                    videoUrl: null,
                    placeholder: 'Product',
                    heroTag: heroTag,
                  ),
                ),
              )),
              child: Hero(
                tag: heroTag,
                createRectTween: (begin, end) => MaterialRectArcTween(begin: begin, end: end),
                child: Image.network(
                  imageUrl,
                  width: 180,
                  height: 180,
                  errorBuilder: (_, __, ___) => const SizedBox(width: 180, height: 180),
                ),
              ),
            ),
            const SizedBox(height: 1000),
          ],
        ),
      )),
    ));

    scrollController.jumpTo(100);
    await tester.pump();
    final before = scrollController.offset;
    final sourceTopLeft = tester.getTopLeft(find.byKey(const ValueKey('product-source')));
    await tester.tapAt(sourceTopLeft + const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(find.byType(ProductMediaGallery), findsOneWidget);

    navigatorKey.currentState!.pop();
    await tester.pumpAndSettle();
    expect(scrollController.offset, closeTo(before, 0.1));
    expect(find.byKey(const ValueKey('product-source')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Product media opens normally without a shared-element tag', (tester) async {
    await tester.pumpWidget(const MaterialApp(
      home: Scaffold(
        body: ProductMediaGallery(
          images: ['https://example.invalid/fallback.jpg'],
          videoUrl: null,
          placeholder: 'Product',
        ),
      ),
    ));
    await tester.pump();
    expect(find.byType(ProductMediaGallery), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('WorklyPressable responds on pointer down and springs back', (tester) async {
    const targetKey=ValueKey('press-target');
    await tester.pumpWidget(const MaterialApp(
      home:Scaffold(body:Center(child:WorklyPressable(
        child:ColoredBox(color:Colors.transparent,child:SizedBox(key:targetKey,width:80,height:80)),
      ))),
    ));
    final gesture=await tester.startGesture(tester.getCenter(find.byKey(targetKey)));
    await tester.pump(const Duration(milliseconds:16));
    final pressTransform = find.descendant(of: find.byType(WorklyPressable), matching: find.byType(Transform));
    expect(pressTransform, findsOneWidget);
    final pressedMatrix=tester.widget<Transform>(pressTransform).transform;
    // getMaxScaleOnAxis() includes the unchanged Z axis (scale 1), so inspect X/Y.
    expect(pressedMatrix.entry(0,0),lessThan(1));
    expect(pressedMatrix.entry(1,1),lessThan(1));
    await gesture.up();
    await tester.pumpAndSettle();
    final releasedMatrix=tester.widget<Transform>(pressTransform).transform;
    expect(releasedMatrix.entry(0,0),closeTo(1,0.001));
    expect(releasedMatrix.entry(1,1),closeTo(1,0.001));
  });

  testWidgets('Reduced motion uses opacity instead of press scaling', (tester) async {
    const targetKey=ValueKey('reduced-press-target');
    await tester.pumpWidget(const MaterialApp(
      home:MediaQuery(
        data:MediaQueryData(disableAnimations:true),
        child:Scaffold(body:Center(child:WorklyPressable(
          child:ColoredBox(color:Colors.transparent,child:SizedBox(key:targetKey,width:80,height:80)),
        ))),
      ),
    ));
    final gesture=await tester.startGesture(tester.getCenter(find.byKey(targetKey)));
    await tester.pump(const Duration(milliseconds:100));
    expect(find.ancestor(of: find.byKey(targetKey), matching: find.byType(Transform)),findsNothing);
    expect(find.ancestor(of: find.byKey(targetKey), matching: find.byType(AnimatedOpacity)),findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
  });

  testWidgets('Hold confirmation cancels early release and confirms after one second', (tester) async {
    var confirmations=0;
    await tester.pumpWidget(MaterialApp(
      home:Scaffold(body:Center(child:HoldToConfirmButton(
        label:'Delete Product',
        onConfirm:() async {confirmations++;},
      ))),
    ));
    final target=find.byType(HoldToConfirmButton);
    final shortHold=await tester.startGesture(tester.getCenter(target));
    await tester.pump(const Duration(milliseconds:500));
    await shortHold.up();
    await tester.pumpAndSettle();
    expect(confirmations,0);

    final fullHold=await tester.startGesture(tester.getCenter(find.text('Hold 1 Second • Delete Product')));
    await tester.pump(const Duration(milliseconds:200));
    expect(find.text('Keep Holding…'), findsOneWidget, reason: 'Pointer-down must start the hold progress state');
    await tester.pump(const Duration(milliseconds:900));
    await tester.pump();
    await fullHold.up();
    // Wait for the async action's terminal state with a bounded frame loop;
    // pumpAndSettle is unsuitable while the pending state has an indeterminate spinner.
    for (var frame = 0;
        frame < 20 && find.byIcon(Icons.check_rounded).evaluate().isEmpty;
        frame++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
    expect(confirmations, 1);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byIcon(Icons.check_rounded), findsOneWidget);
  });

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
    _dumpLayoutFailure(exception, '1.3x text scaling');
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
        final exception = tester.takeException();
        _dumpLayoutFailure(exception, '${page.runtimeType} at $size');
        expect(exception, isNull, reason: '${page.runtimeType} overflowed or failed at $size');
      }
    }
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  });
}
