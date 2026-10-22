import 'package:anisere/main.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('shows app name', (tester) async {
    await tester.pumpWidget(const AniSereApp());
    expect(find.text('AniSere'), findsOneWidget);
  });
}
