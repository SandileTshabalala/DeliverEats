import 'dart:async';

import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';

enum SharingState { off, starting, sharing, denied, gpsOff }

/// Sends the driver's position to the server while they are online.
///
/// Unlike the website, this keeps working with the screen off: on Android it
/// runs as a "foreground service" with a permanent notification, which is the
/// only way Android allows location in the background. The server saves the
/// position (so the nearest driver gets new jobs) and shows it to the customer.
class LocationSharer extends ChangeNotifier {
  static const _sendEvery = Duration(seconds: 10);

  SharingState _state = SharingState.off;
  SharingState get state => _state;
  Position? last;

  LiveSocket? _socket;
  StreamSubscription<Position>? _positions;
  Timer? _heartbeat;
  DateTime _lastSent = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> start(String driverId) async {
    if (_state == SharingState.sharing || _state == SharingState.starting) return;
    _set(SharingState.starting);

    if (!await Geolocator.isLocationServiceEnabled()) {
      _set(SharingState.gpsOff);
      return;
    }
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) permission = await Geolocator.requestPermission();
    if (permission == LocationPermission.denied || permission == LocationPermission.deniedForever) {
      _set(SharingState.denied);
      return;
    }

    _socket = LiveSocket('/ws/orders/driver/$driverId', onMessage: (_) {}, onConnected: _send)..start();
    _positions = Geolocator.getPositionStream(locationSettings: _settings()).listen(
      (position) {
        last = position;
        if (_state != SharingState.sharing) _set(SharingState.sharing);
        if (DateTime.now().difference(_lastSent) >= _sendEvery) _send();
      },
      onError: (_) => _set(SharingState.gpsOff),
    );
    // standing still: the phone reports nothing new, keep the last fix fresh on the server
    _heartbeat = Timer.periodic(_sendEvery * 3, (_) => _send());
  }

  void stop() {
    _positions?.cancel();
    _positions = null;
    _heartbeat?.cancel();
    _socket?.stop();
    _socket = null;
    _set(SharingState.off);
  }

  /// After the driver fixed the permission or switched GPS on in Settings.
  Future<void> retry(String driverId) async {
    stop();
    await start(driverId);
  }

  void _send() {
    final position = last;
    if (position == null) return;
    _socket?.send({'lat': position.latitude, 'lng': position.longitude, 'ts': position.timestamp.millisecondsSinceEpoch});
    _lastSent = DateTime.now();
  }

  LocationSettings _settings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 15,
        intervalDuration: _sendEvery,
        foregroundNotificationConfig: const ForegroundNotificationConfig(
          notificationTitle: 'You are online',
          notificationText: 'Sharing your location for deliveries. Go offline in the app to stop.',
          enableWakeLock: true,
          setOngoing: true,
        ),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 15,
        activityType: ActivityType.automotiveNavigation,
        pauseLocationUpdatesAutomatically: false,
        allowBackgroundLocationUpdates: true,
        showBackgroundLocationIndicator: true,
      );
    }
    return const LocationSettings(accuracy: LocationAccuracy.high, distanceFilter: 15);
  }

  void _set(SharingState state) {
    _state = state;
    notifyListeners();
  }

  @override
  void dispose() {
    stop();
    super.dispose();
  }
}
