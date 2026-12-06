import 'dart:io';

import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:provider/provider.dart';

import '../cart.dart';
import 'cart_screen.dart';

/// The customer's orders, updated live as the kitchen and the driver move them on.
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => OrdersScreenState();
}

class OrdersScreenState extends State<OrdersScreen> {
  final _api = ApiClient.instance;
  List<Order> _orders = [];
  bool _loading = true;
  Object? _error;
  late final LiveSocket _live;

  @override
  void initState() {
    super.initState();
    reload();
    _live = LiveSocket('/ws/orders/updates', onMessage: (message) {
      if (message['type'] == 'order_updated' || message['type'] == 'new_order') reload();
    })
      ..start();
  }

  @override
  void dispose() {
    _live.stop();
    super.dispose();
  }

  Future<void> reload() async {
    try {
      final list = await _api.get('/orders/my', query: {'limit': 100}) as List;
      _orders = [for (final o in list) Order.fromJson(o as Map<String, dynamic>)];
      _error = null;
    } catch (e) {
      _error = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final active = _orders.where((o) => !o.finished).toList();
    final past = _orders.where((o) => o.finished).toList();
    return SafeArea(
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null && _orders.isEmpty
              ? ErrorRetry(error: _error!, onRetry: reload)
              : RefreshIndicator(
                  onRefresh: reload,
                  child: ListView(padding: const EdgeInsets.all(16), children: [
                    Text('Your orders', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
                    const SizedBox(height: 12),
                    if (_orders.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 60),
                        child: Text('No orders yet. Find something good on the Eat tab.',
                            textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      ),
                    for (final order in active) _OrderTile(order: order, onChanged: reload),
                    if (past.isNotEmpty && active.isNotEmpty) const SizedBox(height: 12),
                    if (past.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Text('EARLIER', style: TextStyle(fontSize: 12, letterSpacing: 1, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurfaceVariant)),
                      ),
                    for (final order in past) _OrderTile(order: order, onChanged: reload),
                  ]),
                ),
    );
  }
}

class _OrderTile extends StatelessWidget {
  const _OrderTile({required this.order, required this.onChanged});
  final Order order;
  final Future<void> Function() onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () async {
            await Navigator.of(context).push(MaterialPageRoute(builder: (_) => OrderScreen(order: order)));
            onChanged();
          },
          child: Padding(
            padding: const EdgeInsets.all(14),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(order.restaurantName ?? 'Order', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 2),
                  Text('${order.ref} · ${itemCount(order.itemCount)} · ${when(order.createdAt)}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                  const SizedBox(height: 6),
                  Wrap(spacing: 6, runSpacing: 4, children: [
                    StatusChip(order.status),
                    if (order.refundDue) const _Badge('Refund due', Color(0xFFCA8A04)),
                  ]),
                ]),
              ),
              Text(rand(order.total), style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w900)),
            ]),
          ),
        ),
      ),
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge(this.text, this.color);
  final String text;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
        child: Text(text.toUpperCase(), style: TextStyle(color: color, fontSize: 10, fontWeight: FontWeight.w800, letterSpacing: 0.8)),
      );
}

// ------------------------------------------------------------------ one order
class OrderScreen extends StatefulWidget {
  const OrderScreen({super.key, required this.order});
  final Order order;

  @override
  State<OrderScreen> createState() => _OrderScreenState();
}

class _OrderScreenState extends State<OrderScreen> {
  static const _steps = [
    ('Order placed', 'The restaurant has your order.'),
    ('Being prepared', 'The kitchen accepted it and is cooking.'),
    ('Ready', 'Packed and waiting for the driver.'),
    ('On the way', 'Your driver has it.'),
    ('Delivered', 'Enjoy!'),
  ];
  static const _stepOf = {'pending': 0, 'accepted': 1, 'waiting_for_driver': 1, 'preparing': 1, 'ready': 2, 'picked_up': 3, 'delivered': 4};

  late Order _order = widget.order;
  late final LiveSocket _updates;
  bool _again = false;
  bool _sharing = false;

  /// Download the invoice PDF and open the phone's share sheet (save, WhatsApp, email...).
  Future<void> _shareInvoice() async {
    setState(() => _sharing = true);
    try {
      final bytes = await ApiClient.instance.download('/orders/${_order.id}/invoice.pdf');
      final folder = await getTemporaryDirectory();
      final file = File('${folder.path}/invoice-${_order.ref.substring(1)}.pdf');
      await file.writeAsBytes(bytes, flush: true);
      await SharePlus.instance.share(ShareParams(
        files: [XFile(file.path, mimeType: 'application/pdf')],
        subject: 'Invoice ${_order.ref} · ${_order.restaurantName ?? 'Deliver Eats'}',
      ));
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  /// The same dishes and choices into the basket, from TODAY's menu (prices and
  /// choices may have changed); anything no longer on the menu is left out.
  Future<void> _orderAgain() async {
    final cart = context.read<Cart>();
    final restaurantId = _order.restaurantId!;
    setState(() => _again = true);
    try {
      final results = await Future.wait([
        ApiClient.instance.get('/restaurant/$restaurantId'),
        ApiClient.instance.get('/menus/restaurant/$restaurantId'),
      ]);
      final restaurant = Restaurant.fromJson(results[0] as Map<String, dynamic>);
      final menu = [for (final m in results[1] as List) MenuItem.fromJson(m as Map<String, dynamic>)];
      var added = 0, skipped = 0;
      for (final line in _order.lines) {
        final dish = menu.where((m) => m.id == line.menuItemId).firstOrNull;
        if (dish == null || !dish.available) {
          skipped++;
          continue;
        }
        final ids = <String>[];
        var matched = true;
        for (final pick in line.options) {
          final choice = dish.options
              .where((g) => g.name == pick.group)
              .expand((g) => g.choices)
              .where((c) => c.name == pick.name && c.available)
              .firstOrNull;
          if (choice == null) {
            matched = false;
            break;
          }
          ids.add(choice.id);
        }
        if (!matched || dish.missing(ids).isNotEmpty) {
          skipped++;
          continue;
        }
        cart.add(restaurant, dish, choiceIds: ids, quantity: line.quantity);
        added++;
      }
      if (!mounted) return;
      if (added == 0) {
        showDone(context, 'These dishes are no longer on the menu as you ordered them.');
        return;
      }
      if (skipped > 0) showDone(context, '$skipped dish${skipped > 1 ? 'es' : ''} changed on the menu and ${skipped > 1 ? 'were' : 'was'} left out.');
      await Navigator.of(context).push(MaterialPageRoute(builder: (_) => const CartScreen()));
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _again = false);
    }
  }

  @override
  void initState() {
    super.initState();
    _updates = LiveSocket('/ws/orders/updates', onMessage: (message) {
      if (message['order_id'] == _order.id || message['type'] == 'order_updated') _reload();
    })
      ..start();
  }

  @override
  void dispose() {
    _updates.stop();
    super.dispose();
  }

  Future<void> _reload() async {
    try {
      final list = await ApiClient.instance.get('/orders/my', query: {'limit': 100}) as List;
      final fresh = list.cast<Map<String, dynamic>>().where((o) => o['id'] == _order.id).firstOrNull;
      if (fresh != null && mounted) setState(() => _order = Order.fromJson(fresh));
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final order = _order;
    final current = _stepOf[order.status] ?? 0;
    final kitchenHasIt = !['pending', 'failed', 'unpaid'].contains(order.paymentStatus) || order.status != 'pending';
    return Scaffold(
      appBar: AppBar(title: Text(order.restaurantName ?? 'Order')),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(children: [
          Expanded(child: Text('${order.ref} · ${when(order.createdAt)}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))),
          StatusChip(order.status),
        ]),
        const SizedBox(height: 16),
        if (order.status == 'cancelled')
          _Note(
            color: const Color(0xFFDC2626),
            text: order.refundDue
                ? 'This order was cancelled. You paid online, so ${order.restaurantName ?? 'the restaurant'} has been asked to refund you. '
                    'Contact them if the money is not back within 7 days.'
                : 'This order was cancelled.',
          )
        else ...[
          for (var i = 0; i < _steps.length; i++)
            _Step(
              title: _steps[i].$1,
              detail: i == current && order.status != 'delivered'
                  ? (order.status == 'waiting_for_driver' ? 'Being prepared. A driver is assigned as soon as one is free.' : _steps[i].$2)
                  : null,
              done: i < current || (i == current && order.status == 'delivered'),
              now: i == current && order.status != 'delivered',
            ),
          if (order.status == 'picked_up') _LiveMap(order: order),
        ],
        if (!order.finished && kitchenHasIt && order.restaurantPhone != null) ...[
          const SizedBox(height: 16),
          _RestaurantNumber(name: order.restaurantName ?? 'the restaurant', phone: order.restaurantPhone!),
        ],
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              for (final line in order.lines)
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
                    Text(rand(line.price * line.quantity)),
                  ]),
                ),
              const Divider(height: 20),
              if (order.discount > 0)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    Expanded(child: Text(order.promotionTitle ?? 'Discount', style: const TextStyle(color: Color(0xFF16A34A), fontWeight: FontWeight.w700))),
                    Text('-${rand(order.discount)}', style: const TextStyle(color: Color(0xFF16A34A), fontWeight: FontWeight.w700)),
                  ]),
                ),
              Row(children: [const Expanded(child: Text('Delivery')), Text(order.deliveryFee == 0 ? 'Free' : rand(order.deliveryFee))]),
              const SizedBox(height: 4),
              Row(children: [
                const Expanded(child: Text('Total', style: TextStyle(fontWeight: FontWeight.w900, fontSize: 17))),
                Text(rand(order.total), style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17)),
              ]),
            ]),
          ),
        ),
        if (order.status == 'delivered') ...[const SizedBox(height: 16), _RateOrder(order: order, onRated: _reload)],
        if (order.paymentStatus == 'completed' || order.status == 'delivered') ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _sharing ? null : _shareInvoice,
            icon: const Icon(Icons.receipt_long_outlined),
            label: Text(_sharing ? 'Getting the invoice…' : 'Invoice (save or share)'),
          ),
        ],
        if (order.finished && order.restaurantId != null) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: _again ? null : _orderAgain,
            icon: const Icon(Icons.replay),
            label: Text(_again ? 'Adding…' : 'Order again'),
          ),
        ],
      ]),
    );
  }
}

class _Step extends StatelessWidget {
  const _Step({required this.title, this.detail, required this.done, required this.now});
  final String title;
  final String? detail;
  final bool done;
  final bool now;

  @override
  Widget build(BuildContext context) {
    final color = done ? const Color(0xFF16A34A) : (now ? Brand.orange : Colors.grey.shade400);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(done ? Icons.check_circle : (now ? Icons.radio_button_checked : Icons.radio_button_unchecked), color: color),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: TextStyle(fontWeight: FontWeight.w800, color: done || now ? null : Colors.grey)),
            if (detail != null) Text(detail!, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
          ]),
        ),
      ]),
    );
  }
}

class _Note extends StatelessWidget {
  const _Note({required this.color, required this.text});
  final Color color;
  final String text;
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: color.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
        child: Text(text, style: TextStyle(color: color, fontWeight: FontWeight.w700)),
      );
}

/// "Need to change or cancel?": shows the restaurant's number (tap to copy).
class _RestaurantNumber extends StatefulWidget {
  const _RestaurantNumber({required this.name, required this.phone});
  final String name;
  final String phone;
  @override
  State<_RestaurantNumber> createState() => _RestaurantNumberState();
}

class _RestaurantNumberState extends State<_RestaurantNumber> {
  bool _shown = false;
  @override
  Widget build(BuildContext context) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.phone_outlined, color: Brand.orangeDark),
        title: const Text('Need to change or cancel?'),
        subtitle: Text(_shown ? formatPhone(widget.phone) : 'Call ${widget.name}',
            style: TextStyle(fontWeight: FontWeight.w800, color: _shown ? null : Brand.orangeDark, fontSize: _shown ? 18 : null)),
        trailing: _shown ? const Icon(Icons.copy, size: 20) : null,
        onTap: () {
          if (!_shown) return setState(() => _shown = true);
          Clipboard.setData(ClipboardData(text: widget.phone));
          showDone(context, 'Number copied');
        },
      ),
    );
  }
}

/// The driver on a map while the order is on its way.
class _LiveMap extends StatefulWidget {
  const _LiveMap({required this.order});
  final Order order;
  @override
  State<_LiveMap> createState() => _LiveMapState();
}

class _LiveMapState extends State<_LiveMap> {
  final _map = MapController();
  late final LiveSocket _socket;
  LatLng? _driver;
  DateTime? _seen;
  bool _available = true;
  bool _userMoved = false;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _socket = LiveSocket('/ws/orders/order/${widget.order.id}', onMessage: (message) {
      if (message['type'] == 'tracking_unavailable') return setState(() => _available = false);
      final lat = message['lat'], lng = message['lng'];
      if (lat is num && lng is num) {
        setState(() {
          _driver = LatLng(lat.toDouble(), lng.toDouble());
          _seen = DateTime.now();
        });
        _frame();
      }
    })
      ..start();
  }

  @override
  void dispose() {
    _socket.stop();
    super.dispose();
  }

  LatLng? get _home => widget.order.hasDestination ? LatLng(widget.order.deliveryLat!, widget.order.deliveryLng!) : null;

  void _frame() {
    final driver = _driver;
    if (driver == null || _userMoved || !_ready) return;
    final home = _home;
    if (home == null) {
      _map.move(driver, 16);
    } else {
      _map.fitCamera(CameraFit.bounds(bounds: LatLngBounds(driver, home), padding: const EdgeInsets.all(48), maxZoom: 16));
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) return const SizedBox();
    final driver = _driver;
    if (driver == null) {
      return Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text("Waiting for your driver's location…", style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
    }
    final home = _home;
    final away = home == null ? null : const Distance().as(LengthUnit.Meter, driver, home) / 1000;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(
        away == null ? 'Your driver is on the move' : away < 0.15 ? 'Your driver is arriving' : 'Your driver is about ${away.toStringAsFixed(1)} km away',
        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
      ),
      if (_seen != null) Text('Updated ${when(_seen!)}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 12)),
      const SizedBox(height: 8),
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: SizedBox(
          height: 260,
          child: FlutterMap(
            mapController: _map,
            options: MapOptions(
              initialCenter: driver,
              initialZoom: 15,
              onMapReady: () {
                _ready = true;
                _frame();
              },
              onPositionChanged: (_, hasGesture) {
                if (hasGesture) _userMoved = true; // stop re-framing under the customer's finger
              },
            ),
            children: [
              TileLayer(urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png', userAgentPackageName: 'co.delivereats.delivereats_customer'),
              MarkerLayer(markers: [
                if (home != null)
                  Marker(point: home, width: 40, height: 40, child: const _Pin(icon: Icons.home, color: Brand.ink)),
                Marker(point: driver, width: 44, height: 44, child: const _Pin(icon: Icons.delivery_dining, color: Brand.orangeDark)),
              ]),
              const RichAttributionWidget(attributions: [TextSourceAttribution('OpenStreetMap contributors')]),
            ],
          ),
        ),
      ),
    ]);
  }
}

class _Pin extends StatelessWidget {
  const _Pin({required this.icon, required this.color});
  final IconData icon;
  final Color color;
  @override
  Widget build(BuildContext context) => Container(
        decoration: BoxDecoration(
          color: color,
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white, width: 3),
          boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black38)],
        ),
        child: Icon(icon, color: Colors.white, size: 20),
      );
}

class _RateOrder extends StatefulWidget {
  const _RateOrder({required this.order, required this.onRated});
  final Order order;
  final Future<void> Function() onRated;
  @override
  State<_RateOrder> createState() => _RateOrderState();
}

class _RateOrderState extends State<_RateOrder> {
  int _stars = 0;
  final _comment = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() => _busy = true);
    try {
      await ApiClient.instance.post('/orders/${widget.order.id}/review',
          body: {'rating': _stars, if (_comment.text.trim().isNotEmpty) 'comment': _comment.text.trim()});
      if (mounted) showDone(context, 'Thanks for your rating!');
      await widget.onRated();
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final given = widget.order.myRating;
    if (given != null) {
      return Row(children: [
        for (var i = 1; i <= 5; i++) Icon(i <= given ? Icons.star_rounded : Icons.star_border_rounded, color: const Color(0xFFF59E0B)),
        const SizedBox(width: 8),
        const Text('Thanks for rating this order.'),
      ]);
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text('How was it?', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
      Row(children: [
        for (var i = 1; i <= 5; i++)
          IconButton(
            tooltip: '$i star${i == 1 ? '' : 's'}',
            onPressed: () => setState(() => _stars = i),
            icon: Icon(i <= _stars ? Icons.star_rounded : Icons.star_border_rounded, size: 34, color: const Color(0xFFF59E0B)),
          ),
      ]),
      if (_stars > 0) ...[
        TextField(controller: _comment, maxLength: 500, maxLines: 2, decoration: const InputDecoration(hintText: 'Anything to tell the restaurant? (optional)')),
        FilledButton(onPressed: _busy ? null : _send, child: const Text('Send rating')),
      ],
    ]);
  }
}
