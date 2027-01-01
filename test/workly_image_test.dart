import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:workly_farm/workly_image.dart';
import 'package:workly_farm/workly_theme.dart';

void main() {
  test('marketplace image ratios are role-specific', () {
    expect(WorklyImageRatio.feature, closeTo(16 / 9, 0.0001));
    expect(WorklyImageRatio.thumbnail, closeTo(4 / 3, 0.0001));
    expect(WorklyImageRatio.avatar, 1);
  });

  testWidgets('product image reserves its 4:3 layout before loading', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: SizedBox(
          width: 320,
          child: WorklyNetworkImage(
            url: 'https://example.invalid/product.jpg',
            semanticLabel: 'Fresh mango product photo',
          ),
        ),
      ),
    );

    final ratio = tester.widget<AspectRatio>(find.byType(AspectRatio));
    expect(ratio.aspectRatio, closeTo(4 / 3, 0.0001));
    expect(find.byType(ClipRRect), findsOneWidget);
    expect(find.byType(Image), findsOneWidget);
  });

  testWidgets('store and profile avatars stay circular', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Center(
          child: WorklyNetworkAvatar(
            url: 'https://example.invalid/store.png',
            radius: 20,
            semanticLabel: 'Store logo',
            fallbackIcon: Icons.storefront,
          ),
        ),
      ),
    );

    expect(find.byType(ClipOval), findsOneWidget);
    expect(
      tester.getSize(find.byKey(const ValueKey('workly-network-avatar'))),
      const Size(40, 40),
    );
  });
}
