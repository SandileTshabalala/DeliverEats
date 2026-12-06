import 'package:delivereats_core/delivereats_core.dart';
import 'package:delivereats_customer/cart.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

Restaurant shop(String id) => Restaurant.fromJson({'id': id, 'name': 'Shop $id', 'address': '1 Rd'});

MenuItem kota() => MenuItem.fromJson({
      'id': 'kota',
      'name': 'Kota',
      'price': '45.00',
      'options': [
        {
          'id': 'g1', 'name': 'Spice level', 'min_select': 1, 'max_select': 1,
          'choices': [
            {'id': 'mild', 'name': 'Mild', 'price': '0'},
            {'id': 'hot', 'name': 'Hot', 'price': '0'},
          ],
        },
        {
          'id': 'g2', 'name': 'Extras', 'min_select': 0, 'max_select': 2,
          'choices': [{'id': 'chips', 'name': 'Extra chips', 'price': '10'}],
        },
      ],
    });

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('the same dish with different choices is two lines; the same choices add up', () {
    final cart = Cart();
    cart.add(shop('a'), kota(), choiceIds: ['hot', 'chips'], quantity: 2);
    cart.add(shop('a'), kota(), choiceIds: ['chips', 'hot']);
    cart.add(shop('a'), kota(), choiceIds: ['mild']);

    expect(cart.lines.length, 2);
    expect(cart.lines.first.quantity, 3);
    expect(cart.lines.first.unitPrice, 55);
    expect(cart.lines.first.picksText, 'Hot, Extra chips');
    expect(cart.count, 4);
    expect(cart.subtotal, 210); // 3 x 55 + 45
    expect(cart.quantityOf('kota'), 4);
  });

  test('the server gets ids and choices only, never prices', () {
    final cart = Cart()..add(shop('a'), kota(), choiceIds: ['hot']);
    expect(cart.toOrderItems(), [
      {'menu_item_id': 'kota', 'quantity': 1, 'options': ['hot']},
    ]);
  });

  test('another restaurant starts a new basket', () {
    final cart = Cart()..add(shop('a'), kota(), choiceIds: ['hot']);
    final switched = cart.add(shop('b'), kota(), choiceIds: ['mild']);
    expect(switched, isTrue);
    expect(cart.restaurantId, 'b');
    expect(cart.lines.single.picksText, 'Mild');
  });

  test('down to zero removes the line; an empty basket belongs to no restaurant', () {
    final cart = Cart()..add(shop('a'), kota(), choiceIds: ['hot']);
    cart.change(cart.lines.single, -1);
    expect(cart.isEmpty, isTrue);
    expect(cart.restaurantId, isNull);
  });

  test('the basket survives closing the app', () async {
    Cart().add(shop('a'), kota(), choiceIds: ['hot', 'chips'], quantity: 2);
    await Future<void>.delayed(Duration.zero); // let it save
    final reopened = Cart();
    await reopened.load();
    expect(reopened.restaurantName, 'Shop a');
    expect(reopened.lines.single.quantity, 2);
    expect(reopened.lines.single.picksText, 'Hot, Extra chips');
  });
}
