import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget app(Appearance appearance, Widget child) => ChangeNotifierProvider.value(
      value: appearance,
      child: Builder(
        builder: (context) => MaterialApp(
          theme: deliverTheme(Brightness.light),
          darkTheme: deliverTheme(Brightness.dark),
          themeMode: context.watch<Appearance>().mode,
          home: Scaffold(body: child),
        ),
      ),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the choice is kept after the app closes', () async {
    final first = Appearance();
    await first.set(ThemeMode.dark);
    final reopened = Appearance();
    await reopened.load();
    expect(reopened.mode, ThemeMode.dark);
  });

  test('with no saved choice the app follows the phone', () async {
    final appearance = Appearance();
    await appearance.load();
    expect(appearance.mode, ThemeMode.system);
  });

  testWidgets('the sun/moon button flips light and dark', (tester) async {
    final appearance = Appearance();
    await appearance.set(ThemeMode.light);
    await tester.pumpWidget(app(appearance, const ThemeToggleButton()));
    expect(find.byIcon(Icons.dark_mode_outlined), findsOneWidget); // light now: offers dark

    await tester.tap(find.byType(ThemeToggleButton));
    await tester.pumpAndSettle();
    expect(appearance.mode, ThemeMode.dark);
    expect(find.byIcon(Icons.light_mode_outlined), findsOneWidget);

    await tester.tap(find.byType(ThemeToggleButton));
    await tester.pumpAndSettle();
    expect(appearance.mode, ThemeMode.light);
  });

  testWidgets('Account offers System, Light and Dark', (tester) async {
    final appearance = Appearance();
    await tester.pumpWidget(app(appearance, const AppearancePicker()));
    await tester.tap(find.text('Dark'));
    await tester.pumpAndSettle();
    expect(appearance.mode, ThemeMode.dark);
    await tester.tap(find.text('System'));
    await tester.pumpAndSettle();
    expect(appearance.mode, ThemeMode.system);
  });
}
