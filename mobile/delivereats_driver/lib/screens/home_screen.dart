import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:provider/provider.dart';

import '../driver_state.dart';
import '../location.dart';
import 'job_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;

  @override
  Widget build(BuildContext context) {
    final pages = [const _JobsTab(), const _HistoryTab(), const _AccountTab()];
    return Scaffold(
      body: SafeArea(child: IndexedStack(index: _tab, children: pages)),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (i) {
          setState(() => _tab = i);
          if (i == 1) context.read<DriverState>().loadHistory().catchError((_) {});
        },
        destinations: const [
          NavigationDestination(icon: Icon(Icons.delivery_dining_outlined), selectedIcon: Icon(Icons.delivery_dining), label: 'Jobs'),
          NavigationDestination(icon: Icon(Icons.history), label: 'History'),
          NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Account'),
        ],
      ),
    );
  }
}

// ------------------------------------------------------------------ jobs
class _JobsTab extends StatelessWidget {
  const _JobsTab();

  @override
  Widget build(BuildContext context) {
    final driver = context.watch<DriverState>();
    if (driver.loading && driver.jobs.isEmpty && driver.error == null) {
      return const Center(child: CircularProgressIndicator());
    }
    if (driver.error != null && driver.jobs.isEmpty) {
      return ErrorRetry(error: driver.error!, onRetry: driver.refresh);
    }
    return RefreshIndicator(
      onRefresh: driver.refresh,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        children: [
          const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            BrandMark(subtitle: 'Driver', size: 24),
            Spacer(),
            ThemeToggleButton(),
            NotificationBell(),
          ]),
          const SizedBox(height: 20),
          const _OnlineCard(),
          const SizedBox(height: 24),
          Text(driver.jobs.isEmpty ? 'No deliveries right now' : 'Your deliveries',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 10),
          if (driver.jobs.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 24),
              child: Text(
                driver.online
                    ? 'You are online. New jobs appear here by themselves.'
                    : 'Go online to receive deliveries.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            )
          else
            for (final job in driver.jobs) Padding(padding: const EdgeInsets.only(bottom: 12), child: _JobCard(job: job)),
        ],
      ),
    );
  }
}

class _OnlineCard extends StatelessWidget {
  const _OnlineCard();

  @override
  Widget build(BuildContext context) {
    final driver = context.watch<DriverState>();
    final location = context.watch<LocationSharer>();
    final color = driver.online ? const Color(0xFF16A34A) : Colors.grey;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(width: 12, height: 12, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(driver.online ? 'You are online' : 'You are offline',
                  style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            Switch(
              value: driver.online,
              onChanged: driver.switching
                  ? null
                  : (value) => driver.setOnline(value).catchError((Object e) {
                        if (context.mounted) showError(context, e);
                      }),
            ),
          ]),
          const SizedBox(height: 6),
          Text(
            driver.online ? 'You get new deliveries.' : 'You get no new deliveries. A delivery you already have can still be finished.',
            style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
          if (location.state != SharingState.off) ...[
            const Divider(height: 24),
            _LocationLine(state: location.state, driverId: driver.driverId),
          ],
        ]),
      ),
    );
  }
}

class _LocationLine extends StatelessWidget {
  const _LocationLine({required this.state, required this.driverId});
  final SharingState state;
  final String? driverId;

  @override
  Widget build(BuildContext context) {
    final (icon, text, color) = switch (state) {
      SharingState.sharing => (Icons.my_location, 'Sharing your location, also with the screen off.', const Color(0xFF16A34A)),
      SharingState.starting => (Icons.location_searching, 'Looking for GPS…', Colors.grey),
      SharingState.denied => (Icons.location_disabled, 'Location is not allowed. Allow it so customers can see you coming.', const Color(0xFFDC2626)),
      SharingState.gpsOff => (Icons.location_off, 'Your GPS is off. Switch on location in your phone settings.', const Color(0xFFDC2626)),
      SharingState.off => (Icons.location_off, '', Colors.grey),
    };
    final problem = state == SharingState.denied || state == SharingState.gpsOff;
    return Row(children: [
      Icon(icon, color: color, size: 20),
      const SizedBox(width: 10),
      Expanded(child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w600))),
      if (problem)
        TextButton(
          onPressed: () async {
            final sharer = context.read<LocationSharer>();
            if (state == SharingState.gpsOff) {
              await Geolocator.openLocationSettings();
            } else if (await Geolocator.checkPermission() == LocationPermission.deniedForever) {
              await Geolocator.openAppSettings();
            }
            if (driverId != null) await sharer.retry(driverId!);
          },
          child: const Text('Fix'),
        ),
    ]);
  }
}

class _JobCard extends StatelessWidget {
  const _JobCard({required this.job});
  final Order job;

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobScreen(orderId: job.id))),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(job.restaurantName ?? 'Restaurant', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
              StatusChip(job.status),
            ]),
            const SizedBox(height: 4),
            Text('${job.ref} · ${itemCount(job.itemCount)} · ${when(job.createdAt)}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 10),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Icon(Icons.place_outlined, size: 18, color: Brand.orange),
              const SizedBox(width: 6),
              Expanded(child: Text(job.deliveryAddress ?? 'No delivery address', maxLines: 2, overflow: TextOverflow.ellipsis)),
            ]),
            if (job.paymentStatus == 'pay_on_delivery') ...[
              const SizedBox(height: 8),
              Text('Collect ${rand(job.total)} on delivery', style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFFB45309))),
            ],
          ]),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------------ history
class _HistoryTab extends StatelessWidget {
  const _HistoryTab();

  @override
  Widget build(BuildContext context) {
    final driver = context.watch<DriverState>();
    final stats = driver.stats;
    return RefreshIndicator(
      onRefresh: driver.loadHistory,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('History', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
          const SizedBox(height: 16),
          Row(children: [
            _Stat(label: 'Today', value: '${stats.today}'),
            const SizedBox(width: 10),
            _Stat(label: 'Delivered', value: '${stats.completed}'),
            const SizedBox(width: 10),
            _Stat(label: 'Delivery fees', value: rand(stats.earnings)),
          ]),
          const SizedBox(height: 20),
          if (driver.history.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 32),
              child: Text('Your finished deliveries show here.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
            ),
          for (final job in driver.history)
            ListTile(
              contentPadding: EdgeInsets.zero,
              title: Text(job.restaurantName ?? 'Order', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text('${job.ref} · ${when(job.createdAt)}'),
              trailing: StatusChip(job.status),
              onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => JobScreen(orderId: job.id, initial: job))),
            ),
        ],
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(label.toUpperCase(), style: TextStyle(fontSize: 10, letterSpacing: 1, fontWeight: FontWeight.w700, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 6),
              FittedBox(child: Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900))),
            ]),
          ),
        ),
      );
}

// ------------------------------------------------------------------ account
class _AccountTab extends StatelessWidget {
  const _AccountTab();

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthSession>().user;
    final driver = context.watch<DriverState>();
    return ListView(padding: const EdgeInsets.all(16), children: [
      Text('Account', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
      const SizedBox(height: 16),
      Card(
        child: Column(children: [
          ListTile(leading: const Icon(Icons.person_outline), title: Text(user?.fullName ?? ''), subtitle: Text(user?.email ?? '')),
          if (user?.phone != null) ListTile(leading: const Icon(Icons.phone_outlined), title: Text(formatPhone(user!.phone))),
          if (driver.restaurantName != null)
            ListTile(leading: const Icon(Icons.storefront_outlined), title: Text('Drives for ${driver.restaurantName}')),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.two_wheeler_outlined),
            title: const Text('Your vehicle'),
            subtitle: Text(driver.vehicle ?? 'Not set'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(MaterialPageRoute(
              builder: (_) => ChangeNotifierProvider.value(value: driver, child: const VehicleScreen()),
            )),
          ),
        ]),
      ),
      const SizedBox(height: 12),
      AccountMenu(
        phoneHint: 'Customers and the restaurant call this number about a delivery, and new jobs are sent to it by SMS.',
        onSignOut: () async {
          final auth = context.read<AuthSession>();
          if (driver.online) await driver.setOnline(false).catchError((_) {});
          driver.stopAll();
          await auth.logout();
        },
      ),
    ]);
  }
}

/// The driver's vehicle, as on the website's driver settings.
class VehicleScreen extends StatefulWidget {
  const VehicleScreen({super.key});

  @override
  State<VehicleScreen> createState() => _VehicleScreenState();
}

class _VehicleScreenState extends State<VehicleScreen> {
  static const _vehicles = ['Motorbike', 'Bicycle', 'Car', 'Bakkie', 'On foot'];
  late String _type = context.read<DriverState>().vehicle ?? 'Motorbike';
  final _number = TextEditingController();
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _number.text = context.read<DriverState>().vehicleNumber ?? '';
  }

  @override
  void dispose() {
    _number.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await context.read<DriverState>().saveVehicle(_type, _number.text.trim());
      if (!mounted) return;
      showDone(context, 'Vehicle saved');
      Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final options = _vehicles.contains(_type) ? _vehicles : [_type, ..._vehicles];
    return Scaffold(
      appBar: AppBar(title: const Text('Your vehicle')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('Customers see this so they know who to look out for.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
        const SizedBox(height: 12),
        RadioGroup<String>(
          groupValue: _type,
          onChanged: (v) => setState(() => _type = v ?? _type),
          child: Column(children: [
            for (final vehicle in options) RadioListTile<String>(value: vehicle, contentPadding: EdgeInsets.zero, title: Text(vehicle)),
          ]),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _number,
          textCapitalization: TextCapitalization.characters,
          decoration: const InputDecoration(labelText: 'Registration number (optional)', hintText: 'e.g. ND 123-456'),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: _busy
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
              : const Text('Save'),
        ),
      ]),
    );
  }
}
