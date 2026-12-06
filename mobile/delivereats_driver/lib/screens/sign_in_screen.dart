import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class SignInScreen extends StatelessWidget {
  const SignInScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = context.read<AuthSession>();
    return Scaffold(
      appBar: AppBar(actions: const [ThemeToggleButton(), SizedBox(width: 8)]),
      body: SafeArea(
        top: false,
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const BrandMark(subtitle: 'Driver', size: 36, centered: true),
                const SizedBox(height: 32),
                Text('Sign in to start delivering',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 6),
                Text('Use the email and password your restaurant gave you.',
                    textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                const SizedBox(height: 24),
                SignInForm(
                  notice: context.watch<AuthSession>().expiredMessage,
                  onSubmit: auth.login,
                  footer: Text(
                    'No account yet? Your restaurant creates driver accounts.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13),
                  ),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
