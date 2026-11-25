import 'package:flutter_test/flutter_test.dart';

import 'package:plotpost/main.dart';

void main() {
  testWidgets('Splash and welcome screen renders smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const PlotPostApp());

    // Verify splash screen renders Created By text.
    expect(find.text('Created By'), findsOneWidget);

    // Fast-forward 3 seconds for automatic navigation.
    await tester.pump(const Duration(seconds: 3));
    await tester.pumpAndSettle();

    expect(find.byType(PlotPostApp), findsOneWidget);
  });
}
