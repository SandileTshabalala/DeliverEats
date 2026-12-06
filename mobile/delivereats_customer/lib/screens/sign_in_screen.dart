import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Sign in, or create an account (customers sign themselves up).
class SignInScreen extends StatefulWidget {
  const SignInScreen({super.key});

  @override
  State<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends State<SignInScreen> {
  bool _registering = false;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthSession>();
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
                const BrandMark(size: 38, centered: true),
                const SizedBox(height: 10),
                Text('Food from the kasi, delivered.',
                    textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 16)),
                const SizedBox(height: 32),
                Text(_registering ? 'Create your account' : 'Welcome back',
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                const SizedBox(height: 20),
                if (_registering)
                  _RegisterForm(onDone: () {})
                else
                  SignInForm(notice: auth.expiredMessage, onSubmit: context.read<AuthSession>().login),
                const SizedBox(height: 12),
                TextButton(
                  onPressed: () => setState(() => _registering = !_registering),
                  child: Text(_registering ? 'I already have an account' : 'New here? Create an account'),
                ),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}

class _RegisterForm extends StatefulWidget {
  const _RegisterForm({required this.onDone});
  final VoidCallback onDone;

  @override
  State<_RegisterForm> createState() => _RegisterFormState();
}

class _RegisterFormState extends State<_RegisterForm> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _surname = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_name, _surname, _phone, _email, _password]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _go() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthSession>().register(
            email: _email.text,
            password: _password.text,
            name: _name.text,
            surName: _surname.text,
            phone: _phone.text,
          );
      widget.onDone();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String? required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;
    return Form(
      key: _form,
      child: AutofillGroup(
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: TextFormField(controller: _name, textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.givenName], decoration: const InputDecoration(labelText: 'Name'), validator: required),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextFormField(controller: _surname, textCapitalization: TextCapitalization.words,
                  autofillHints: const [AutofillHints.familyName], decoration: const InputDecoration(labelText: 'Surname'), validator: required),
            ),
          ]),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            autofillHints: const [AutofillHints.telephoneNumber],
            decoration: const InputDecoration(labelText: 'Phone number', hintText: '072 123 4567', prefixIcon: Icon(Icons.phone_outlined)),
            validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 9 ? 'Enter a phone number we can call' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline)),
            validator: (v) => (v == null || !v.contains('@')) ? 'Enter your email address' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _password,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(labelText: 'Password', helperText: 'At least 8 characters', prefixIcon: Icon(Icons.lock_outline)),
            validator: (v) => (v ?? '').length < 8 ? 'Use at least 8 characters' : null,
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _busy ? null : _go,
            child: _busy
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : const Text('Create account'),
          ),
        ]),
      ),
    );
  }
}
