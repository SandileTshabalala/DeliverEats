import 'dart:async';
import 'dart:math';

import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../cart.dart';
import 'address_screen.dart';
import 'payment_screen.dart';

class PayMethod {
  PayMethod(this.name, this.label);
  final String name;
  final String label;
  bool get online => const ['payfast', 'ozow', 'peach'].contains(name);
}

/// The basket: lines, where to deliver, how to pay, and "Place order".
/// Every price is checked by the server (the quote); nothing here sets one.
class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _api = ApiClient.instance;
  List<PayMethod> _methods = [];
  String? _method;
  String? _addressId;
  Map<String, dynamic>? _quote;
  String? _quoteError;
  bool _placing = false;
  Timer? _requote;
  // a restaurant promo code (the server checks it and works out the discount)
  final _promoInput = TextEditingController();
  String? _promoCode;
  String? _promoError;

  // One key per checkout: if a weak signal makes the phone send "place order"
  // twice, the server returns the first order instead of making a second.
  String _checkoutKey = _newKey();
  String _signature = '';

  static String _newKey() {
    final random = Random.secure();
    return List.generate(16, (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
  }

  @override
  void initState() {
    super.initState();
    final user = context.read<AuthSession>().user;
    final addresses = user?.addresses ?? [];
    _addressId = (addresses.where((a) => a.isDefault).firstOrNull ?? addresses.firstOrNull)?.id;
    _loadMethods();
  }

  @override
  void dispose() {
    _requote?.cancel();
    _promoInput.dispose();
    super.dispose();
  }

  Future<void> _loadMethods() async {
    final cart = context.read<Cart>();
    if (cart.restaurantId == null) return;
    try {
      final list = await _api.get('/payments/config', query: {'restaurant_id': cart.restaurantId}) as List;
      final methods = [
        for (final m in list)
          if (!(m['provider_name'] as String).contains('stripe')) PayMethod(m['provider_name'] as String, m['display_name'] as String),
      ];
      setState(() {
        _methods = methods;
        _method ??= methods.firstOrNull?.name;
      });
    } catch (_) {
      // shown as "no payment methods" below
    }
  }

  void _scheduleQuote(Cart cart) {
    final signature = '${cart.lines.map((l) => '${l.key}x${l.quantity}').join(',')}@$_addressId#${_promoCode ?? ''}';
    if (signature == _signature) return;
    _signature = signature;
    _checkoutKey = _newKey(); // a changed basket or address is a new checkout
    _requote?.cancel();
    _requote = Timer(const Duration(milliseconds: 400), () => _getQuote(cart));
  }

  Future<void> _getQuote(Cart cart) async {
    if (cart.isEmpty) return;
    try {
      final quote = await _api.post('/orders/quote', body: {
        'restaurant_id': cart.restaurantId,
        'address_id': _addressId,
        'items': cart.toOrderItems(),
        'promo_code': ?_promoCode,
      }) as Map<String, dynamic>;
      if (mounted) {
        setState(() {
          _quote = quote;
          _quoteError = null;
        });
      }
    } catch (error) {
      if (!mounted) return;
      if (_promoCode != null) {
        // the code is the problem: say why, and price the basket without it
        setState(() {
          _promoError = error.toString();
          _promoCode = null;
        });
        return;
      }
      setState(() {
        _quote = null;
        _quoteError = error.toString();
      });
    }
  }

  /// "Add R30,00 more for free delivery": the restaurant's free-delivery amount,
  /// or one of its deals with a minimum order. The closer one is shown.
  String? _nudge(Map<String, dynamic>? quote) {
    if (quote == null) return null;
    double read(dynamic v) => double.tryParse('${v ?? ''}') ?? 0;
    final options = <(double, String)>[];
    if (quote['free_delivery'] != true && quote['free_delivery_over'] != null && read(quote['delivery_fee']) > 0) {
      final add = read(quote['free_delivery_over']) - read(quote['subtotal']);
      if (add > 0) options.add((add, 'for free delivery'));
    }
    final deal = quote['next_deal'];
    if (deal is Map) {
      final summary = '${deal['summary']}'.replaceAll(RegExp(r' on orders over .*'), '');
      final what = deal['kind'] == 'free_delivery' ? 'for free delivery' : 'to get $summary';
      options.add((read(deal['add']), '$what (${deal['title']})'));
    }
    if (options.isEmpty) return null;
    options.sort((a, b) => a.$1.compareTo(b.$1));
    return 'Add ${rand(options.first.$1)} more ${options.first.$2}.';
  }

  Future<void> _addAddress() async {
    final added = await Navigator.of(context).push<String>(MaterialPageRoute(builder: (_) => const AddressScreen()));
    if (added != null && mounted) setState(() => _addressId = added);
  }

  Future<void> _place() async {
    final cart = context.read<Cart>();
    final method = _methods.where((m) => m.name == _method).firstOrNull;
    if (_addressId == null) return showDone(context, 'Add the address we must deliver to.');
    if (method == null) return showDone(context, 'Choose how you will pay.');
    setState(() => _placing = true);
    try {
      final order = await _api.post('/orders/', headers: {'Idempotency-Key': _checkoutKey}, body: {
        'restaurant_id': cart.restaurantId,
        'address_id': _addressId,
        'items': cart.toOrderItems(),
        'promo_code': ?_promoCode,
      }) as Map<String, dynamic>;
      final orderId = order['id'] as String;
      final payment = await _api.post('/payments/', body: {'order_id': orderId, 'provider_name': method.name}) as Map<String, dynamic>;
      // The order exists now: the basket is done either way
      cart.clear();
      if (!mounted) return;
      if (method.online && payment['checkout_url'] != null) {
        await Navigator.of(context).pushReplacement(MaterialPageRoute(
          builder: (_) => PaymentScreen(
            orderId: orderId,
            checkoutUrl: payment['checkout_url'] as String,
            fields: (payment['checkout_fields'] as Map?)?.map((k, v) => MapEntry(k.toString(), v.toString())),
            providerLabel: method.label,
          ),
        ));
      } else {
        showDone(context, 'Order placed! The kitchen has it now.');
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted) showError(context, error);
    } finally {
      if (mounted) setState(() => _placing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    final user = context.watch<AuthSession>().user;
    final addresses = user?.addresses ?? [];
    if (_addressId != null && !addresses.any((a) => a.id == _addressId)) _addressId = addresses.firstOrNull?.id;
    _scheduleQuote(cart);

    if (cart.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Basket')),
        body: const Center(child: Text('Your basket is empty.')),
      );
    }
    final quote = _quote;
    double money(String key) => double.tryParse('${quote?[key] ?? ''}') ?? 0;

    return Scaffold(
      appBar: AppBar(title: Text(cart.restaurantName ?? 'Basket')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 24), children: [
        for (final line in cart.lines)
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(line.name, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    if (line.picks.isNotEmpty) Text(line.picksText, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    Text('Each ${rand(line.unitPrice)}', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant, fontSize: 13)),
                  ]),
                ),
                IconButton(tooltip: 'One less', onPressed: () => cart.change(line, -1), icon: const Icon(Icons.remove_circle_outline)),
                Text('${line.quantity}', style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16)),
                IconButton(tooltip: 'One more', onPressed: () => cart.change(line, 1), icon: const Icon(Icons.add_circle_outline)),
              ]),
            ),
          ),
        const SizedBox(height: 12),
        _Heading('Deliver to'),
        if (addresses.isEmpty)
          OutlinedButton.icon(onPressed: _addAddress, icon: const Icon(Icons.add_location_alt_outlined), label: const Text('Add your address'))
        else ...[
          RadioGroup<String>(
            groupValue: _addressId,
            onChanged: (v) => setState(() => _addressId = v),
            child: Column(children: [
              for (final address in addresses)
                RadioListTile<String>(
                  value: address.id,
                  contentPadding: EdgeInsets.zero,
                  title: Text(address.text, maxLines: 2, overflow: TextOverflow.ellipsis),
                  subtitle: address.instructions == null ? null : Text(address.instructions!),
                ),
            ]),
          ),
          TextButton.icon(onPressed: _addAddress, icon: const Icon(Icons.add), label: const Text('Another address')),
        ],
        const SizedBox(height: 12),
        _Heading('Pay with'),
        if (_methods.isEmpty)
          Text('This restaurant has no payment method set up yet.', style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))
        else
          RadioGroup<String>(
            groupValue: _method,
            onChanged: (v) => setState(() => _method = v),
            child: Column(children: [
              for (final method in _methods)
                RadioListTile<String>(value: method.name, contentPadding: EdgeInsets.zero, title: Text(method.label)),
            ]),
          ),
        const SizedBox(height: 12),
        _Heading('Promo code'),
        if (_promoCode != null && quote?['promo_code'] != null)
          Card(
            child: ListTile(
              leading: const Icon(Icons.local_offer, color: Color(0xFF16A34A)),
              title: Text('Code ${quote!['promo_code']} applied', style: const TextStyle(fontWeight: FontWeight.w800)),
              subtitle: quote['promotion_summary'] == null ? null : Text('${quote['promotion_summary']}'),
              trailing: TextButton(
                onPressed: () => setState(() {
                  _promoCode = null;
                  _promoInput.clear();
                }),
                child: const Text('Remove'),
              ),
            ),
          )
        else
          Row(children: [
            Expanded(
              child: TextField(
                controller: _promoInput,
                textCapitalization: TextCapitalization.characters,
                maxLength: 30,
                decoration: InputDecoration(hintText: 'e.g. KASI20', counterText: '', errorText: _promoError, errorMaxLines: 3),
                onChanged: (_) => _promoError == null ? null : setState(() => _promoError = null),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
              onPressed: () {
                final code = _promoInput.text.trim();
                if (code.isEmpty) return;
                setState(() {
                  _promoError = null;
                  _promoCode = code;
                });
              },
              child: const Text('Apply'),
            ),
          ]),
        const SizedBox(height: 12),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: _quoteError != null
                ? Text(_quoteError!, style: const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w600))
                : Column(children: [
                    _Row('Food', rand(quote == null ? cart.subtotal : money('subtotal'))),
                    if (money('discount') > 0)
                      _Row('${quote?['promotion_title'] ?? 'Discount'}', '-${rand(money('discount'))}', color: const Color(0xFF16A34A)),
                    _Row('Delivery', quote == null ? '…' : (money('delivery_fee') == 0 ? 'Free' : rand(money('delivery_fee')))),
                    const Divider(height: 20),
                    _Row('Total', quote == null ? '…' : rand(money('total')), bold: true),
                    if (_nudge(quote) != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: Text(_nudge(quote)!, style: const TextStyle(color: Brand.orangeDark, fontWeight: FontWeight.w700)),
                      ),
                  ]),
          ),
        ),
      ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: FilledButton(
            onPressed: _placing || _quote == null || _methods.isEmpty || _addressId == null ? null : _place,
            child: _placing
                ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5, color: Colors.white))
                : Text(_addressId == null
                    ? 'Add an address first'
                    : 'Place order${_quote == null ? '' : ' · ${rand(money('total'))}'}'),
          ),
        ),
      ),
    );
  }
}

class _Heading extends StatelessWidget {
  const _Heading(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Text(text.toUpperCase(), style: TextStyle(fontSize: 12, letterSpacing: 1, fontWeight: FontWeight.w800, color: Theme.of(context).colorScheme.onSurfaceVariant)),
      );
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value, {this.bold = false, this.color});
  final String label;
  final String value;
  final bool bold;
  final Color? color;
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(fontWeight: bold ? FontWeight.w900 : FontWeight.w500, fontSize: bold ? 18 : 15, color: color);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(children: [Expanded(child: Text(label, style: style)), Text(value, style: style)]),
    );
  }
}
