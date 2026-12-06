import 'dart:async';

import 'package:flutter/material.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'account.dart';
import 'api.dart';
import 'format.dart';

/// Deliver Eats colours (same orange as the website)
class Brand {
  static const orange = Color(0xFFEA580C);
  static const orangeDark = Color(0xFFD94A0B);
  static const ink = Color(0xFF1B1816);
  static const paper = Color(0xFFF7F5F2);
}

ThemeData deliverTheme(Brightness brightness) {
  final dark = brightness == Brightness.dark;
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.orange,
    brightness: brightness,
    primary: Brand.orangeDark,
    surface: dark ? const Color(0xFF151210) : Colors.white,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: dark ? const Color(0xFF0E0C0B) : Brand.paper,
    appBarTheme: AppBarTheme(
      backgroundColor: dark ? const Color(0xFF0E0C0B) : Brand.paper,
      foregroundColor: dark ? Colors.white : Brand.ink,
      elevation: 0,
      scrolledUnderElevation: 0.5,
      centerTitle: false,
      titleTextStyle: TextStyle(
        fontSize: 20,
        fontWeight: FontWeight.w800,
        color: dark ? Colors.white : Brand.ink,
      ),
    ),
    cardTheme: CardThemeData(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: dark ? const Color(0xFF1A1715) : Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: dark ? const Color(0xFF2A2522) : const Color(0xFFE8E2DC),
        ),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: Brand.orangeDark,
        foregroundColor: Colors.white,
        minimumSize: const Size.fromHeight(52),
        textStyle: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(48),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: dark ? const Color(0xFF1A1715) : Colors.white,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: BorderSide(
          color: dark ? const Color(0xFF2A2522) : const Color(0xFFE0D9D2),
        ),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}

/// Small coloured status label
class StatusChip extends StatelessWidget {
  const StatusChip(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final look = statusLook(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: look.color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: look.color.withValues(alpha: 0.3)),
      ),
      child: Text(
        look.label.toUpperCase(),
        style: TextStyle(
          color: look.color,
          fontSize: 10,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.8,
        ),
      ),
    );
  }
}

/// Show what went wrong at the bottom of the screen.
void showError(BuildContext context, Object error) {
  final message = error is ApiException
      ? error.message
      : 'Something went wrong. Please try again.';
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: const Color(0xFFB91C1C),
      ),
    );
}

void showDone(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}

/// A whole-screen "could not load" with a retry button.
class ErrorRetry extends StatelessWidget {
  const ErrorRetry({super.key, required this.error, required this.onRetry});
  final Object error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.wifi_off_rounded, size: 48, color: Colors.grey),
          const SizedBox(height: 12),
          Text(
            error is ApiException
                ? (error as ApiException).message
                : 'Could not load this.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          OutlinedButton(onPressed: onRetry, child: const Text('Try again')),
        ],
      ),
    ),
  );
}

/// The Deliver Eats logo, in its light or dark version to match the screen.
class BrandMark extends StatelessWidget {
  const BrandMark({
    super.key,
    this.subtitle,
    this.size = 30,
    this.centered = false,
  });
  final String? subtitle;

  /// logo and subtitle in the middle (sign-in screens)
  final bool centered;

  /// roughly the height of the lettering; the picture is a little taller
  final double size;

  static const _package = 'delivereats_core';

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Column(
      crossAxisAlignment: centered
          ? CrossAxisAlignment.center
          : CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          label: 'Deliver Eats',
          image: true,
          child: Image.asset(
            dark ? 'assets/logo-dark.png' : 'assets/logo-light.png',
            package: _package,
            height: size * 1.6,
            fit: BoxFit.contain,
            filterQuality: FilterQuality.medium,
          ),
        ),
        if (subtitle != null)
          Padding(
            padding: EdgeInsets.only(top: 2, left: centered ? 0 : 4),
            child: Text(
              subtitle!.toUpperCase(),
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 2,
                fontWeight: FontWeight.w800,
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
      ],
    );
  }
}

/// Just the pin-and-dish symbol (small spaces, e.g. next to a title).
class BrandSymbol extends StatelessWidget {
  const BrandSymbol({super.key, this.size = 28});
  final double size;
  @override
  Widget build(BuildContext context) => Image.asset(
    'assets/logo-mark.png',
    package: 'delivereats_core',
    height: size,
    width: size,
    semanticLabel: 'Deliver Eats',
  );
}

/// Sign-in form used by both apps.
class SignInForm extends StatefulWidget {
  const SignInForm({
    super.key,
    required this.onSubmit,
    this.footer,
    this.notice,
  });
  final Future<void> Function(String email, String password) onSubmit;
  final Widget? footer;
  final String? notice;

  @override
  State<SignInForm> createState() => _SignInFormState();
}

class _SignInFormState extends State<SignInForm> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _form = GlobalKey<FormState>();
  bool _busy = false;
  bool _hidden = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _go() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await widget.onSubmit(_email.text, _password.text);
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: AutofillGroup(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.notice != null)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Text(
                  widget.notice!,
                  style: const TextStyle(
                    color: Brand.orangeDark,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            TextFormField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Email',
                prefixIcon: Icon(Icons.mail_outline),
              ),
              validator: (v) => (v == null || !v.contains('@'))
                  ? 'Enter your email address'
                  : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _password,
              obscureText: _hidden,
              autofillHints: const [AutofillHints.password],
              onFieldSubmitted: (_) => _go(),
              decoration: InputDecoration(
                labelText: 'Password',
                prefixIcon: const Icon(Icons.lock_outline),
                suffixIcon: IconButton(
                  tooltip: _hidden ? 'Show password' : 'Hide password',
                  icon: Icon(
                    _hidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _hidden = !_hidden),
                ),
              ),
              validator: (v) =>
                  (v == null || v.isEmpty) ? 'Enter your password' : null,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _go,
              child: _busy
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.5,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Sign in'),
            ),
            TextButton(
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const ForgotPasswordScreen()),
              ),
              child: const Text('Forgot your password?'),
            ),
            if (widget.footer != null) ...[
              const SizedBox(height: 16),
              widget.footer!,
            ],
          ],
        ),
      ),
    );
  }
}


/// A red strip at the top while the phone cannot reach Deliver Eats. It checks
/// again every few seconds and disappears by itself when the connection is back.
/// Use it in MaterialApp.builder so it shows on every screen.
class ConnectionBanner extends StatefulWidget {
  const ConnectionBanner({super.key, required this.child});
  final Widget child;

  @override
  State<ConnectionBanner> createState() => _ConnectionBannerState();
}

class _ConnectionBannerState extends State<ConnectionBanner> {
  final _api = ApiClient.instance;
  Timer? _retry;

  @override
  void initState() {
    super.initState();
    _api.reachable.addListener(_changed);
  }

  void _changed() {
    _retry?.cancel();
    if (!_api.reachable.value) {
      _retry = Timer.periodic(const Duration(seconds: 8), (_) => _api.ping());
    }
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _retry?.cancel();
    _api.reachable.removeListener(_changed);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final offline = !_api.reachable.value;
    return Column(children: [
      AnimatedSize(
        duration: const Duration(milliseconds: 250),
        child: offline
            ? Material(
                color: const Color(0xFFB91C1C),
                child: SafeArea(
                  bottom: false,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    child: Row(children: [
                      const Icon(Icons.wifi_off_rounded, color: Colors.white, size: 18),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text('No connection to Deliver Eats. Trying again…',
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                      ),
                      TextButton(
                        onPressed: _api.ping,
                        style: TextButton.styleFrom(foregroundColor: Colors.white),
                        child: const Text('Retry'),
                      ),
                    ]),
                  ),
                ),
              )
            : const SizedBox(width: double.infinity),
      ),
      Expanded(
        child: offline
            // the strip already covers the top safe area: do not pad it twice
            ? MediaQuery.removePadding(context: context, removeTop: true, child: widget.child)
            : widget.child,
      ),
    ]);
  }
}

/// "Deliver Eats Driver 1.0.0 (1)": for support calls.
class AppVersion extends StatelessWidget {
  const AppVersion({super.key});

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<PackageInfo>(
      future: PackageInfo.fromPlatform(),
      builder: (context, snapshot) {
        final info = snapshot.data;
        if (info == null) return const SizedBox(height: 20);
        return Text('${info.appName} ${info.version} (${info.buildNumber})',
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12));
      },
    );
  }
}
