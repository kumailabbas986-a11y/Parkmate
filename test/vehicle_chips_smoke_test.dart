import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:smartparkingtry/screens/admin_screen.dart';
import 'package:smartparkingtry/theme/app_theme.dart';

void main() {
  testWidgets('admin spot form renders vehicle type chips', (tester) async {
    await tester.binding.setSurfaceSize(const Size(800, 2400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(
      MaterialApp(theme: AppTheme.light, home: const AdminSpotFormScreen()),
    );

    expect(find.text('VEHICLES SERVED'), findsOneWidget);
    for (final type in ['Car', 'Bike', 'Van', 'Truck']) {
      expect(find.widgetWithText(FilterChip, type), findsOneWidget);
    }
    expect(find.text('Walk minutes'), findsNothing);
    expect(find.text('Distance (km)'), findsNothing);

    final carChip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'Car'),
    );
    expect(carChip.selected, isTrue);

    await tester.tap(find.widgetWithText(FilterChip, 'Bike'));
    await tester.pump();
    final bikeChip = tester.widget<FilterChip>(
      find.widgetWithText(FilterChip, 'Bike'),
    );
    expect(bikeChip.selected, isTrue);
  });
}
