import 'package:flutter/foundation.dart';

import 'api.dart';
import 'models.dart';
import 'monitoring.dart';

enum AuthState { checking, signedOut, signedIn }

/// Who is signed in. Each app says which roles may use it: the driver app only
/// lets drivers in, the customer app only customers.
class AuthSession extends ChangeNotifier {
  AuthSession({required this.allowedRoles, required this.wrongRoleMessage}) {
    ApiClient.instance.onSessionExpired = () {
      if (_state == AuthState.signedIn) {
        _user = null;
        _state = AuthState.signedOut;
        expiredMessage = 'You were signed out. Please sign in again.';
        notifyListeners();
      }
    };
  }

  final Set<String> allowedRoles;
  final String wrongRoleMessage;

  AuthState _state = AuthState.checking;
  AppUser? _user;
  String? expiredMessage;

  AuthState get state => _state;

  @override
  void notifyListeners() {
    Monitoring.identify(_user?.id, role: _user?.role);
    super.notifyListeners();
  }
  AppUser? get user => _user;

  /// At start-up: carry on the earlier session if the phone still has one.
  Future<void> restore() async {
    final json = await ApiClient.instance.restore();
    final user = json == null ? null : AppUser.fromJson(json);
    if (user != null && allowedRoles.contains(user.role)) {
      _user = user;
      _state = AuthState.signedIn;
    } else {
      if (user != null) await ApiClient.instance.logout();
      _state = AuthState.signedOut;
    }
    notifyListeners();
  }

  Future<void> login(String email, String password) async {
    final user = AppUser.fromJson(await ApiClient.instance.login(email, password));
    if (!allowedRoles.contains(user.role)) {
      await ApiClient.instance.logout();
      throw ApiException(wrongRoleMessage, status: 403);
    }
    _user = user;
    expiredMessage = null;
    _state = AuthState.signedIn;
    notifyListeners();
  }

  /// Customers create their own account (staff accounts are made by the platform).
  Future<void> register({
    required String email,
    required String password,
    required String name,
    required String surName,
    required String phone,
  }) async {
    await ApiClient.instance.post('/auth/register', body: {
      'email': email.trim(),
      'password': password,
      'name': name.trim(),
      'sur_name': surName.trim(),
      'contact_number': phone.trim(),
    });
    await login(email, password);
  }

  Future<void> refreshUser() async {
    final json = await ApiClient.instance.get('/auth/me') as Map<String, dynamic>;
    _user = AppUser.fromJson(json);
    notifyListeners();
  }

  Future<void> logout() async {
    await ApiClient.instance.logout();
    _user = null;
    _state = AuthState.signedOut;
    notifyListeners();
  }
}
