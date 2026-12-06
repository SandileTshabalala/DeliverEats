/// Where the Deliver Eats server is.
///
/// Set it when building or running:
///   flutter run --dart-define=API_URL=https://order.example.co.za/api/v1
///
/// Without it the app talks to a server on the developer's own computer:
/// 10.0.2.2 is how the Android emulator reaches "localhost" of the computer.
class ApiConfig {
  static const String baseUrl = String.fromEnvironment(
    'API_URL',
    defaultValue: 'http://10.0.2.2:8000/api/v1',
  );

  /// The website (Terms, Privacy, password reset links). In production it is the
  /// same address as the server; while developing, the website runs on port 5173.
  static String get websiteUrl {
    const given = String.fromEnvironment('WEBSITE_URL');
    if (given.isNotEmpty) return given.replaceAll(RegExp(r'/$'), '');
    final uri = Uri.parse(baseUrl);
    return uri.port == 8000 ? '${uri.scheme}://${uri.host}:5173' : '${uri.scheme}://${uri.authority}';
  }

  /// ws://... or wss://... for live updates (same server)
  static String get socketBase {
    final uri = Uri.parse(baseUrl);
    final scheme = uri.scheme == 'https' ? 'wss' : 'ws';
    return uri.replace(scheme: scheme).toString().replaceAll(RegExp(r'/$'), '');
  }

  /// Uploaded pictures are stored as "/api/v1/uploads/..."; make that a full address.
  static String? assetUrl(String? path) {
    if (path == null || path.isEmpty) return null;
    if (!path.startsWith('/')) return path;
    final uri = Uri.parse(baseUrl);
    return '${uri.scheme}://${uri.authority}$path';
  }
}
