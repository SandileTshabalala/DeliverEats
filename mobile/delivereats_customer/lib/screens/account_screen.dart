import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../cart.dart';
import 'address_screen.dart';

class AccountScreen extends StatelessWidget {
  const AccountScreen({super.key});

  /// The address the basket picks first.
  Future<void> _makeDefault(BuildContext context, Address address) async {
    try {
      await ApiClient.instance.put('/addresses/${address.id}', body: {
        'latitude': address.lat,
        'longitude': address.lng,
        'instructions': address.instructions,
        'is_default': true,
      });
      if (context.mounted) await context.read<AuthSession>().refreshUser();
      if (context.mounted) showDone(context, 'Default address changed');
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  Future<void> _remove(BuildContext context, Address address) async {
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Remove this address?'),
        content: Text(address.text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Keep')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Remove')),
        ],
      ),
    );
    if (sure != true || !context.mounted) return;
    try {
      await ApiClient.instance.delete('/addresses/${address.id}');
      if (context.mounted) await context.read<AuthSession>().refreshUser();
    } catch (error) {
      if (context.mounted) showError(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthSession>();
    final user = auth.user;
    return SafeArea(
      child: RefreshIndicator(
        onRefresh: auth.refreshUser,
        child: ListView(padding: const EdgeInsets.all(16), children: [
          Text('Account', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          Card(
            child: Column(children: [
              ListTile(leading: const Icon(Icons.person_outline), title: Text(user?.fullName ?? ''), subtitle: Text(user?.email ?? '')),
              if (user?.phone != null) ListTile(leading: const Icon(Icons.phone_outlined), title: Text(formatPhone(user!.phone))),
            ]),
          ),
          const SizedBox(height: 20),
          Row(children: [
            Expanded(child: Text('ADDRESSES', style: TextStyle(fontSize: 12, letterSpacing: 1, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurfaceVariant))),
            TextButton.icon(
              onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AddressScreen())),
              icon: const Icon(Icons.add),
              label: const Text('Add'),
            ),
          ]),
          if ((user?.addresses ?? []).isEmpty)
            Text('No addresses yet. Add one to order.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
          for (final address in user?.addresses ?? <Address>[])
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Icon(address.isDefault ? Icons.home : Icons.place_outlined, color: Brand.orangeDark),
                title: Text(address.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text([if (address.isDefault) 'Default', if (address.instructions != null) address.instructions!].join(' · ')),
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddressScreen(existing: address))),
                trailing: PopupMenuButton<String>(
                  tooltip: 'Address options',
                  onSelected: (choice) {
                    if (choice == 'default') _makeDefault(context, address);
                    if (choice == 'edit') Navigator.of(context).push(MaterialPageRoute(builder: (_) => AddressScreen(existing: address)));
                    if (choice == 'remove') _remove(context, address);
                  },
                  itemBuilder: (_) => [
                    if (!address.isDefault) const PopupMenuItem(value: 'default', child: Text('Make default')),
                    const PopupMenuItem(value: 'edit', child: Text('Edit pin or directions')),
                    const PopupMenuItem(value: 'remove', child: Text('Remove')),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 20),
          AccountMenu(
            phoneHint: 'The restaurant and your driver call this number about your order.',
            onSignOut: () async {
              context.read<Cart>().clear();
              await context.read<AuthSession>().logout();
            },
          ),
        ]),
      ),
    );
  }
}
