import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Rings when a new delivery arrives, and says when one is cancelled, so the
/// driver does not have to stare at the app. Works with the phone locked: while
/// the driver is online the app keeps running (the "You are online" service).
class JobAlerts {
  JobAlerts._();
  static final JobAlerts instance = JobAlerts._();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static const _newJobs = AndroidNotificationDetails(
    'new_jobs',
    'New deliveries',
    channelDescription: 'Rings when a delivery is given to you',
    importance: Importance.max,
    priority: Priority.high,
    playSound: true,
    enableVibration: true,
    category: AndroidNotificationCategory.message,
    visibility: NotificationVisibility.public,
    icon: 'ic_stat_delivery',
    color: Brand.orangeDark,
  );

  static const _changes = AndroidNotificationDetails(
    'job_changes',
    'Delivery changes',
    channelDescription: 'A delivery you had was cancelled',
    importance: Importance.high,
    priority: Priority.high,
    icon: 'ic_stat_delivery',
    color: Brand.orangeDark,
  );

  Future<void> init() async {
    if (_ready) return;
    try {
      await _plugin.initialize(
        settings: const InitializationSettings(
          android: AndroidInitializationSettings('ic_stat_delivery'),
          iOS: DarwinInitializationSettings(requestAlertPermission: true, requestSoundPermission: true),
        ),
      );
      // Android 13+ asks the driver once whether the app may show notifications
      await _plugin
          .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
          ?.requestNotificationsPermission();
      _ready = true;
    } catch (error, stack) {
      // no alerts is bad, but must not stop the app
      Monitoring.report(error, stack);
    }
  }

  Future<void> newJob(Order job) async {
    HapticFeedback.heavyImpact();
    if (!_ready) return;
    final where = job.deliveryAddress == null ? '' : ' → ${job.deliveryAddress}';
    await _plugin.show(
      id: job.id.hashCode,
      title: 'New delivery ${job.ref}',
      body: '${job.restaurantName ?? 'Restaurant'}$where',
      notificationDetails: const NotificationDetails(
        android: _newJobs,
        iOS: DarwinNotificationDetails(presentSound: true, presentAlert: true, interruptionLevel: InterruptionLevel.timeSensitive),
      ),
    );
  }

  Future<void> cancelled(Order job) async {
    if (!_ready) return;
    await _plugin.show(
      id: job.id.hashCode,
      title: 'Delivery cancelled ${job.ref}',
      body: 'The order from ${job.restaurantName ?? 'the restaurant'} was cancelled. Do not deliver it.',
      notificationDetails: const NotificationDetails(android: _changes, iOS: DarwinNotificationDetails(presentSound: true)),
    );
  }

  @visibleForTesting
  bool get ready => _ready;
}
