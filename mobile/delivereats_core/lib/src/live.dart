import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'config.dart';

/// A live connection to the server that comes back by itself when the network
/// drops (taxis, tunnels, load shedding...).
///
///   final live = LiveSocket('/ws/orders/updates', onMessage: (m) => ...);
///   live.start();  ...  live.stop();
class LiveSocket {
  LiveSocket(this.path, {required this.onMessage, this.onConnected, this.retryAfter = const Duration(seconds: 5)});

  final String path;
  final void Function(Map<String, dynamic> message) onMessage;
  final void Function()? onConnected;
  final Duration retryAfter;

  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  Timer? _retry;
  bool _running = false;
  bool _gaveUp = false;

  bool get connected => _channel != null;

  void start() {
    if (_running) return;
    _running = true;
    _gaveUp = false;
    _connect();
  }

  void stop() {
    _running = false;
    _retry?.cancel();
    _subscription?.cancel();
    _channel?.sink.close();
    _channel = null;
  }

  /// Send JSON (the driver's position). Quietly dropped while reconnecting.
  void send(Map<String, dynamic> message) {
    try {
      _channel?.sink.add(jsonEncode(message));
    } catch (_) {}
  }

  Future<void> _connect() async {
    if (!_running) return;
    final token = ApiClient.instance.accessToken;
    if (token == null) {
      _schedule();
      return;
    }
    try {
      final channel = WebSocketChannel.connect(Uri.parse('${ApiConfig.socketBase}$path?token=${Uri.encodeQueryComponent(token)}'));
      await channel.ready;
      _channel = channel;
      onConnected?.call();
      _subscription = channel.stream.listen(
        (data) {
          try {
            final message = jsonDecode(data as String);
            if (message is! Map<String, dynamic>) return;
            if (message['type'] == 'auth_error') {
              // the access token ran out: get a fresh one before the next try
              ApiClient.instance.get('/auth/me').catchError((_) => null);
            }
            if (message['type'] == 'tracking_unavailable') {
              _gaveUp = true; // nothing to follow (no driver yet, or delivered)
            }
            onMessage(message);
          } catch (_) {
            // not JSON: ignore
          }
        },
        onDone: _lost,
        onError: (_) => _lost(),
        cancelOnError: true,
      );
    } catch (_) {
      _lost();
    }
  }

  void _lost() {
    _subscription?.cancel();
    _channel = null;
    if (_running && !_gaveUp) _schedule();
  }

  void _schedule() {
    _retry?.cancel();
    _retry = Timer(retryAfter, _connect);
  }
}
