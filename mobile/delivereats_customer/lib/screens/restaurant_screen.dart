import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../cart.dart';

/// A restaurant's menu, grouped by its sections. Dishes with choices open a sheet.
class RestaurantScreen extends StatefulWidget {
  const RestaurantScreen({super.key, required this.restaurantId});
  final String restaurantId;

  @override
  State<RestaurantScreen> createState() => _RestaurantScreenState();
}

class _RestaurantScreenState extends State<RestaurantScreen> {
  final _api = ApiClient.instance;
  Restaurant? _restaurant;
  List<MenuItem> _items = [];
  bool _loading = true;
  String _search = '';
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await Future.wait([
        _api.get('/restaurant/${widget.restaurantId}'),
        _api.get('/menus/restaurant/${widget.restaurantId}'),
      ]);
      _restaurant = Restaurant.fromJson(results[0] as Map<String, dynamic>);
      _items = [for (final i in results[1] as List) MenuItem.fromJson(i as Map<String, dynamic>)];
    } catch (e) {
      _error = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _add(MenuItem item, {List<String> choiceIds = const [], int quantity = 1}) {
    final restaurant = _restaurant!;
    final switched = context.read<Cart>().add(restaurant, item, choiceIds: choiceIds, quantity: quantity);
    showDone(context, switched ? 'Your basket was from another restaurant, so a new one was started.' : '$quantity × ${item.name} added');
  }

  Future<void> _open(MenuItem item) async {
    final open = _restaurant?.isOpen != false && item.available;
    final result = await showModalBottomSheet<(int, List<String>)>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (_) => _DishSheet(item: item, canOrder: open, closedReason: item.available ? 'The restaurant is closed right now.' : 'Sold out for now.'),
    );
    if (result != null && mounted) _add(item, quantity: result.$1, choiceIds: result.$2);
  }

  @override
  Widget build(BuildContext context) {
    final restaurant = _restaurant;
    final cart = context.watch<Cart>();
    final query = _search.trim().toLowerCase();
    final shown = query.isEmpty
        ? _items
        : _items.where((i) =>
            i.name.toLowerCase().contains(query) ||
            (i.description ?? '').toLowerCase().contains(query) ||
            (i.section ?? '').toLowerCase().contains(query)).toList();
    final sections = bySection(shown, restaurant?.menuSections ?? []);
    final image = ApiConfig.assetUrl(restaurant?.logoUrl ?? _items.where((i) => i.imageUrl != null).firstOrNull?.imageUrl);

    return Scaffold(
      body: _loading && restaurant == null
          ? const Center(child: CircularProgressIndicator())
          : _error != null && restaurant == null
              ? SafeArea(child: ErrorRetry(error: _error!, onRetry: _load))
              : CustomScrollView(slivers: [
                  SliverAppBar(
                    expandedHeight: image == null ? null : 180,
                    pinned: true,
                    title: Text(restaurant!.name),
                    flexibleSpace: image == null
                        ? null
                        : FlexibleSpaceBar(background: Image.network(image, fit: BoxFit.cover, errorBuilder: (_, _, _) => const SizedBox())),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.all(16),
                    sliver: SliverList.list(children: [
                      Text(
                        [
                          if (restaurant.rating != null) '★ ${restaurant.rating!.toStringAsFixed(1)} (${restaurant.reviewCount})',
                          if (restaurant.categories.isNotEmpty) restaurant.categories.join(' · '),
                          restaurant.address,
                        ].join('  ·  '),
                        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        [
                          if (restaurant.opensAt != null && restaurant.closesAt != null)
                            'Open ${clock(restaurant.opensAt)} to ${clock(restaurant.closesAt)}',
                          _deliveryTerms(restaurant),
                        ].whereType<String>().join('  ·  '),
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      if (restaurant.description != null) ...[const SizedBox(height: 8), Text(restaurant.description!)],
                      if (restaurant.deals.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Wrap(spacing: 8, runSpacing: 6, children: [
                            for (final deal in restaurant.deals)
                              Chip(
                                avatar: const Icon(Icons.local_offer_outlined, size: 16, color: Brand.orangeDark),
                                label: Text(deal, style: const TextStyle(fontWeight: FontWeight.w800, color: Brand.orangeDark)),
                              ),
                          ]),
                        ),
                      if (!restaurant.isOpen)
                        Container(
                          margin: const EdgeInsets.only(top: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(color: const Color(0x1ADC2626), borderRadius: BorderRadius.circular(12)),
                          child: Text(
                            'Closed right now${restaurant.opensAt != null ? ' · opens at ${clock(restaurant.opensAt)}' : ''}. You can look at the menu, but orders are paused.',
                            style: const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w700),
                          ),
                        ),
                      if (_items.length > 6)
                        Padding(
                          padding: const EdgeInsets.only(top: 14),
                          child: TextField(
                            onChanged: (v) => setState(() => _search = v),
                            textInputAction: TextInputAction.search,
                            decoration: const InputDecoration(hintText: 'Search the menu', prefixIcon: Icon(Icons.search)),
                          ),
                        ),
                      if (_items.isNotEmpty && shown.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 24),
                          child: Text('No dishes match your search.', textAlign: TextAlign.center,
                              style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        ),
                      if (_items.isEmpty)
                        Padding(
                          padding: const EdgeInsets.only(top: 40),
                          child: Text('This restaurant has not added its menu yet.', textAlign: TextAlign.center, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                        ),
                    ]),
                  ),
                  for (final section in sections) ...[
                    if (section.key.isNotEmpty)
                      SliverPadding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                        sliver: SliverToBoxAdapter(
                          child: Text(section.key, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w900)),
                        ),
                      ),
                    SliverPadding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      sliver: SliverList.separated(
                        itemCount: section.value.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 10),
                        itemBuilder: (context, i) {
                          final item = section.value[i];
                          return _DishTile(
                            item: item,
                            inCart: cart.restaurantId == restaurant.id ? cart.quantityOf(item.id) : 0,
                            onTap: () => _open(item),
                            onQuickAdd: item.hasChoices || !item.available || !restaurant.isOpen ? null : () => _add(item),
                          );
                        },
                      ),
                    ),
                  ],
                  const SliverToBoxAdapter(child: SizedBox(height: 100)),
                ]),
      floatingActionButton: cart.isEmpty || cart.restaurantId != widget.restaurantId
          ? null
          : FloatingActionButton.extended(
              backgroundColor: Brand.orangeDark,
              foregroundColor: Colors.white,
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.shopping_bag_outlined),
              label: Text('${cart.count} in basket · ${rand(cart.subtotal)}'),
            ),
    );
  }
}

/// "Free delivery", "Delivery R15,00", "Delivery from R10,00 · free over R200,00"
String? _deliveryTerms(Restaurant r) {
  final fee = r.deliveryFeeFrom;
  if (fee == null) return null;
  if (fee == 0) return 'Free delivery';
  final base = '${r.deliveryPerKm ? 'Delivery from' : 'Delivery'} ${rand(fee)}';
  return r.freeDeliveryOver == null ? base : '$base · free over ${rand(r.freeDeliveryOver!)}';
}

class _DishTile extends StatelessWidget {
  const _DishTile({required this.item, required this.inCart, required this.onTap, this.onQuickAdd});
  final MenuItem item;
  final int inCart;
  final VoidCallback onTap;
  final VoidCallback? onQuickAdd;

  @override
  Widget build(BuildContext context) {
    final image = ApiConfig.assetUrl(item.imageUrl);
    final extrasCost = item.options.any((g) => g.choices.any((c) => c.price > 0));
    return Opacity(
      opacity: item.available ? 1 : 0.55,
      child: Card(
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(item.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
                  const SizedBox(height: 4),
                  Text('${extrasCost ? 'From ' : ''}${rand(item.price)}', style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (item.description != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(item.description!, maxLines: 2, overflow: TextOverflow.ellipsis, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
                    ),
                  if (item.hasChoices)
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('Choose ${item.options.map((g) => g.name.toLowerCase()).join(', ')}',
                          style: const TextStyle(color: Brand.orangeDark, fontSize: 12, fontWeight: FontWeight.w700)),
                    ),
                  if (!item.available)
                    const Padding(
                      padding: EdgeInsets.only(top: 4),
                      child: Text('SOLD OUT', style: TextStyle(color: Color(0xFFDC2626), fontSize: 11, fontWeight: FontWeight.w900, letterSpacing: 1)),
                    ),
                ]),
              ),
              const SizedBox(width: 12),
              Stack(clipBehavior: Clip.none, children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: SizedBox(
                    width: 88,
                    height: 88,
                    child: image == null
                        ? Container(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: Icon(Icons.fastfood_outlined, color: Colors.grey.shade400))
                        : Image.network(image, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: Theme.of(context).colorScheme.surfaceContainerHighest)),
                  ),
                ),
                Positioned(
                  right: -6,
                  bottom: -6,
                  child: Material(
                    color: Brand.orangeDark,
                    shape: const CircleBorder(),
                    elevation: 2,
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: onQuickAdd ?? onTap,
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: inCart > 0
                            ? Text('$inCart', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900))
                            : const Icon(Icons.add, color: Colors.white, size: 20),
                      ),
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
  }
}

/// Choices and quantity for one dish. Returns (quantity, picked choice ids).
class _DishSheet extends StatefulWidget {
  const _DishSheet({required this.item, required this.canOrder, required this.closedReason});
  final MenuItem item;
  final bool canOrder;
  final String closedReason;

  @override
  State<_DishSheet> createState() => _DishSheetState();
}

class _DishSheetState extends State<_DishSheet> {
  final Set<String> _picked = {};
  int _quantity = 1;

  void _toggle(OptionGroup group, OptionChoice choice) {
    setState(() {
      final mine = group.choices.where((c) => _picked.contains(c.id)).map((c) => c.id).toList();
      if (group.single) {
        _picked
          ..removeAll(mine)
          ..add(choice.id);
      } else if (_picked.contains(choice.id)) {
        _picked.remove(choice.id);
      } else if (mine.length < group.maxSelect) {
        _picked.add(choice.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final missing = item.missing(_picked);
    final each = item.priceWith(_picked);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: item.hasChoices ? 0.85 : 0.5,
      maxChildSize: 0.95,
      builder: (context, scroll) => Column(children: [
        Expanded(
          child: ListView(controller: scroll, padding: const EdgeInsets.fromLTRB(20, 0, 20, 20), children: [
            Text(item.name, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
            const SizedBox(height: 4),
            Text(rand(item.price), style: const TextStyle(fontSize: 17, color: Brand.orangeDark, fontWeight: FontWeight.w800)),
            if (item.description != null) ...[const SizedBox(height: 10), Text(item.description!, style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant))],
            if (widget.canOrder)
              for (final group in item.options) ...[
                const SizedBox(height: 20),
                Row(children: [
                  Expanded(child: Text(group.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800))),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: missing.contains(group) ? const Color(0x1AEA580C) : Colors.grey.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text('${missing.contains(group) ? 'Required · ' : ''}${group.rule}',
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: missing.contains(group) ? Brand.orangeDark : Theme.of(context).colorScheme.onSurfaceVariant)),
                  ),
                ]),
                const SizedBox(height: 6),
                for (final choice in group.choices)
                  _ChoiceRow(
                    choice: choice,
                    single: group.single,
                    selected: _picked.contains(choice.id),
                    enabled: choice.available &&
                        (group.single || _picked.contains(choice.id) || group.choices.where((c) => _picked.contains(c.id)).length < group.maxSelect),
                    onTap: () => _toggle(group, choice),
                  ),
              ],
          ]),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: widget.canOrder
                ? Row(children: [
                    IconButton.outlined(
                      tooltip: 'One less',
                      onPressed: _quantity > 1 ? () => setState(() => _quantity--) : null,
                      icon: const Icon(Icons.remove),
                    ),
                    SizedBox(width: 36, child: Text('$_quantity', textAlign: TextAlign.center, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900))),
                    IconButton.outlined(
                      tooltip: 'One more',
                      onPressed: _quantity < Cart.maxQuantity ? () => setState(() => _quantity++) : null,
                      icon: const Icon(Icons.add),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: missing.isEmpty ? () => Navigator.pop(context, (_quantity, _picked.toList())) : null,
                        child: Text(missing.isEmpty ? 'Add $_quantity · ${rand(each * _quantity)}' : 'Choose ${missing.first.name.toLowerCase()}'),
                      ),
                    ),
                  ])
                : Text(widget.closedReason, textAlign: TextAlign.center, style: const TextStyle(color: Color(0xFFDC2626), fontWeight: FontWeight.w700)),
          ),
        ),
      ]),
    );
  }
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({required this.choice, required this.single, required this.selected, required this.enabled, required this.onTap});
  final OptionChoice choice;
  final bool single;
  final bool selected;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: selected ? const Color(0x14EA580C) : Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: selected ? Brand.orange : Colors.grey.withValues(alpha: 0.3)),
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: enabled ? onTap : null,
          child: Opacity(
            opacity: enabled ? 1 : 0.45,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: Row(children: [
                Icon(
                  single
                      ? (selected ? Icons.radio_button_checked : Icons.radio_button_off)
                      : (selected ? Icons.check_box : Icons.check_box_outline_blank),
                  color: selected ? Brand.orangeDark : Colors.grey,
                ),
                const SizedBox(width: 12),
                Expanded(child: Text('${choice.name}${choice.available ? '' : ' (sold out)'}')),
                if (choice.price > 0) Text('+${rand(choice.price)}', style: const TextStyle(fontWeight: FontWeight.w700)),
              ]),
            ),
          ),
        ),
      ),
    );
  }
}
