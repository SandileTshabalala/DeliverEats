// What the server sends, as Dart objects. Money arrives as text ("45.00") or a
// number depending on the endpoint, so every amount goes through `_money`.

double _money(dynamic value) => value == null ? 0 : double.tryParse(value.toString()) ?? 0;
double? _maybeDouble(dynamic value) => value == null ? null : double.tryParse(value.toString());
String? _str(dynamic value) => value?.toString();
DateTime _time(dynamic value) {
  // The server stores UTC and sends it WITHOUT a zone ("2026-11-14T13:16:25"):
  // read it as UTC, then show it in the phone's local time.
  final text = value?.toString() ?? '';
  final hasZone = RegExp(r'([zZ]|[+-]\d{2}:?\d{2})$').hasMatch(text);
  return (DateTime.tryParse(text.contains('T') && !hasZone ? '${text}Z' : text) ?? DateTime.now()).toLocal();
}

class AppUser {
  AppUser({required this.id, required this.email, required this.role, this.name, this.surName, this.phone, this.addresses = const []});

  final String id;
  final String email;
  final String role;
  final String? name;
  final String? surName;
  final String? phone;
  final List<Address> addresses;

  String get fullName => [name, surName].whereType<String>().where((s) => s.isNotEmpty).join(' ');

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'].toString(),
        email: json['email'] as String? ?? '',
        role: (json['role'] ?? 'customer').toString().split('.').last.toLowerCase(),
        name: _str(json['name']),
        surName: _str(json['sur_name']),
        phone: _str(json['contact_number']),
        addresses: [for (final a in (json['addresses'] as List? ?? [])) Address.fromJson(a as Map<String, dynamic>)],
      );
}

class Address {
  Address({required this.id, required this.lat, required this.lng, required this.text, this.instructions, this.isDefault = false});

  final String id;
  final double lat;
  final double lng;
  final String text;
  final String? instructions;
  final bool isDefault;

  factory Address.fromJson(Map<String, dynamic> json) => Address(
        id: json['id'].toString(),
        lat: _money(json['latitude']),
        lng: _money(json['longitude']),
        text: json['formatted_address'] as String? ?? 'Pinned location',
        instructions: _str(json['instructions']),
        isDefault: json['is_default'] == true,
      );
}

class Person {
  Person({this.name, this.phone, this.vehicle});
  final String? name;
  final String? phone;
  final String? vehicle;

  static Person? fromJson(dynamic json) {
    if (json is! Map) return null;
    final name = [json['name'], json['sur_name']].whereType<String>().where((s) => s.isNotEmpty).join(' ');
    return Person(name: name.isEmpty ? null : name, phone: _str(json['contact_number']), vehicle: _str(json['vehicle_type']));
  }
}

/// A pick on an order line ("Spice level: Hot")
class PickedOption {
  PickedOption({required this.group, required this.name, required this.price});
  final String group;
  final String name;
  final double price;

  factory PickedOption.fromJson(Map<String, dynamic> json) =>
      PickedOption(group: json['group'] as String? ?? '', name: json['name'] as String? ?? '', price: _money(json['price']));

  Map<String, dynamic> toJson() => {'group': group, 'name': name, 'price': price.toStringAsFixed(2)};
}

class OrderLine {
  OrderLine({required this.menuItemId, required this.name, required this.quantity, required this.price, this.options = const []});
  final String menuItemId;
  final String name;
  final int quantity;
  /// price of one, extras included
  final double price;
  final List<PickedOption> options;

  String get picks => options.map((o) => o.name).join(', ');

  factory OrderLine.fromJson(Map<String, dynamic> json) => OrderLine(
        menuItemId: json['menu_item_id']?.toString() ?? '',
        name: json['name'] as String? ?? 'Item',
        quantity: (json['quantity'] as num?)?.toInt() ?? 1,
        price: _money(json['price']),
        options: [for (final o in (json['options'] as List? ?? [])) PickedOption.fromJson(o as Map<String, dynamic>)],
      );
}

class Order {
  Order({
    required this.id,
    required this.status,
    required this.total,
    required this.createdAt,
    required this.lines,
    this.restaurantId,
    this.restaurantName,
    this.restaurantAddress,
    this.restaurantPhone,
    this.deliveryFee = 0,
    this.deliveryAddress,
    this.deliveryLat,
    this.deliveryLng,
    this.customer,
    this.driver,
    this.paymentStatus = 'unpaid',
    this.paymentMethod,
    this.refundDue = false,
    this.myRating,
    this.discount = 0,
    this.promotionTitle,
  });

  final String id;
  final String status;
  final double total;
  final DateTime createdAt;
  final List<OrderLine> lines;
  final String? restaurantId;
  final String? restaurantName;
  final String? restaurantAddress;
  final String? restaurantPhone;
  final double deliveryFee;
  final String? deliveryAddress;
  final double? deliveryLat;
  final double? deliveryLng;
  final Person? customer;
  final Person? driver;
  final String paymentStatus;
  final String? paymentMethod;
  final bool refundDue;
  final int? myRating;
  /// the restaurant's deal used on this order
  final double discount;
  final String? promotionTitle;

  String get ref => '#${id.substring(0, id.length < 8 ? id.length : 8).toUpperCase()}';
  int get itemCount => lines.fold(0, (sum, line) => sum + line.quantity);
  bool get finished => status == 'delivered' || status == 'cancelled';
  bool get hasDestination => deliveryLat != null && deliveryLng != null;

  factory Order.fromJson(Map<String, dynamic> json) {
    final restaurant = json['restaurant'] is Map ? json['restaurant'] as Map : const {};
    return Order(
      id: json['id'].toString(),
      status: json['status']?.toString() ?? 'pending',
      total: _money(json['total_amount'] ?? json['total']),
      createdAt: _time(json['created_at']),
      lines: [for (final l in (json['items'] as List? ?? [])) OrderLine.fromJson(l as Map<String, dynamic>)],
      restaurantId: _str(json['restaurant_id']),
      restaurantName: _str(json['restaurant_name'] ?? restaurant['name']),
      restaurantAddress: _str(restaurant['address']),
      restaurantPhone: _str(restaurant['contact_phone']),
      deliveryFee: _money(json['delivery_fee']),
      deliveryAddress: _str(json['delivery_address']),
      deliveryLat: _maybeDouble(json['delivery_lat']),
      deliveryLng: _maybeDouble(json['delivery_lng']),
      customer: Person.fromJson(json['customer']),
      driver: Person.fromJson(json['driver']),
      paymentStatus: json['payment_status']?.toString() ?? 'unpaid',
      paymentMethod: _str(json['payment_method']),
      refundDue: json['refund_due'] == true,
      myRating: (json['my_rating'] as num?)?.toInt(),
      discount: _money(json['discount_amount']),
      promotionTitle: _str(json['promotion_title']),
    );
  }
}

// ------------------------------------------------------------------ menu
class OptionChoice {
  OptionChoice({required this.id, required this.name, required this.price, this.available = true});
  final String id;
  final String name;
  final double price;
  final bool available;

  factory OptionChoice.fromJson(Map<String, dynamic> json) => OptionChoice(
        id: json['id'].toString(),
        name: json['name'] as String? ?? '',
        price: _money(json['price']),
        available: json['available'] != false,
      );
}

class OptionGroup {
  OptionGroup({required this.id, required this.name, required this.minSelect, required this.maxSelect, required this.choices});
  final String id;
  final String name;
  final int minSelect;
  final int maxSelect;
  final List<OptionChoice> choices;

  bool get single => maxSelect == 1;
  bool get required => minSelect > 0;

  /// "Choose 1", "Choose up to 3 (optional)"
  String get rule {
    if (required) return maxSelect == 1 ? 'Choose 1' : 'Choose $minSelect–$maxSelect';
    return maxSelect == 1 ? 'Choose 1 (optional)' : 'Choose up to $maxSelect (optional)';
  }

  factory OptionGroup.fromJson(Map<String, dynamic> json) => OptionGroup(
        id: json['id'].toString(),
        name: json['name'] as String? ?? '',
        minSelect: (json['min_select'] as num?)?.toInt() ?? 0,
        maxSelect: (json['max_select'] as num?)?.toInt() ?? 1,
        choices: [for (final c in (json['choices'] as List? ?? [])) OptionChoice.fromJson(c as Map<String, dynamic>)],
      );
}

class MenuItem {
  MenuItem({
    required this.id,
    required this.name,
    required this.price,
    this.description,
    this.imageUrl,
    this.section,
    this.available = true,
    this.options = const [],
  });

  final String id;
  final String name;
  final double price;
  final String? description;
  final String? imageUrl;
  final String? section;
  final bool available;
  final List<OptionGroup> options;

  bool get hasChoices => options.isNotEmpty;

  /// Dish price plus the extras picked (ids of choices)
  double priceWith(Iterable<String> picked) {
    var total = price;
    for (final group in options) {
      for (final choice in group.choices) {
        if (picked.contains(choice.id)) total += choice.price;
      }
    }
    return double.parse(total.toStringAsFixed(2));
  }

  List<PickedOption> picksFor(Iterable<String> picked) => [
        for (final group in options)
          for (final choice in group.choices)
            if (picked.contains(choice.id)) PickedOption(group: group.name, name: choice.name, price: choice.price),
      ];

  /// Groups where the customer still has to choose
  List<OptionGroup> missing(Iterable<String> picked) => [
        for (final group in options)
          if (group.choices.where((c) => picked.contains(c.id)).length < group.minSelect) group,
      ];

  factory MenuItem.fromJson(Map<String, dynamic> json) => MenuItem(
        id: json['id'].toString(),
        name: json['name'] as String? ?? '',
        price: _money(json['price']),
        description: _str(json['description']),
        imageUrl: _str(json['image_url']),
        section: _str(json['section']),
        available: json['is_available'] != false,
        options: [for (final g in (json['options'] as List? ?? [])) OptionGroup.fromJson(g as Map<String, dynamic>)],
      );
}

class Restaurant {
  Restaurant({
    required this.id,
    required this.name,
    required this.address,
    this.description,
    this.logoUrl,
    this.categories = const [],
    this.isOpen = true,
    this.opensAt,
    this.closesAt,
    this.rating,
    this.reviewCount = 0,
    this.deliveryFeeFrom,
    this.deliveryPerKm = false,
    this.freeDeliveryOver,
    this.menuSections = const [],
    this.deals = const [],
  });

  final String id;
  final String name;
  final String address;
  final String? description;
  final String? logoUrl;
  final List<String> categories;
  final bool isOpen;
  final String? opensAt;
  final String? closesAt;
  final double? rating;
  final int reviewCount;
  final double? deliveryFeeFrom;
  final bool deliveryPerKm;
  final double? freeDeliveryOver;
  final List<String> menuSections;
  /// running automatic deals, e.g. "10% off" (codes are never listed)
  final List<String> deals;

  factory Restaurant.fromJson(Map<String, dynamic> json) => Restaurant(
        id: json['id'].toString(),
        name: json['name'] as String? ?? '',
        address: json['address'] as String? ?? '',
        description: _str(json['description']),
        logoUrl: _str(json['logo_img_url']),
        categories: [for (final c in (json['categories'] as List? ?? [])) c.toString()],
        isOpen: json['is_open'] != false,
        opensAt: _str(json['opens_at']),
        closesAt: _str(json['closes_at']),
        rating: _maybeDouble(json['rating']),
        reviewCount: (json['review_count'] as num?)?.toInt() ?? 0,
        deliveryFeeFrom: _maybeDouble(json['delivery_fee_from']),
        deliveryPerKm: json['delivery_per_km'] == true,
        freeDeliveryOver: _maybeDouble(json['free_delivery_over']),
        menuSections: [for (final s in (json['menu_sections'] as List? ?? [])) s.toString()],
        deals: [for (final d in (json['deals'] as List? ?? [])) if (d is Map) (d['summary'] ?? d['title']).toString()],
      );
}

class Category {
  Category({required this.id, required this.name, this.imageUrl});
  final String id;
  final String name;
  final String? imageUrl;

  factory Category.fromJson(Map<String, dynamic> json) =>
      Category(id: json['id'].toString(), name: json['name'] as String? ?? '', imageUrl: _str(json['image_url']));
}

/// Dishes grouped by section, in the restaurant's order. Dishes with no section come first.
List<MapEntry<String, List<MenuItem>>> bySection(List<MenuItem> items, List<String> order) {
  final groups = <String, List<MenuItem>>{};
  for (final item in items) {
    final name = (item.section ?? '').trim();
    final key = groups.keys.firstWhere((k) => k.toLowerCase() == name.toLowerCase(), orElse: () => name);
    groups.putIfAbsent(key, () => []).add(item);
  }
  int rank(String name) {
    if (name.isEmpty) return -1;
    final index = order.indexWhere((o) => o.toLowerCase() == name.toLowerCase());
    return index == -1 ? order.length : index;
  }

  final entries = groups.entries.toList()
    ..sort((a, b) {
      final byRank = rank(a.key).compareTo(rank(b.key));
      return byRank != 0 ? byRank : a.key.compareTo(b.key);
    });
  return entries;
}
