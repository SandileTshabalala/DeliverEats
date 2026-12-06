import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'cart.dart';
import 'screens/shell.dart';
import 'screens/sign_in_screen.dart';

void main() => Monitoring.run(() => const CustomerApp(), appName: 'customer');

class CustomerApp extends StatelessWidget {
  const CustomerApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => Appearance()..load()),
        ChangeNotifierProvider(
          create: (_) => AuthSession(
            allowedRoles: {'customer'},
            wrongRoleMessage: 'This app is for customers. Drivers: please use the Deliver Eats Driver app. '
                'Restaurants: please use the Deliver Eats website.',
          )..restore(),
        ),
        ChangeNotifierProvider(create: (_) => Cart()..load()),
      ],
      // light / dark / follow the phone, chosen in Account (or the sun/moon button)
      child: Builder(
        builder: (context) => MaterialApp(
          title: 'Deliver Eats',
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

class _Gate extends StatelessWidget {
  const _Gate();

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthSession>();
    return switch (auth.state) {
      AuthState.checking => const Scaffold(body: Center(child: CircularProgressIndicator())),
      AuthState.signedOut => const SignInScreen(),
      AuthState.signedIn => ChangeNotifierProvider(
          key: ValueKey(auth.user!.id),
          create: (_) => Inbox(),
          child: const Shell(),
        ),
    };
  }
}
