import 'dart:async';
import 'dart:convert';

import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:webview_flutter/webview_flutter.dart';

/// The payment company's own page (PayFast, Ozow, Peach), inside the app.
/// When it sends the customer back to Deliver Eats, this closes and the result
/// screen asks the server whether the payment really went through.
class PaymentScreen extends StatefulWidget {
  const PaymentScreen({super.key, required this.orderId, required this.checkoutUrl, this.fields, required this.providerLabel});

  final String orderId;
  final String checkoutUrl;
  /// PayFast and Peach need these POSTed to `checkoutUrl`; Ozow just opens the address
  final Map<String, String>? fields;
  final String providerLabel;

  @override
  State<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends State<PaymentScreen> {
  late final WebViewController _web;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _web = WebViewController()
      ..setJavaScriptMode(JavaScriptMode.unrestricted)
      ..setNavigationDelegate(NavigationDelegate(
        onPageFinished: (_) => mounted ? setState(() => _loading = false) : null,
        onNavigationRequest: (request) {
          // The payment company sends the customer back to ".../customer/payment?status=..."
          final uri = Uri.tryParse(request.url);
          if (uri != null && uri.path.endsWith('/customer/payment')) {
            _finish(uri.queryParameters['status'] ?? 'returned');
            return NavigationDecision.prevent;
          }
          return NavigationDecision.navigate;
        },
      ));
    final fields = widget.fields;
    if (fields == null || fields.isEmpty) {
      _web.loadRequest(Uri.parse(widget.checkoutUrl));
    } else {
      _web.loadHtmlString(_autoPostForm(widget.checkoutUrl, fields));
    }
  }

  /// A page that immediately sends the payment details to the payment company.
  static String _autoPostForm(String action, Map<String, String> fields) {
    const escape = HtmlEscape(HtmlEscapeMode.attribute);
    final inputs = fields.entries.map((e) => '<input type="hidden" name="${escape.convert(e.key)}" value="${escape.convert(e.value)}">').join();
    return '<!doctype html><html><head><meta name="viewport" content="width=device-width, initial-scale=1"></head>'
        '<body style="font-family:sans-serif;text-align:center;padding-top:40vh;color:#555" onload="document.forms[0].submit()">'
        'Opening the secure payment page…'
        '<form method="post" action="${escape.convert(action)}">$inputs</form></body></html>';
  }

  void _finish(String status) {
    if (!mounted) return;
    Navigator.of(context).pushReplacement(
      MaterialPageRoute(builder: (_) => PaymentResultScreen(orderId: widget.orderId, cancelled: status == 'cancelled')),
    );
  }

  Future<bool> _confirmLeave() async {
    final leave = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Leave the payment?'),
        content: const Text('If you have not paid yet, your order will not be sent to the kitchen. '
            'If you already paid, it will still be confirmed.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Stay')),
          TextButton(onPressed: () => Navigator.pop(context, true), child: const Text('Leave')),
        ],
      ),
    );
    return leave == true;
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) async {
        if (didPop) return;
        if (await _confirmLeave()) _finish('returned');
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(widget.providerLabel, maxLines: 1, overflow: TextOverflow.ellipsis),
          leading: IconButton(
            icon: const Icon(Icons.close),
            tooltip: 'Close',
            onPressed: () async {
              if (await _confirmLeave()) _finish('returned');
            },
          ),
        ),
        body: Stack(children: [
          WebViewWidget(controller: _web),
          if (_loading) const LinearProgressIndicator(),
        ]),
      ),
    );
  }
}

/// Coming back from the payment page proves nothing by itself: the payment
/// company tells the server separately, usually within seconds. So ask a few times.
class PaymentResultScreen extends StatefulWidget {
  const PaymentResultScreen({super.key, required this.orderId, this.cancelled = false});
  final String orderId;
  final bool cancelled;

  @override
  State<PaymentResultScreen> createState() => _PaymentResultScreenState();
}

enum _Outcome { checking, paid, waiting, failed }

class _PaymentResultScreenState extends State<PaymentResultScreen> {
  static const _checkAt = [0, 2500, 5000, 9000, 15000, 25000, 40000];
  _Outcome _outcome = _Outcome.checking;
  final List<Timer> _timers = [];
  bool _stopped = false;

  @override
  void initState() {
    super.initState();
    if (widget.cancelled) {
      _outcome = _Outcome.failed;
      _check(false); // still check once, in case it went through anyway
    } else {
      for (var i = 0; i < _checkAt.length; i++) {
        _timers.add(Timer(Duration(milliseconds: _checkAt[i]), () => _check(i == _checkAt.length - 1)));
      }
    }
  }

  @override
  void dispose() {
    _stopped = true;
    for (final t in _timers) {
      t.cancel();
    }
    super.dispose();
  }

  Future<void> _check(bool last) async {
    if (_stopped) return;
    try {
      final result = await ApiClient.instance.post('/payments/order/${widget.orderId}/check') as Map<String, dynamic>;
      if (_stopped || !mounted) return;
      final status = result['payment_status'];
      if (status == 'completed') return _end(_Outcome.paid);
      if (status == 'failed') return _end(_Outcome.failed);
    } catch (_) {
      // network hiccup: the next check tries again
    }
    if (last && mounted && !widget.cancelled) setState(() => _outcome = _Outcome.waiting);
  }

  void _end(_Outcome outcome) {
    _stopped = true;
    for (final t in _timers) {
      t.cancel();
    }
    setState(() => _outcome = outcome);
  }

  @override
  Widget build(BuildContext context) {
    final (icon, color, title, text) = switch (_outcome) {
      _Outcome.checking => (Icons.hourglass_top, Brand.orange, 'Checking your payment',
          'One moment while we confirm it with the payment company. Please don\'t pay again.'),
      _Outcome.paid => (Icons.check_circle, const Color(0xFF16A34A), 'Payment successful',
          'Thank you! Your order is with the kitchen now. Follow it in Orders.'),
      _Outcome.waiting => (Icons.schedule, const Color(0xFFCA8A04), 'Confirming your payment',
          'The payment company has not confirmed yet. Please don\'t pay again: we\'ll update your order as soon as it comes through.'),
      _Outcome.failed => (Icons.cancel, const Color(0xFFDC2626), 'Payment not completed',
          'You were not charged, and the order was not sent to the kitchen.'),
    };
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (_outcome == _Outcome.checking)
              const Center(child: SizedBox(width: 64, height: 64, child: CircularProgressIndicator(strokeWidth: 5)))
            else
              Icon(icon, size: 80, color: color),
            const SizedBox(height: 24),
            Text(title, textAlign: TextAlign.center, style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w900)),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: TextStyle(fontSize: 16, color: Theme.of(context).colorScheme.onSurfaceVariant)),
            const SizedBox(height: 32),
            if (_outcome != _Outcome.checking)
              FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('See my orders')),
          ]),
        ),
      ),
    );
  }
}
