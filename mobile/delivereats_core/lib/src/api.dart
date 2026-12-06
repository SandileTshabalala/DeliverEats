import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;

import 'config.dart';

/// A problem the server (or the network) reported, in words a person can read.
class ApiException implements Exception {
  ApiException(this.message, {this.status});
  final String message;
  final int? status;

  bool get unauthorised => status == 401;

  @override
  String toString() => message;
}

/// Talks to the Deliver Eats server.
///
/// Sign-in works like the website: a short access token in memory, and a long
/// refresh token kept in the phone's secure storage. When the access token runs
/// out the client quietly gets a new one and repeats the request once.
class ApiClient {
  ApiClient._();
  static final ApiClient instance = ApiClient._();

  static const _refreshKey = 'delivereats_refresh_token';
  static const _timeout = Duration(seconds: 25);

  final _storage = const FlutterSecureStorage();
  final http.Client _http = http.Client();

  String? _accessToken;
  Future<bool>? _refreshing;

  /// False while the phone cannot reach the server (no data, no signal, server down).
  final ValueNotifier<bool> reachable = ValueNotifier(true);

  /// Is the server there? Used by the connection banner to notice it is back.
  Future<bool> ping() async {
    try {
      final uri = Uri.parse(ApiConfig.baseUrl);
      final response = await _http.get(Uri.parse('${uri.scheme}://${uri.authority}/health')).timeout(const Duration(seconds: 8));
      reachable.value = response.statusCode < 500;
    } catch (_) {
      reachable.value = false;
    }
    return reachable.value;
  }

  /// Called when the session cannot be renewed (signed out elsewhere, password changed).
  void Function()? onSessionExpired;

  String? get accessToken => _accessToken;
  bool get hasSession => _accessToken != null;

  Uri _uri(String path, [Map<String, dynamic>? query]) {
    final base = ApiConfig.baseUrl.replaceAll(RegExp(r'/$'), '');
    final uri = Uri.parse('$base$path');
    if (query == null || query.isEmpty) return uri;
    return uri.replace(queryParameters: {
      ...uri.queryParameters,
      for (final entry in query.entries)
        if (entry.value != null) entry.key: entry.value.toString(),
    });
  }

  Map<String, String> _headers({bool json = true, Map<String, String>? extra}) => {
        'Accept': 'application/json',
        if (json) 'Content-Type': 'application/json',
        if (_accessToken != null) 'Authorization': 'Bearer $_accessToken',
        ...?extra,
      };

  // ------------------------------------------------------------------ sign-in
  /// Signs in and keeps the session. Returns the user as the server sent it.
  Future<Map<String, dynamic>> login(String email, String password) async {
    final response = await _send(() => _http.post(
          _uri('/auth/login'),
          headers: {'Content-Type': 'application/x-www-form-urlencoded', 'Accept': 'application/json'},
          body: {'username': email.trim(), 'password': password},
        ));
    final body = _decode(response) as Map<String, dynamic>;
    _accessToken = body['access_token'] as String?;
    await _keepRefreshCookie(response);
    return body['user'] as Map<String, dynamic>;
  }

  /// Back from the background / a restart: renew the session if one was kept.
  Future<Map<String, dynamic>?> restore() async {
    final ok = await _refresh();
    if (!ok) return null;
    try {
      return await get('/auth/me') as Map<String, dynamic>;
    } on ApiException {
      return null;
    }
  }

  Future<void> logout() async {
    try {
      final cookie = await _storage.read(key: _refreshKey);
      await _http
          .post(_uri('/auth/logout'), headers: _headers(extra: {if (cookie != null) 'Cookie': 'refresh_token=$cookie'}))
          .timeout(_timeout);
    } catch (_) {
      // signing out on the phone must work even without a connection
    }
    _accessToken = null;
    await _storage.delete(key: _refreshKey);
  }

  Future<void> _keepRefreshCookie(http.Response response) async {
    final header = response.headers['set-cookie'];
    if (header == null) return;
    final match = RegExp(r'refresh_token=([^;,\s]+)').firstMatch(header);
    if (match != null) await _storage.write(key: _refreshKey, value: match.group(1));
  }

  /// One refresh at a time: several requests failing together share it.
  Future<bool> _refresh() {
    return _refreshing ??= () async {
      try {
        final cookie = await _storage.read(key: _refreshKey);
        if (cookie == null) return false;
        final response = await _http
            .post(_uri('/auth/refresh-access-token'), headers: {'Cookie': 'refresh_token=$cookie', 'Accept': 'application/json'})
            .timeout(_timeout);
        if (response.statusCode != 200) {
          if (response.statusCode == 401) await _storage.delete(key: _refreshKey);
          return false;
        }
        _accessToken = (jsonDecode(response.body) as Map<String, dynamic>)['access_token'] as String?;
        await _keepRefreshCookie(response);
        return _accessToken != null;
      } catch (_) {
        return false;
      } finally {
        _refreshing = null;
      }
    }();
  }

  // ------------------------------------------------------------------ requests
  Future<dynamic> get(String path, {Map<String, dynamic>? query}) =>
      _authed(() => _http.get(_uri(path, query), headers: _headers(json: false)));

  Future<dynamic> post(String path, {Object? body, Map<String, dynamic>? query, Map<String, String>? headers}) =>
      _authed(() => _http.post(_uri(path, query), headers: _headers(extra: headers), body: body == null ? null : jsonEncode(body)));

  /// A file (PDF invoice) as bytes, with the same sign-in handling as other requests.
  Future<List<int>> download(String path) async {
    var response = await _send(() => _http.get(_uri(path), headers: _headers(json: false)));
    if (response.statusCode == 401 && await _refresh()) {
      response = await _send(() => _http.get(_uri(path), headers: _headers(json: false)));
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return response.bodyBytes;
    _decode(response); // throws the server's message
    return const [];
  }

  Future<dynamic> put(String path, {Object? body}) =>
      _authed(() => _http.put(_uri(path), headers: _headers(), body: jsonEncode(body)));

  Future<dynamic> patch(String path, {Object? body}) =>
      _authed(() => _http.patch(_uri(path), headers: _headers(), body: jsonEncode(body)));

  Future<dynamic> delete(String path) => _authed(() => _http.delete(_uri(path), headers: _headers(json: false)));

  /// Sends; on 401 renews the session once and sends again.
  Future<dynamic> _authed(Future<http.Response> Function() send) async {
    var response = await _send(send);
    if (response.statusCode == 401 && await _refresh()) {
      response = await _send(send);
    }
    if (response.statusCode == 401) {
      _accessToken = null;
      onSessionExpired?.call();
    }
    return _decode(response);
  }

  Future<http.Response> _send(Future<http.Response> Function() send) async {
    try {
      final response = await send().timeout(_timeout);
      reachable.value = true;
      return response;
    } on TimeoutException {
      reachable.value = false;
      throw ApiException('The connection is slow. Please try again.');
    } catch (_) {
      reachable.value = false;
      throw ApiException('No connection to Deliver Eats. Check your data or Wi-Fi and try again.');
    }
  }

  dynamic _decode(http.Response response) {
    final text = utf8.decode(response.bodyBytes);
    dynamic body;
    try {
      body = text.isEmpty ? null : jsonDecode(text);
    } catch (_) {
      body = text;
    }
    if (response.statusCode >= 200 && response.statusCode < 300) return body;
    throw ApiException(_message(body, response.statusCode), status: response.statusCode);
  }

  static String _message(dynamic body, int status) {
    final detail = body is Map ? body['detail'] : null;
    if (detail is String && detail.isNotEmpty) return detail;
    if (detail is List && detail.isNotEmpty) {
      // FastAPI validation errors: [{"loc": [...], "msg": "..."}]
      final first = detail.first;
      if (first is Map && first['msg'] is String) return (first['msg'] as String).replaceFirst('Value error, ', '');
    }
    if (status == 429) return 'Too many tries. Please wait a moment and try again.';
    if (status == 401) return 'Please sign in again.';
    if (status == 403) return 'This account cannot do that.';
    if (status == 404) return 'Not found. It may have been removed.';
    if (status >= 500) return 'Something went wrong on our side. Please try again in a minute.';
    return 'Something went wrong (error $status).';
  }
}
