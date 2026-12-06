import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../driver_state.dart';

/// One delivery: where to collect, where to go, who to call, and the two buttons
/// the driver presses (picked up, delivered).
class JobScreen extends StatefulWidget {
  const JobScreen({super.key, required this.orderId, this.initial});
  final String orderId;
  final Order? initial;

  @override
  State<JobScreen> createState() => _JobScreenState();
}

class _JobScreenState extends State<JobScreen> {
  bool _busy = false;

  Order? _job(DriverState driver) {
    for (final job in driver.jobs) {
      if (job.id == widget.orderId) return job;
    }
    for (final job in driver.history) {
      if (job.id == widget.orderId) return job;
    }
    return widget.initial;
  }

  Future<void> _open(Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      showDone(context, 'No app on this phone can open that.');
    }
  }

  /// Opens Google Maps (or the phone's maps app) with directions.
  void _navigate({double? lat, double? lng, String? address}) {
    final destination = lat != null && lng != null ? '$lat,$lng' : Uri.encodeComponent(address ?? '');
    _open(Uri.parse('https://www.google.com/maps/dir/?api=1&destination=$destination&travelmode=driving'));
  }

  Future<void> _set(Order job, String status) async {
    final collecting = status == 'picked_up';
    final sure = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(collecting ? 'Collected the order?' : 'Delivered?'),
        content: Text(collecting
            ? 'Tell the customer their food from ${job.restaurantName ?? 'the restaurant'} is on its way.'
            : job.paymentStatus == 'pay_on_delivery'
                ? 'Did you collect ${rand(job.total)} from the customer?'
                : 'The order is paid. Mark it as handed to the customer?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Not yet')),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
            onPressed: () => Navigator.pop(context, true),
            child: Text(collecting ? 'Yes, on my way' : 'Yes, delivered'),
          ),
        ],
      ),
    );
    if (sure != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await context.read<DriverState>().updateStatus(job, status);
      if (!mounted) return;
      showDone(context, collecting ? 'On your way. The customer can follow you.' : 'Delivered. Well done!');
      if (!collecting) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = _job(context.watch<DriverState>());
    if (job == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Text('This delivery is no longer assigned to you.')),
      );
    }
    final collecting = ['accepted', 'preparing', 'waiting_for_driver', 'ready', 'pending'].contains(job.status);
    final onTheWay = job.status == 'picked_up';

    return Scaffold(
      appBar: AppBar(title: Text('Delivery ${job.ref}'), actions: [Padding(padding: const EdgeInsets.only(right: 16), child: StatusChip(job.status))]),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 120), children: [
        if (job.status == 'cancelled')
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: const Color(0x1ADC2626), borderRadius: BorderRadius.circular(14)),
            child: const Text('This order was cancelled. Do not deliver it.', style: TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w700)),
          ),
        _Stop(
          step: '1',
          title: 'Collect from',
          name: job.restaurantName ?? 'Restaurant',
          address: job.restaurantAddress,
          phone: job.restaurantPhone,
          active: collecting,
          onNavigate: job.restaurantAddress == null ? null : () => _navigate(address: job.restaurantAddress),
          onCall: job.restaurantPhone == null ? null : () => _open(Uri.parse('tel:${job.restaurantPhone}')),
        ),
        const SizedBox(height: 12),
        _Stop(
          step: '2',
          title: 'Deliver to',
          name: job.customer?.name ?? 'Customer',
          address: job.deliveryAddress ?? 'No address on this order: call the customer',
          phone: job.customer?.phone,
          active: onTheWay,
          onNavigate: job.hasDestination || job.deliveryAddress != null
              ? () => _navigate(lat: job.deliveryLat, lng: job.deliveryLng, address: job.deliveryAddress)
              : null,
          onCall: job.customer?.phone == null ? null : () => _open(Uri.parse('tel:${job.customer!.phone}')),
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('ITEMS', style: TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurfaceVariant)),
              const SizedBox(height: 8),
              for (final line in job.lines)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('${line.quantity}x  ', style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.orange)),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(line.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                        if (line.options.isNotEmpty) Text(line.picks, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
                      ]),
                    ),
                  ]),
                ),
              const Divider(height: 24),
              Row(children: [
                Expanded(
                  child: Text(
                    job.paymentStatus == 'pay_on_delivery' ? 'Collect on delivery' : 'Paid online',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: job.paymentStatus == 'pay_on_delivery' ? const Color(0xFFB45309) : const Color(0xFF16A34A),
                    ),
                  ),
                ),
                Text(rand(job.total), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
              ]),
            ]),
          ),
        ),
      ]),
      bottomNavigationBar: (collecting || onTheWay)
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton(
                  onPressed: _busy || (collecting && job.status != 'ready')
                      ? null
                      : () => _set(job, onTheWay ? 'delivered' : 'picked_up'),
                  style: onTheWay ? FilledButton.styleFrom(backgroundColor: const Color(0xFF16A34A)) : null,
                  child: _busy
                      ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                      : Text(onTheWay
                          ? 'Delivered'
                          : job.status == 'ready'
                              ? 'I have collected it'
                              : 'Waiting for the kitchen…'),
                ),
              ),
            )
          : null,
    );
  }
}

class _Stop extends StatelessWidget {
  const _Stop({
    required this.step,
    required this.title,
    required this.name,
    required this.active,
    this.address,
    this.phone,
    this.onNavigate,
    this.onCall,
  });

  final String step;
  final String title;
  final String name;
  final String? address;
  final String? phone;
  final bool active;
  final VoidCallback? onNavigate;
  final VoidCallback? onCall;

  @override
  Widget build(BuildContext context) {
    return Card(
      shape: active
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(20), side: const BorderSide(color: Brand.orange, width: 2))
          : null,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            CircleAvatar(radius: 13, backgroundColor: active ? Brand.orange : Colors.grey.shade400,
                child: Text(step, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 13))),
            const SizedBox(width: 10),
            Text(title.toUpperCase(), style: TextStyle(fontSize: 11, letterSpacing: 1, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurfaceVariant)),
          ]),
          const SizedBox(height: 10),
          Text(name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          if (address != null) Padding(padding: const EdgeInsets.only(top: 2), child: Text(address!)),
          if (phone != null) Padding(padding: const EdgeInsets.only(top: 2), child: SelectableText(formatPhone(phone), style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          const SizedBox(height: 12),
          Row(children: [
            if (onNavigate != null)
              Expanded(child: OutlinedButton.icon(onPressed: onNavigate, icon: const Icon(Icons.navigation_outlined), label: const Text('Navigate'))),
            if (onNavigate != null && onCall != null) const SizedBox(width: 10),
            if (onCall != null)
              Expanded(child: OutlinedButton.icon(onPressed: onCall, icon: const Icon(Icons.phone_outlined), label: const Text('Call'))),
          ]),
        ]),
      ),
    );
  }
}
