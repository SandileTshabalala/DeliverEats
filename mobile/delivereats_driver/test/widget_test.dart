import 'package:delivereats_driver/screens/sign_in_screen.dart';
import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';

void main() {
  testWidgets('the sign-in screen asks for email and password', (tester) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AuthSession(allowedRoles: {'driver'}, wrongRoleMessage: 'drivers only')),
        ChangeNotifierProvider(create: (_) => Appearance()),
      ],
      child: MaterialApp(theme: deliverTheme(Brightness.light), home: const SignInScreen()),
    ));
    expect(find.text('Sign in to start delivering'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Email'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Password'), findsOneWidget);

    // empty form: says what is missing instead of calling the server
    await tester.tap(find.widgetWithText(FilledButton, 'Sign in'));
    await tester.pump();
    expect(find.text('Enter your email address'), findsOneWidget);
    expect(find.text('Enter your password'), findsOneWidget);
  });
}
