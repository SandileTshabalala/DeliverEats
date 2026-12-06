import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../cart.dart';
import 'account_screen.dart';
import 'cart_screen.dart';
import 'home_screen.dart';
import 'orders_screen.dart';

/// The three tabs, with the basket bar above them while there is something in it.
class Shell extends StatefulWidget {
  const Shell({super.key});

  /// Jump to the Orders tab (after placing an order)
  static void showOrders(BuildContext context) => context.findAncestorStateOfType<_ShellState>()?._go(1);

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;
  final _ordersKey = GlobalKey<OrdersScreenState>();

  void _go(int tab) {
    setState(() => _tab = tab);
    if (tab == 1) _ordersKey.currentState?.reload();
  }

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    return Scaffold(
      body: IndexedStack(index: _tab, children: [
        const HomeScreen(),
        OrdersScreen(key: _ordersKey),
        const AccountScreen(),
      ]),
      bottomNavigationBar: Column(mainAxisSize: MainAxisSize.min, children: [
        if (!cart.isEmpty && _tab == 0) const _CartBar(),
        NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _go,
          destinations: const [
            NavigationDestination(icon: Icon(Icons.restaurant_outlined), selectedIcon: Icon(Icons.restaurant), label: 'Eat'),
            NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Orders'),
            NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Account'),
          ],
        ),
      ]),
    );
  }
}

class _CartBar extends StatelessWidget {
  const _CartBar();

  @override
  Widget build(BuildContext context) {
    final cart = context.watch<Cart>();
    return Material(
      color: Brand.orangeDark,
      child: InkWell(
        onTap: () async {
          final placed = await Navigator.of(context).push<bool>(MaterialPageRoute(builder: (_) => const CartScreen()));
          if (placed == true && context.mounted) Shell.showOrders(context);
        },
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
              decoration: BoxDecoration(color: Colors.white24, borderRadius: BorderRadius.circular(8)),
              child: Text('${cart.count}', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text('View basket · ${cart.restaurantName ?? ''}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
            ),
            Text(rand(cart.subtotal), style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900)),
          ]),
        ),
      ),
    );
  }
}
