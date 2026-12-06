import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import 'api.dart';
import 'appearance.dart';
import 'auth.dart';
import 'config.dart';
import 'format.dart';
import 'ui.dart';

// Screens both apps share, the same as on the website: forgot password,
// your details, change password, notifications, and the legal pages.

/// Opens a page of the Deliver Eats website (Terms, Privacy) in the phone's browser.
Future<void> openWebsite(BuildContext context, String path) async {
  final ok = await launchUrl(Uri.parse('${ApiConfig.websiteUrl}$path'), mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) showDone(context, 'Could not open ${ApiConfig.websiteUrl}$path');
}

// ------------------------------------------------------------------ forgot password
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _email = TextEditingController();
  bool _busy = false;
  bool _sent = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (!_email.text.contains('@')) return showDone(context, 'Enter the email address you sign in with.');
    setState(() => _busy = true);
    try {
      await ApiClient.instance.post('/auth/forgot-password', body: {'email': _email.text.trim()});
      if (mounted) setState(() => _sent = true);
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Forgot password')),
      body: ListView(padding: const EdgeInsets.all(24), children: [
        if (_sent) ...[
          const Icon(Icons.mark_email_read_outlined, size: 64, color: Brand.orangeDark),
          const SizedBox(height: 16),
          const Text('Check your email', textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
          const SizedBox(height: 8),
          Text(
            'If ${_email.text.trim()} has an account, we sent it a link to choose a new password. '
            'The link works once and expires in 30 minutes. Open it on this phone, then come back and sign in.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Back to sign in')),
        ] else ...[
          const Text('We will email you a link to choose a new password.', style: TextStyle(fontSize: 16)),
          const SizedBox(height: 16),
          TextField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autofillHints: const [AutofillHints.email],
            onSubmitted: (_) => _send(),
            decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline)),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _send,
            child: _busy ? const _Spinner() : const Text('Send the link'),
          ),
        ],
      ]),
    );
  }
}

// ------------------------------------------------------------------ your details
class AccountDetailsScreen extends StatefulWidget {
  const AccountDetailsScreen({super.key, this.hint});
  /// what the phone number is used for (differs for drivers and customers)
  final String? hint;

  @override
  State<AccountDetailsScreen> createState() => _AccountDetailsScreenState();
}

class _AccountDetailsScreenState extends State<AccountDetailsScreen> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _name, _surname, _phone, _email;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthSession>().user;
    _name = TextEditingController(text: user?.name ?? '');
    _surname = TextEditingController(text: user?.surName ?? '');
    _phone = TextEditingController(text: user?.phone ?? '');
    _email = TextEditingController(text: user?.email ?? '');
  }

  @override
  void dispose() {
    for (final c in [_name, _surname, _phone, _email]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    final auth = context.read<AuthSession>();
    final emailChanged = _email.text.trim() != auth.user?.email;
    try {
      await ApiClient.instance.patch('/users/me', body: {
        'name': _name.text.trim(),
        'sur_name': _surname.text.trim(),
        'contact_number': _phone.text.trim(),
        'email': _email.text.trim(),
      });
      await auth.refreshUser();
      if (!mounted) return;
      showDone(context, emailChanged ? 'Saved. Use the new email address next time you sign in.' : 'Your details were saved');
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    String? required(String? v) => (v == null || v.trim().isEmpty) ? 'Required' : null;
    return Scaffold(
      appBar: AppBar(title: const Text('Your details')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Name'), validator: required),
          const SizedBox(height: 12),
          TextFormField(controller: _surname, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Surname'), validator: required),
          const SizedBox(height: 12),
          TextFormField(
            controller: _phone,
            keyboardType: TextInputType.phone,
            decoration: InputDecoration(labelText: 'Phone number', helperText: widget.hint, helperMaxLines: 3),
            validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 9 ? 'Enter a phone number we can call' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email (used to sign in)'),
            validator: (v) => (v == null || !v.contains('@')) ? 'Enter your email address' : null,
          ),
          const SizedBox(height: 24),
          FilledButton(onPressed: _busy ? null : _save, child: _busy ? const _Spinner() : const Text('Save')),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ change password
class ChangePasswordScreen extends StatefulWidget {
  const ChangePasswordScreen({super.key});

  @override
  State<ChangePasswordScreen> createState() => _ChangePasswordScreenState();
}

class _ChangePasswordScreenState extends State<ChangePasswordScreen> {
  final _form = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _again = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    for (final c in [_current, _next, _again]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      final result = await ApiClient.instance.post('/auth/change-password',
          body: {'current_password': _current.text, 'new_password': _next.text}) as Map<String, dynamic>;
      if (!mounted) return;
      showDone(context, result['message'] as String? ?? 'Password changed');
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Change password')),
      body: Form(
        key: _form,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          TextFormField(
            controller: _current,
            obscureText: true,
            autofillHints: const [AutofillHints.password],
            decoration: const InputDecoration(labelText: 'Current password'),
            validator: (v) => (v ?? '').isEmpty ? 'Enter your current password' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _next,
            obscureText: true,
            autofillHints: const [AutofillHints.newPassword],
            decoration: const InputDecoration(labelText: 'New password', helperText: 'At least 8 characters'),
            validator: (v) => (v ?? '').length < 8 ? 'Use at least 8 characters' : null,
          ),
          const SizedBox(height: 12),
          TextFormField(
            controller: _again,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'New password again'),
            validator: (v) => v != _next.text ? 'The two new passwords are not the same' : null,
          ),
          const SizedBox(height: 8),
          Text('Your other phones and computers will be signed out.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
          const SizedBox(height: 24),
          FilledButton(onPressed: _busy ? null : _save, child: _busy ? const _Spinner() : const Text('Change password')),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ notifications
class InboxItem {
  InboxItem({required this.id, required this.title, required this.message, required this.createdAt});
  final String id;
  final String title;
  final String message;
  final DateTime createdAt;

  factory InboxItem.fromJson(Map<String, dynamic> json) => InboxItem(
        id: json['id'].toString(),
        title: json['title'] as String? ?? '',
        message: json['message'] as String? ?? '',
        createdAt: (DateTime.tryParse(json['created_at']?.toString() ?? '') ?? DateTime.now()).toLocal(),
      );
}

/// The same inbox as the bell on the website: order updates, refunds, new jobs.
class Inbox extends ChangeNotifier {
  Inbox() {
    refresh();
    _timer = Timer.periodic(const Duration(seconds: 60), (_) => refresh());
  }

  Timer? _timer;
  int unread = 0;
  List<InboxItem> items = [];

  Future<void> refresh() async {
    try {
      final data = await ApiClient.instance.get('/notifications') as Map<String, dynamic>;
      unread = (data['unread'] as num?)?.toInt() ?? 0;
      items = [for (final i in data['items'] as List? ?? []) InboxItem.fromJson(i as Map<String, dynamic>)];
      notifyListeners();
    } catch (_) {
      // try again on the next round
    }
  }

  Future<void> markRead() async {
    if (unread == 0) return;
    unread = 0;
    notifyListeners();
    try {
      await ApiClient.instance.post('/notifications/read');
    } catch (_) {}
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Bell with the number of unread notifications. Needs an [Inbox] provider above it.
class NotificationBell extends StatelessWidget {
  const NotificationBell({super.key});

  @override
  Widget build(BuildContext context) {
    final inbox = context.watch<Inbox>();
    return IconButton(
      tooltip: 'Notifications',
      onPressed: () => Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => ChangeNotifierProvider.value(value: inbox, child: const NotificationsScreen()),
      )),
      icon: Badge(
        isLabelVisible: inbox.unread > 0,
        label: Text(inbox.unread > 9 ? '9+' : '${inbox.unread}'),
        backgroundColor: Brand.orangeDark,
        child: const Icon(Icons.notifications_outlined),
      ),
    );
  }
}

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    final inbox = context.read<Inbox>();
    inbox.refresh().then((_) => inbox.markRead());
  }

  @override
  Widget build(BuildContext context) {
    final inbox = context.watch<Inbox>();
    return Scaffold(
      appBar: AppBar(title: const Text('Notifications')),
      body: RefreshIndicator(
        onRefresh: inbox.refresh,
        child: inbox.items.isEmpty
            ? ListView(children: [
                const SizedBox(height: 120),
                Icon(Icons.notifications_none, size: 56, color: Colors.grey.shade400),
                const SizedBox(height: 12),
                Text('Nothing yet. Order updates appear here.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ])
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: inbox.items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) {
                  final item = inbox.items[i];
                  return Card(
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Expanded(child: Text(item.title, style: const TextStyle(fontWeight: FontWeight.w800))),
                          Text(when(item.createdAt), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
                        ]),
                        const SizedBox(height: 4),
                        Text(item.message),
                      ]),
                    ),
                  );
                },
              ),
      ),
    );
  }
}

// ------------------------------------------------------------------ account menu pieces
/// "Your details", "Change password", Terms, Privacy, Sign out: the bottom of both apps' Account tab.
class AccountMenu extends StatelessWidget {
  const AccountMenu({super.key, this.phoneHint, required this.onSignOut});
  final String? phoneHint;
  final Future<void> Function() onSignOut;

  @override
  Widget build(BuildContext context) {
    void open(Widget screen) => Navigator.of(context).push(MaterialPageRoute(builder: (_) => screen));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const AppearancePicker(),
      const SizedBox(height: 12),
      Card(
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.badge_outlined),
            title: const Text('Your details'),
            subtitle: const Text('Name, phone number, email'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(AccountDetailsScreen(hint: phoneHint)),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.lock_outline),
            title: const Text('Change password'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => open(const ChangePasswordScreen()),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      Card(
        child: Column(children: [
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: const Text('Terms of use'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => openWebsite(context, '/terms'),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.privacy_tip_outlined),
            title: const Text('Privacy policy'),
            trailing: const Icon(Icons.open_in_new, size: 18),
            onTap: () => openWebsite(context, '/privacy'),
          ),
        ]),
      ),
      const SizedBox(height: 24),
      OutlinedButton.icon(icon: const Icon(Icons.logout), label: const Text('Sign out'), onPressed: onSignOut),
      const SizedBox(height: 16),
      const AppVersion(),
    ]);
  }
}

class _Spinner extends StatelessWidget {
  const _Spinner();
  @override
  Widget build(BuildContext context) =>
      const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white));
}
