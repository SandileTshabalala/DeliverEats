import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'restaurant_screen.dart';

/// Restaurants near you: search, food types, open now.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _api = ApiClient.instance;
  List<Restaurant> _restaurants = [];
  List<Category> _categories = [];
  String? _category;
  String _search = '';
  bool _openOnly = false;
  bool _loading = true;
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
      final results = await Future.wait([_api.get('/restaurant/'), _api.get('/categories')]);
      _restaurants = [for (final r in results[0] as List) Restaurant.fromJson(r as Map<String, dynamic>)];
      _categories = [for (final c in results[1] as List) Category.fromJson(c as Map<String, dynamic>)];
    } catch (e) {
      _error = e;
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = context.watch<AuthSession>().user;
    final query = _search.trim().toLowerCase();
    // only food types that some restaurant actually sells
    final sold = {for (final r in _restaurants) ...r.categories.map((c) => c.toLowerCase())};
    final categories = _categories.where((c) => sold.contains(c.name.toLowerCase())).toList();
    final shown = _restaurants.where((r) {
      if (_openOnly && !r.isOpen) return false;
      if (_category != null && !r.categories.any((c) => c.toLowerCase() == _category!.toLowerCase())) return false;
      if (query.isNotEmpty &&
          !r.name.toLowerCase().contains(query) &&
          !r.categories.any((c) => c.toLowerCase().contains(query)) &&
          !(r.description ?? '').toLowerCase().contains(query)) {
        return false;
      }
      return true;
    }).toList()
      ..sort((a, b) => (b.isOpen ? 1 : 0).compareTo(a.isOpen ? 1 : 0)); // open ones first

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _load,
        child: CustomScrollView(slivers: [
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
            sliver: SliverList.list(children: [
              const Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                BrandMark(size: 24),
                Spacer(),
                ThemeToggleButton(),
                NotificationBell(),
              ]),
              const SizedBox(height: 10),
              Text('Hi ${user?.name ?? 'there'}, hungry?', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900)),
              const SizedBox(height: 14),
              TextField(
                onChanged: (v) => setState(() => _search = v),
                textInputAction: TextInputAction.search,
                decoration: const InputDecoration(hintText: 'Search restaurants or food', prefixIcon: Icon(Icons.search)),
              ),
              const SizedBox(height: 12),
            ]),
          ),
          if (categories.isNotEmpty)
            SliverToBoxAdapter(
              child: SizedBox(
                height: 104,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    for (final category in categories)
                      _CategoryTile(
                        category: category,
                        selected: _category == category.name,
                        onTap: () => setState(() => _category = _category == category.name ? null : category.name),
                      ),
                  ],
                ),
              ),
            ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
              child: Wrap(spacing: 8, children: [
                FilterChip(label: const Text('Open now'), selected: _openOnly, onSelected: (v) => setState(() => _openOnly = v)),
                if (_category != null)
                  InputChip(label: Text(_category!), onDeleted: () => setState(() => _category = null)),
              ]),
            ),
          ),
          if (_loading && _restaurants.isEmpty)
            const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
          else if (_error != null && _restaurants.isEmpty)
            SliverFillRemaining(child: ErrorRetry(error: _error!, onRetry: _load))
          else if (shown.isEmpty)
            SliverFillRemaining(
              hasScrollBody: false,
              child: Center(
                child: Text(_restaurants.isEmpty ? 'No restaurants yet near you.' : 'Nothing matches. Try another search.',
                    style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant)),
              ),
            )
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
              sliver: SliverList.separated(
                itemCount: shown.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (context, i) => _RestaurantCard(restaurant: shown[i]),
              ),
            ),
        ]),
      ),
    );
  }
}

class _RestaurantCard extends StatelessWidget {
  const _RestaurantCard({required this.restaurant});
  final Restaurant restaurant;

  @override
  Widget build(BuildContext context) {
    final image = ApiConfig.assetUrl(restaurant.logoUrl);
    final delivery = restaurant.freeDeliveryOver == 0 || restaurant.deliveryFeeFrom == 0
        ? 'Free delivery'
        : restaurant.deliveryFeeFrom == null
            ? null
            : '${restaurant.deliveryPerKm ? 'Delivery from' : 'Delivery'} ${rand(restaurant.deliveryFeeFrom!)}';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => RestaurantScreen(restaurantId: restaurant.id))),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          AspectRatio(
            aspectRatio: 16 / 7,
            child: Stack(fit: StackFit.expand, children: [
              image == null
                  ? Container(color: Theme.of(context).colorScheme.surfaceContainerHighest, child: const Icon(Icons.restaurant, size: 40, color: Colors.white))
                  : Image.network(image, fit: BoxFit.cover, errorBuilder: (_, _, _) => Container(color: Theme.of(context).colorScheme.surfaceContainerHighest)),
              if (restaurant.deals.isNotEmpty)
                Positioned(
                  left: 10,
                  bottom: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: Brand.orangeDark, borderRadius: BorderRadius.circular(20)),
                    child: Text(restaurant.deals.first, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w900, fontSize: 12)),
                  ),
                ),
              if (!restaurant.isOpen)
                Container(
                  color: Colors.black54,
                  alignment: Alignment.center,
                  child: Text(restaurant.opensAt != null ? 'Closed · opens ${clock(restaurant.opensAt)}' : 'Closed right now',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
                ),
            ]),
          ),
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(children: [
                Expanded(child: Text(restaurant.name, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800))),
                if (restaurant.rating != null) ...[
                  const Icon(Icons.star_rounded, color: Color(0xFFF59E0B), size: 18),
                  Text(' ${restaurant.rating!.toStringAsFixed(1)}', style: const TextStyle(fontWeight: FontWeight.w800)),
                ],
              ]),
              const SizedBox(height: 4),
              Text(
                [if (restaurant.categories.isNotEmpty) restaurant.categories.join(' · '), ?delivery].join('  ·  '),
                style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
              ),
            ]),
          ),
        ]),
      ),
    );
  }
}


/// A round food-type picture (the platform owner's picture, or an icon until there is one).
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({required this.category, required this.selected, required this.onTap});
  final Category category;
  final bool selected;
  final VoidCallback onTap;

  static IconData _icon(String name) {
    final n = name.toLowerCase();
    if (n.contains('chicken')) return Icons.set_meal_outlined;
    if (n.contains('burger') || n.contains('kota') || n.contains('fast')) return Icons.lunch_dining_outlined;
    if (n.contains('pizza')) return Icons.local_pizza_outlined;
    if (n.contains('drink')) return Icons.local_drink_outlined;
    if (n.contains('break')) return Icons.free_breakfast_outlined;
    if (n.contains('bak') || n.contains('sweet') || n.contains('dessert')) return Icons.cake_outlined;
    if (n.contains('spaza') || n.contains('grocer')) return Icons.storefront_outlined;
    if (n.contains('braai') || n.contains('grill') || n.contains('meat')) return Icons.outdoor_grill_outlined;
    return Icons.restaurant_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final image = ApiConfig.assetUrl(category.imageUrl);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: SizedBox(
          width: 76,
          child: Column(children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0x14EA580C),
                border: Border.all(color: selected ? Brand.orangeDark : Colors.transparent, width: 3),
              ),
              clipBehavior: Clip.antiAlias,
              child: image == null
                  ? Icon(_icon(category.name), color: Brand.orangeDark, size: 28)
                  : Image.network(image, fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => Icon(_icon(category.name), color: Brand.orangeDark, size: 28)),
            ),
            const SizedBox(height: 6),
            Text(category.name, maxLines: 1, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center,
                style: TextStyle(fontSize: 12, fontWeight: selected ? FontWeight.w900 : FontWeight.w600)),
          ]),
        ),
      ),
    );
  }
}
