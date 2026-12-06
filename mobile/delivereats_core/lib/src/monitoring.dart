import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:sentry_flutter/sentry_flutter.dart';

/// Crash and error reports to Sentry (https://sentry.io), the same as the server
/// and website. Off unless the app is built with
///   --dart-define=SENTRY_DSN=https://...@....ingest.sentry.io/...
///
/// Nothing personal is sent: no screenshots, no request contents, and emails /
/// phone numbers are blanked out. Only the account id, to find the order.
class Monitoring {
  static const dsn = String.fromEnvironment('SENTRY_DSN');
  static bool get enabled => dsn.isNotEmpty;

  static final _email = RegExp(r'[\w.+-]+@[\w-]+\.[\w.-]+');
  static final _phone = RegExp(r'(?<!\d)(?:\+27|0)\d{9}(?!\d)');
  static final _sensitive = RegExp(r'pass|token|secret|authorization|cookie|key|signature|email|phone|contact|name|address', caseSensitive: false);

  static String scrubText(String text) => text.replaceAll(_email, '[email]').replaceAll(_phone, '[phone]');

  static dynamic scrub(dynamic value) {
    if (value is String) return scrubText(value);
    if (value is List) return value.map(scrub).toList();
    if (value is Map) {
      return value.map((key, v) => MapEntry(key, _sensitive.hasMatch('$key') ? '[removed]' : scrub(v)));
    }
    return value;
  }

  /// Blank out anything personal before a report leaves the phone.
  static SentryEvent clean(SentryEvent event) {
    event.request = null;
    final id = event.user?.id;
    event.user = id == null ? null : SentryUser(id: id);
    final message = event.message;
    if (message != null) event.message = SentryMessage(scrubText(message.formatted));
    for (final exception in event.exceptions ?? <SentryException>[]) {
      final value = exception.value;
      if (value != null) exception.value = scrubText(value);
    }
    for (final crumb in event.breadcrumbs ?? <Breadcrumb>[]) {
      _cleanCrumb(crumb);
    }
    return event;
  }

  static Breadcrumb _cleanCrumb(Breadcrumb crumb) {
    final message = crumb.message;
    if (message != null) crumb.message = scrubText(message);
    final data = crumb.data;
    if (data != null) crumb.data = Map<String, dynamic>.from(scrub(data) as Map);
    return crumb;
  }

  /// Start the app, with error reports when SENTRY_DSN was given.
  static Future<void> run(Widget Function() app, {required String appName}) async {
    WidgetsFlutterBinding.ensureInitialized();
    if (!enabled) {
      runApp(app());
      return;
    }
    await SentryFlutter.init(
      (options) {
        options.dsn = dsn;
        options.environment = kReleaseMode ? 'production' : 'development';
        options.sendDefaultPii = false;      // no IP addresses or device names
        options.attachScreenshot = false;    // a screenshot could show an address or phone number
        options.attachViewHierarchy = false;
        options.tracesSampleRate = 0;        // errors only
        options.beforeSend = (event, hint) => clean(event);
        options.beforeBreadcrumb = (crumb, hint) => crumb == null ? null : _cleanCrumb(crumb);
      },
      appRunner: () {
        Sentry.configureScope((scope) => scope.setTag('app', appName));
        runApp(app());
      },
    );
  }

  /// Which account a report belongs to (id and role only), or null when signed out.
  static void identify(String? userId, {String? role}) {
    if (!enabled) return;
    Sentry.configureScope((scope) {
      scope.setUser(userId == null ? null : SentryUser(id: userId));
      scope.setTag('role', role ?? 'signed_out');
    });
  }

  /// Something went wrong that the app handled, but you should still hear about.
  static void report(Object error, [StackTrace? stack]) {
    if (enabled) unawaited(Sentry.captureException(error, stackTrace: stack));
  }
}
