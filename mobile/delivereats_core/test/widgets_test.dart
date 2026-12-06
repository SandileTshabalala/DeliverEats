import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Widget app(Widget child, {Brightness brightness = Brightness.light}) => MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthSession(allowedRoles: {'customer'}, wrongRoleMessage: 'no')),
        ChangeNotifierProvider(create: (_) => Appearance()),
      ],
      child: MaterialApp(theme: deliverTheme(brightness), home: Scaffold(body: child)),
    );

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('the logo matches the screen: dark lettering on light, light lettering on dark', (tester) async {
    await tester.pumpWidget(app(const BrandMark(subtitle: 'Driver')));
    final light = tester.widget<Image>(find.byType(Image));
    expect((light.image as AssetImage).keyName, 'packages/delivereats_core/assets/logo-light.png');
    expect(find.text('DRIVER'), findsOneWidget);

    await tester.pumpWidget(app(const BrandMark(), brightness: Brightness.dark));
    await tester.pumpAndSettle(); // the theme change is animated
    final dark = tester.widget<Image>(find.byType(Image));
    expect((dark.image as AssetImage).keyName, 'packages/delivereats_core/assets/logo-dark.png');
  });

  testWidgets('sign-in offers a forgot-password screen', (tester) async {
    await tester.pumpWidget(app(SignInForm(onSubmit: (_, _) async {})));
    await tester.tap(find.text('Forgot your password?'));
    await tester.pumpAndSettle();
    expect(find.text('We will email you a link to choose a new password.'), findsOneWidget);
  });

  testWidgets('the account menu has details, password, terms, privacy and sign out', (tester) async {
    var signedOut = false;
    await tester.pumpWidget(app(SingleChildScrollView(child: AccountMenu(onSignOut: () async => signedOut = true))));
    for (final label in ['Your details', 'Change password', 'Terms of use', 'Privacy policy', 'Sign out']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    await tester.tap(find.text('Sign out'));
    expect(signedOut, isTrue);
  });
}
