import 'dart:convert';

import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// One line in the basket: a dish and the choices picked for it.
/// "Kota, hot" and "Kota, mild" are two lines.
class CartLine {
  CartLine({
    required this.itemId,
    required this.name,
    required this.unitPrice,
    required this.quantity,
    this.choiceIds = const [],
    this.picks = const [],
    this.imageUrl,
  });

  final String itemId;
  final String name;
  /// price of one, extras included (the server checks it again when ordering)
  final double unitPrice;
  int quantity;
  final List<String> choiceIds;
  final List<PickedOption> picks;
  final String? imageUrl;

  String get key => choiceIds.isEmpty ? itemId : '$itemId|${([...choiceIds]..sort()).join(',')}';
  double get total => unitPrice * quantity;
  String get picksText => picks.map((p) => p.name).join(', ');

  Map<String, dynamic> toJson() => {
        'item_id': itemId,
        'name': name,
        'unit_price': unitPrice,
        'quantity': quantity,
        'choice_ids': choiceIds,
        'picks': [for (final p in picks) p.toJson()],
        'image_url': imageUrl,
      };

  factory CartLine.fromJson(Map<String, dynamic> json) => CartLine(
        itemId: json['item_id'] as String,
        name: json['name'] as String,
        unitPrice: (json['unit_price'] as num).toDouble(),
        quantity: (json['quantity'] as num).toInt(),
        choiceIds: [for (final c in json['choice_ids'] as List? ?? []) c.toString()],
        picks: [for (final p in json['picks'] as List? ?? []) PickedOption.fromJson(p as Map<String, dynamic>)],
        imageUrl: json['image_url'] as String?,
      );
}

/// The basket. One order goes to ONE restaurant, so adding from another
/// restaurant starts a new basket. Kept on the phone between app starts.
class Cart extends ChangeNotifier {
  static const _storageKey = 'delivereats_cart';
  static const maxQuantity = 50;

  String? restaurantId;
  String? restaurantName;
  final List<CartLine> lines = [];

  int get count => lines.fold(0, (sum, line) => sum + line.quantity);
  double get subtotal => double.parse(lines.fold<double>(0, (sum, line) => sum + line.total).toStringAsFixed(2));
  bool get isEmpty => lines.isEmpty;

  int quantityOf(String itemId) => lines.where((l) => l.itemId == itemId).fold(0, (sum, l) => sum + l.quantity);

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storageKey);
      if (raw == null) return;
      final json = jsonDecode(raw) as Map<String, dynamic>;
      restaurantId = json['restaurant_id'] as String?;
      restaurantName = json['restaurant_name'] as String?;
      lines
        ..clear()
        ..addAll([for (final l in json['lines'] as List? ?? []) CartLine.fromJson(l as Map<String, dynamic>)]);
      notifyListeners();
    } catch (_) {
      // a damaged saved basket is simply forgotten
    }
  }

  /// Returns true when this started a new basket (it was from another restaurant).
  bool add(Restaurant restaurant, MenuItem item, {List<String> choiceIds = const [], int quantity = 1}) {
    var switched = false;
    if (restaurantId != null && restaurantId != restaurant.id && lines.isNotEmpty) {
      lines.clear();
      switched = true;
    }
    restaurantId = restaurant.id;
    restaurantName = restaurant.name;
    final line = CartLine(
      itemId: item.id,
      name: item.name,
      unitPrice: item.priceWith(choiceIds),
      quantity: quantity,
      choiceIds: List.of(choiceIds),
      picks: item.picksFor(choiceIds),
      imageUrl: item.imageUrl,
    );
    final existing = lines.where((l) => l.key == line.key).firstOrNull;
    if (existing != null) {
      existing.quantity = (existing.quantity + quantity).clamp(1, maxQuantity);
    } else {
      lines.add(line);
    }
    _changed();
    return switched;
  }

  void change(CartLine line, int delta) {
    line.quantity = (line.quantity + delta).clamp(0, maxQuantity);
    if (line.quantity == 0) lines.remove(line);
    _changed();
  }

  void remove(CartLine line) {
    lines.remove(line);
    _changed();
  }

  void clear() {
    lines.clear();
    restaurantId = null;
    restaurantName = null;
    _changed();
  }

  /// What the server needs: dish ids, quantities and picked choice ids (it sets every price).
  List<Map<String, dynamic>> toOrderItems() => [
        for (final line in lines) {'menu_item_id': line.itemId, 'quantity': line.quantity, 'options': line.choiceIds},
      ];

  void _changed() {
    if (lines.isEmpty) {
      restaurantId = null;
      restaurantName = null;
    }
    notifyListeners();
    SharedPreferences.getInstance().then((prefs) => prefs.setString(
          _storageKey,
          jsonEncode({'restaurant_id': restaurantId, 'restaurant_name': restaurantName, 'lines': [for (final l in lines) l.toJson()]}),
        ));
  }
}
