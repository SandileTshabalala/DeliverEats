import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'driver_state.dart';
import 'location.dart';
import 'screens/home_screen.dart';
import 'screens/sign_in_screen.dart';

void main() => Monitoring.run(() => const DriverApp(), appName: 'driver');

class DriverApp extends StatelessWidget {
  const DriverApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => Appearance()..load()),
        ChangeNotifierProvider(
          create: (_) => AuthSession(
            allowedRoles: {'driver'},
            wrongRoleMessage: 'This app is for Deliver Eats drivers. Customers: please use the Deliver Eats app.',
          )..restore(),
        ),
        ChangeNotifierProvider(create: (_) => LocationSharer()),
      ],
      // light / dark / follow the phone, chosen in Account (or the sun/moon button)
      child: Builder(
        builder: (context) => MaterialApp(
          title: 'Deliver Eats Driver',
          debugShowCheckedModeBanner: false,
          theme: deliverTheme(Brightness.light),
          darkTheme: deliverTheme(Brightness.dark),
          themeMode: context.watch<Appearance>().mode,
          // "No connection to Deliver Eats" on every screen while offline
          builder: (context, child) => ConnectionBanner(child: child ?? const SizedBox()),
          home: const _Gate(),
        ),
      ),
    );
  }
}

/// Signed in as a driver -> the jobs; otherwise the sign-in screen.
class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthSession>();
    switch (auth.state) {
      case AuthState.checking:
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      case AuthState.signedOut:
        return const SignInScreen();
      case AuthState.signedIn:
        return MultiProvider(
          // fresh state per signed-in driver; disposing it stops location sharing
          key: ValueKey(auth.user!.id),
          providers: [
            ChangeNotifierProvider(create: (context) => DriverState(context.read<LocationSharer>())..start(auth.user!.id)),
            ChangeNotifierProvider(create: (_) => Inbox()),
          ],
          child: const HomeScreen(),
        );
    }
  }
}
