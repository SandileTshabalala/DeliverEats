import 'package:delivereats_core/delivereats_core.dart';
import 'package:flutter/foundation.dart';

import 'job_alerts.dart';
import 'location.dart';

class DriverStats {
  DriverStats({this.today = 0, this.completed = 0, this.earnings = 0, this.reliability = 100});
  final int today;
  final int completed;
  final double earnings;
  final int reliability;

  factory DriverStats.fromJson(Map<String, dynamic> json) => DriverStats(
        today: (json['today_deliveries'] as num?)?.toInt() ?? 0,
        completed: (json['completed_deliveries'] as num?)?.toInt() ?? 0,
        earnings: (json['total_earnings'] as num?)?.toDouble() ?? 0,
        reliability: (json['reliability_score'] as num?)?.toInt() ?? 100,
      );
}

/// Everything the driver's screens show: online or not, current jobs, history.
class DriverState extends ChangeNotifier {
  DriverState(this.location);

  final LocationSharer location;
  final _api = ApiClient.instance;

  String? driverId;
  String? vehicle;
  String? vehicleNumber;
  String? restaurantName;
  bool online = false;
  bool loading = true;
  Object? error;
  List<Order> jobs = [];
  List<Order> history = [];
  DriverStats stats = DriverStats();
  bool switching = false;

  LiveSocket? _updates;
  // jobs already seen, so only NEW ones ring; and the ones this driver finished
  final Set<String> _known = {};
  final Set<String> _finishedByMe = {};
  bool _firstLoad = true;

  /// What happens on a new / cancelled job (a ring and a notification; replaced in tests)
  void Function(Order job) onNewJob = JobAlerts.instance.newJob;
  void Function(Order job) onCancelledJob = JobAlerts.instance.cancelled;

  /// First load after signing in.
  Future<void> start(String userId) async {
    driverId = userId;
    await JobAlerts.instance.init();
    await refresh();
    _updates = LiveSocket('/ws/orders/updates', onMessage: (message) {
      final type = message['type'];
      // a new job, or one changed (cancelled by the restaurant, picked up...)
      if (type == 'order_updated' || type == 'new_order' || type == 'order_assigned') refreshJobs();
    })
      ..start();
  }

  void stopAll() {
    _updates?.stop();
    location.stop();
  }

  Future<void> refresh() async {
    loading = true;
    error = null;
    notifyListeners();
    try {
      final results = await Future.wait([
        _api.get('/drivers/profile'),
        _api.get('/orders/driver/jobs'),
        _api.get('/drivers/stats'),
      ]);
      final profile = results[0] as Map<String, dynamic>;
      vehicle = profile['vehicle_type'] as String?;
      vehicleNumber = profile['vehicle_number'] as String?;
      restaurantName = profile['restaurant_name'] as String?;
      _setOnline(profile['is_available'] == true);
      _setJobs([for (final j in results[1] as List) Order.fromJson(j as Map<String, dynamic>)]);
      stats = DriverStats.fromJson(results[2] as Map<String, dynamic>);
    } catch (e) {
      error = e;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> refreshJobs() async {
    try {
      _setJobs([for (final j in await _api.get('/orders/driver/jobs') as List) Order.fromJson(j as Map<String, dynamic>)]);
      notifyListeners();
    } catch (_) {
      // the next update or pull-to-refresh tries again
    }
  }

  /// New list of jobs: ring for new ones, say so when one disappears without this driver finishing it.
  void _setJobs(List<Order> fresh) {
    final ids = {for (final job in fresh) job.id};
    if (!_firstLoad) {
      for (final job in fresh) {
        if (!_known.contains(job.id)) onNewJob(job);
      }
      for (final job in jobs) {
        if (!ids.contains(job.id) && !_finishedByMe.contains(job.id)) onCancelledJob(job);
      }
    }
    _firstLoad = false;
    _known
      ..clear()
      ..addAll(ids);
    jobs = fresh;
  }

  @visibleForTesting
  void receiveJobs(List<Order> fresh) => _setJobs(fresh);

  @visibleForTesting
  void markFinished(String orderId) => _finishedByMe.add(orderId);

  Future<void> loadHistory() async {
    final results = await Future.wait([
      _api.get('/orders/driver/history', query: {'limit': 50}),
      _api.get('/drivers/stats'),
    ]);
    history = [for (final j in results[0] as List) Order.fromJson(j as Map<String, dynamic>)];
    stats = DriverStats.fromJson(results[1] as Map<String, dynamic>);
    notifyListeners();
  }

  /// Online = gets new jobs and shares location. Offline = neither (a delivery
  /// already in progress can still be finished).
  Future<void> setOnline(bool value) async {
    switching = true;
    notifyListeners();
    try {
      final result = await _api.post('/drivers/availability', query: {'available': value}) as Map<String, dynamic>;
      _setOnline(result['is_available'] == true);
      if (online) await refreshJobs();
    } finally {
      switching = false;
      notifyListeners();
    }
  }

  void _setOnline(bool value) {
    online = value;
    final id = driverId;
    // keep sharing while a delivery is open, even after going offline
    final shouldShare = value || jobs.isNotEmpty;
    if (shouldShare && id != null) {
      location.start(id);
    } else if (!shouldShare) {
      location.stop();
    }
  }

  Future<void> saveVehicle(String type, String number) async {
    final saved = await _api.post('/drivers/profile', body: {
      'vehicle_type': type,
      if (number.isNotEmpty) 'vehicle_number': number,
    }) as Map<String, dynamic>;
    vehicle = saved['vehicle_type'] as String?;
    vehicleNumber = saved['vehicle_number'] as String?;
    notifyListeners();
  }

  /// "picked_up" or "delivered"
  Future<void> updateStatus(Order job, String status) async {
    await _api.post('/drivers/orders/${job.id}/status', query: {'status': status});
    if (status == 'delivered') _finishedByMe.add(job.id);
    await refreshJobs();
    if (status == 'delivered') {
      stats = DriverStats.fromJson(await _api.get('/drivers/stats') as Map<String, dynamic>);
      if (!online && jobs.isEmpty) location.stop();
      notifyListeners();
    }
  }

  @override
  void dispose() {
    stopAll();
    super.dispose();
  }
}
