import 'package:delivereats_core/delivereats_core.dart';
import 'package:delivereats_driver/driver_state.dart';
import 'package:delivereats_driver/location.dart';
import 'package:flutter_test/flutter_test.dart';

Order job(String id) => Order.fromJson({'id': id, 'status': 'ready', 'total_amount': '100', 'created_at': '2026-11-15T10:00:00', 'items': []});

void main() {
  test('only NEW jobs ring; a job that disappears without being delivered is reported cancelled', () {
    final rang = <String>[], cancelled = <String>[];
    final driver = DriverState(LocationSharer())
      ..onNewJob = ((j) => rang.add(j.id))
      ..onCancelledJob = ((j) => cancelled.add(j.id));

    driver.receiveJobs([job('a1234567')]);                       // what is there at sign-in: no ring
    expect(rang, isEmpty);

    driver.receiveJobs([job('a1234567'), job('b1234567')]);      // a new one
    expect(rang, ['b1234567']);

    driver.receiveJobs([job('a1234567'), job('b1234567')]);      // same list again: quiet
    expect(rang, ['b1234567']);

    driver.markFinished('a1234567');                             // delivered by this driver: not "cancelled"
    driver.receiveJobs([job('b1234567')]);
    expect(cancelled, isEmpty);

    driver.receiveJobs([]);                                      // b vanished without being delivered
    expect(cancelled, ['b1234567']);
  });
}
