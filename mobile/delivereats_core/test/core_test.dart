import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter_test/flutter_test.dart';

MenuItem kota() => MenuItem.fromJson({
      'id': 'kota',
      'name': 'Kota',
      'price': '45.00',
      'section': 'Kotas',
      'is_available': true,
      'options': [
        {
          'id': 'g1', 'name': 'Spice level', 'min_select': 1, 'max_select': 1,
          'choices': [
            {'id': 'mild', 'name': 'Mild', 'price': '0.00'},
            {'id': 'hot', 'name': 'Hot', 'price': '0.00'},
          ],
        },
        {
          'id': 'g2', 'name': 'Extras', 'min_select': 0, 'max_select': 3,
          'choices': [
            {'id': 'chips', 'name': 'Extra chips', 'price': '10.00'},
            {'id': 'cheese', 'name': 'Cheese', 'price': 6.5},
            {'id': 'russian', 'name': 'Russian', 'price': '12.00', 'available': false},
          ],
        },
      ],
    });

void main() {
  test('money is shown the South African way', () {
    expect(rand(122), 'R 122,00');
    expect(rand(1234.5), 'R 1 234,50');
  });

  test('phone numbers are spaced for reading', () {
    expect(formatPhone('0721234567'), '072 123 4567');
    expect(formatPhone('+27721234567'), '+27 72 123 4567');
    expect(formatPhone('12345'), '12345');
  });

  test('server times without a zone are read as UTC', () {
    final order = Order.fromJson({'id': 'abcdef1234', 'status': 'pending', 'total_amount': '10', 'created_at': '2026-11-14T13:16:25', 'items': []});
    expect(order.createdAt.toUtc(), DateTime.utc(2026, 11, 14, 13, 16, 25));
    expect(order.ref, '#ABCDEF12');
  });

  test('extras are priced and required choices are known', () {
    final item = kota();
    expect(item.hasChoices, isTrue);
    expect(item.priceWith(['hot', 'chips', 'cheese']), 61.5);
    expect(item.missing([]).map((g) => g.name), ['Spice level']);
    expect(item.missing(['hot']), isEmpty);
    expect(item.picksFor(['hot', 'chips']).map((p) => '${p.group}: ${p.name}'), ['Spice level: Hot', 'Extras: Extra chips']);
    expect(item.options[1].choices.last.available, isFalse);
    expect(item.options[0].rule, 'Choose 1');
    expect(item.options[1].rule, 'Choose up to 3 (optional)');
  });

  test('menu sections follow the restaurant order; dishes without one come first', () {
    MenuItem dish(String name, String? section) => MenuItem.fromJson({'id': name, 'name': name, 'price': 1, 'section': section});
    final grouped = bySection([dish('Coke', 'Drinks'), dish('Kota', 'Kotas'), dish('Special', null), dish('Chips', 'sides')], ['Kotas', 'Sides', 'Drinks']);
    expect(grouped.map((e) => e.key), ['', 'Kotas', 'sides', 'Drinks']);
  });

  test('order lines keep their picks', () {
    final order = Order.fromJson({
      'id': 'x1234567',
      'status': 'picked_up',
      'total_amount': '122.00',
      'created_at': '2026-11-14T13:16:25Z',
      'delivery_lat': -25.47,
      'delivery_lng': 30.97,
      'restaurant': {'name': 'L\'vovo', 'address': '1 Rd', 'contact_phone': '0123456789'},
      'items': [
        {'menu_item_id': 'kota', 'name': 'Kota', 'quantity': 2, 'price': '61.00',
         'options': [{'group': 'Spice level', 'name': 'Hot', 'price': '0.00'}]},
      ],
    });
    expect(order.itemCount, 2);
    expect(order.lines.single.picks, 'Hot');
    expect(order.hasDestination, isTrue);
    expect(order.restaurantPhone, '0123456789');
  });

  test('status labels read like people talk', () {
    expect(statusLook('picked_up').label, 'On the way');
    expect(statusLook('waiting_for_driver').label, 'Waiting for driver');
  });
}
