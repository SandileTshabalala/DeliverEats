import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

void main() {
  test('error reports leave no personal details on the way out', () {
    final event = SentryEvent(
      message: SentryMessage('Order for thandi@example.com / 0721234567 failed'),
      user: SentryUser(id: 'user-1', email: 'thandi@example.com', ipAddress: '1.2.3.4'),
      request: SentryRequest(url: 'https://x/api', data: {'password': 'hunter22'}),
      exceptions: [SentryException(type: 'ApiException', value: 'call +27721234567')],
      breadcrumbs: [Breadcrumb(message: 'sent to sipho@example.com', data: {'token': 'abc', 'status': 200})],
    );
    final clean = Monitoring.clean(event);
    expect(clean.request, isNull);
    expect(clean.user?.id, 'user-1');
    expect(clean.user?.email, isNull);
    expect(clean.user?.ipAddress, isNull);
    expect(clean.message?.formatted, 'Order for [email] / [phone] failed');
    expect(clean.exceptions!.single.value, 'call [phone]');
    expect(clean.breadcrumbs!.single.message, 'sent to [email]');
    expect(clean.breadcrumbs!.single.data, {'token': '[removed]', 'status': 200});
  });

  test('reports are off unless the app was built with a SENTRY_DSN', () {
    expect(Monitoring.enabled, isFalse);
  });

  test('opening times read like the website', () {
    expect(clock('22:00'), '10:00 PM');
    expect(clock('08:30'), '8:30 AM');
    expect(clock('00:15'), '12:15 AM');
    expect(clock('12:00'), '12:00 PM');
    expect(clock(null), '');
  });

  testWidgets('the connection banner shows while Deliver Eats cannot be reached', (tester) async {
    final api = ApiClient.instance;
    await tester.pumpWidget(const MaterialApp(home: ConnectionBanner(child: Scaffold(body: Text('page')))));
    expect(find.textContaining('No connection'), findsNothing);

    api.reachable.value = false;
    await tester.pumpAndSettle();
    expect(find.textContaining('No connection to Deliver Eats'), findsOneWidget);
    expect(find.text('page'), findsOneWidget);  // the screen stays usable underneath

    api.reachable.value = true;
    await tester.pumpAndSettle();
    expect(find.textContaining('No connection'), findsNothing);
  });
}
