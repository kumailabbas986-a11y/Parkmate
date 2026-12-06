import 'package:flutter_test/flutter_test.dart';
import 'package:smartparkingtry/main.dart';

void main() {
  testWidgets('shows the sign-in screen on launch', (tester) async {
    await tester.pumpWidget(const SmartParkingApp(skipSessionRestore: true));
    await tester.pump();

    expect(find.text('Welcome back'), findsOneWidget);
    expect(find.text('Sign in'), findsOneWidget);
  });
}
