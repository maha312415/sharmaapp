import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../storage/token_store.dart';
import 'api_config.dart';
import 'api_exception.dart';

class AppUser {
  const AppUser({
    required this.fullName,
    required this.mustChangePassword,
    this.id = 0,
    this.username = '',
    this.phone = '',
    this.role = 'staff',
  });

  factory AppUser.fromJson(Map<String, dynamic> json) => AppUser(
        id: json['id'] as int? ?? 0,
        fullName: json['full_name'] as String? ?? '',
        username: json['username'] as String? ?? '',
        phone: json['phone'] as String? ?? '',
        // Unknown or missing roles get the lowest access.
        role: json['role'] == 'admin' ? 'admin' : 'staff',
        mustChangePassword: json['must_change_password'] == true,
      );

  final int id;
  final String fullName;
  final String username;
  final String phone;
  final String role;
  final bool mustChangePassword;

  bool get isAdmin => role == 'admin';
}

class AuthService {
  AuthService({
    required this.store,
    http.Client? client,
    this.baseUrl = ApiConfig.baseUrl,
  }) : _client = client ?? http.Client();

  final TokenStore store;
  final String baseUrl;
  final http.Client _client;

  /// Called when the server rejects the stored token.
  void Function()? onSessionExpired;
  String? _expiredToken;

  /// Authenticated GET. All signed-in screens go through this or [post].
  Future<Map<String, dynamic>> get(String path, [Map<String, String>? query]) =>
      _authed('GET', path, query: query);

  Future<Map<String, dynamic>> post(String path, Map<String, Object?> body) =>
      _authed('POST', path, body: body);

  Future<Map<String, dynamic>> put(String path, Map<String, Object?> body) =>
      _authed('PUT', path, body: body);

  Future<Map<String, dynamic>> patch(String path, Map<String, Object?> body) =>
      _authed('PATCH', path, body: body);

  Future<Map<String, dynamic>> delete(String path) => _authed('DELETE', path);

  /// A stored PDF. Failures are reported like any other request.
  Future<Uint8List> bytes(String path) =>
      _file(http.Request('GET', _url(path)));

  Future<void> uploadPdf(int eventId, Uint8List pdf, Object rowVersion) async {
    final request =
        http.MultipartRequest('POST', _url('/api/events/$eventId/pdfs'))
          ..fields['row_version'] = '$rowVersion'
          ..files.add(
            http.MultipartFile.fromBytes('pdf', pdf, filename: 'event.pdf'),
          );
    await _file(request);
  }

  Uri _url(String path) {
    if (const bool.fromEnvironment('dart.vm.product') &&
        !baseUrl.startsWith('https://')) {
      throw const ApiException('HTTPS_REQUIRED');
    }
    return Uri.parse('$baseUrl$path');
  }

  Future<Uint8List> _file(http.BaseRequest request) async {
    final token = await store.read();
    request
      ..followRedirects = false
      ..headers['Authorization'] = 'Bearer $token';
    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(ApiConfig.timeout),
      ).timeout(ApiConfig.timeout);
    } catch (_) {
      throw const ApiException('NETWORK');
    }
    if (response.statusCode == 200 || response.statusCode == 201) {
      return response.bodyBytes;
    }
    // Lets the normal path sign the user out if the session has ended.
    if (response.statusCode == 401) await get('/api/auth/me');
    var code = 'SERVER_ERROR';
    try {
      final json = jsonDecode(utf8.decode(response.bodyBytes));
      code = (json as Map)['error']['code'] as String;
    } catch (_) {
      // Not a JSON error reply; keep the general message.
    }
    if (code == 'NOT_FOUND' && request.method == 'GET') code = 'PDF_NOT_FOUND';
    throw ApiException(code, response.statusCode);
  }

  Future<void> changePassword(String current, String next) => post(
        '/api/auth/change-password',
        {'current_password': current, 'new_password': next},
      );

  Future<Map<String, dynamic>> _authed(
    String method,
    String path, {
    Map<String, String>? query,
    Object? body,
  }) async {
    final token = await store.read();
    try {
      if (token == null) throw const ApiException('UNAUTHENTICATED', 401);
      return await _send(method, path, token: token, body: body, query: query);
    } on ApiException catch (e) {
      if (e.endsSession) {
        await store.clear();
        // Parallel requests must report one expiry only.
        if (token == null || token != _expiredToken) {
          _expiredToken = token;
          onSessionExpired?.call();
        }
      }
      rethrow;
    }
  }

  Future<AppUser> login(String username, String password) async {
    final data = await _send(
      'POST',
      '/api/auth/login',
      body: {
        'username': username.trim(),
        'password': password,
        'device_label': 'Android',
      },
    );
    final token = data['token'];
    final user = data['user'];
    if (token is! String || user is! Map<String, dynamic>) {
      throw const ApiException('SERVER_ERROR');
    }
    try {
      await store.write(token);
    } catch (_) {
      throw const ApiException('STORAGE');
    }
    return AppUser.fromJson(user);
  }

  /// Returns null when there is no valid session.
  Future<AppUser?> restoreSession() async {
    String? token;
    try {
      token = await store.read();
    } catch (_) {
      // Unreadable storage (e.g. restored device): sign in again.
      return null;
    }
    if (token == null) return null;
    try {
      final data = await _send('GET', '/api/auth/me', token: token);
      final user = data['user'];
      if (user is! Map<String, dynamic>) {
        throw const ApiException('SERVER_ERROR');
      }
      return AppUser.fromJson(user);
    } on ApiException catch (e) {
      if (!e.endsSession) rethrow;
      await store.clear();
      return null;
    }
  }

  Future<void> forgotPassword(String username) => _send(
        'POST',
        '/api/auth/forgot-password',
        body: {'username': username.trim()},
      );

  /// The local token is removed even if the server cannot be reached.
  Future<void> logout() async {
    try {
      final token = await store.read();
      if (token != null) {
        await _send(
          'POST',
          '/api/auth/logout',
          token: token,
          body: <String, String>{},
        );
      }
    } on ApiException {
      // The server session expires on its own.
    } finally {
      await store.clear();
    }
  }

  Future<Map<String, dynamic>> _send(
    String method,
    String path, {
    Object? body,
    String? token,
    Map<String, String>? query,
  }) async {
    if (const bool.fromEnvironment('dart.vm.product') &&
        !baseUrl.startsWith('https://')) {
      throw const ApiException('HTTPS_REQUIRED');
    }
    final request = http.Request(
      method,
      Uri.parse('$baseUrl$path').replace(queryParameters: query),
    )
      // Never follow a redirect with credentials attached.
      ..followRedirects = false
      ..headers['Accept'] = 'application/json';
    if (token != null) request.headers['Authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['Content-Type'] = 'application/json';
      // PHP needs an object, so an empty map must stay "{}".
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }

    final http.Response response;
    try {
      response = await http.Response.fromStream(
        await _client.send(request).timeout(ApiConfig.timeout),
      ).timeout(ApiConfig.timeout);
    } catch (_) {
      throw const ApiException('NETWORK');
    }

    Object? json;
    try {
      json = jsonDecode(utf8.decode(response.bodyBytes));
    } catch (_) {
      throw ApiException('SERVER_ERROR', response.statusCode);
    }
    if (json is Map<String, dynamic>) {
      final data = json['data'];
      final ok = response.statusCode >= 200 && response.statusCode < 300;
      if (ok && json['success'] == true && data is Map<String, dynamic>) {
        return data;
      }
      final error = json['error'];
      if (error is Map && error['code'] is String) {
        final fields = error['fields'];
        throw ApiException(
          error['code'] as String,
          response.statusCode,
          fields is Map ? fields.keys.map((k) => '$k').toSet() : const {},
        );
      }
    }
    throw ApiException('SERVER_ERROR', response.statusCode);
  }
}
