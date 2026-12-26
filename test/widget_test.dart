import 'package:flutter_test/flutter_test.dart';
import 'package:workly_farm/main.dart';

void main() {
  testWidgets('Workly Farm home renders marketplace branding', (tester) async {
    await tester.pumpWidget(const WorklyFarmApp());
    expect(find.text('Workly Farm'), findsOneWidget);
    expect(find.text('Shop by category'), findsOneWidget);
    expect(find.text('Popular products'), findsOneWidget);
  });
}
