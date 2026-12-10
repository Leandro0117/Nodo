import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:nodo/core/constants/api_constants.dart';

/// Envoltorio de `http` para hablar con la API de Nodo.
///
/// Guarda el token de sesión que devuelven el login y el registro, y lo manda
/// como `Authorization: Bearer <token>` en cada petición a la API (solo a la
/// API: una URL firmada de Storage no debe llevarlo).
///
/// Si el backend responde que la sesión ya no sirve (venció, se cambió la
/// contraseña o la cuenta se desactivó), borra el token y llama a
/// [onSessionExpired] para volver al login.
class ApiClient {
  ApiClient._();

  static String? _token;

  /// Lo configura `main.dart` para navegar al login.
  static void Function()? onSessionExpired;

  static bool get hasSession => _token != null;

  /// Headers de sesión para conexiones que no pasan por `http`, como el
  /// WebSocket del chat.
  static Map<String, String> get authHeaders =>
      _token == null ? {} : {'Authorization': 'Bearer $_token'};

  /// Para el WebSocket del chat: el servidor cerró porque la sesión ya no
  /// sirve. Hace lo mismo que una respuesta SESSION_INVALID de la API.
  static void notifySessionExpired() {
    if (_token == null) return;
    clearSession();
    onSessionExpired?.call();
  }

  static void setToken(String? token) => _token = token;

  static void clearSession() => _token = null;

  static Future<http.Response> get(Uri url, {Map<String, String>? headers}) =>
      _send(url, () => http.get(url, headers: _headers(url, headers)));

  static Future<http.Response> post(Uri url,
          {Map<String, String>? headers, Object? body, Encoding? encoding}) =>
      _send(
          url,
          () => http.post(url,
              headers: _headers(url, headers), body: body, encoding: encoding));

  static Future<http.Response> put(Uri url,
          {Map<String, String>? headers, Object? body, Encoding? encoding}) =>
      _send(
          url,
          () => http.put(url,
              headers: _headers(url, headers), body: body, encoding: encoding));

  static Future<http.Response> delete(Uri url,
          {Map<String, String>? headers, Object? body, Encoding? encoding}) =>
      _send(
          url,
          () => http.delete(url,
              headers: _headers(url, headers), body: body, encoding: encoding));

  static bool _isApi(Uri url) =>
      url.toString().startsWith(ApiConstants.baseUrl);

  static Map<String, String> _headers(Uri url, Map<String, String>? headers) {
    final token = _token;
    return {
      ...?headers,
      if (token != null && _isApi(url)) 'Authorization': 'Bearer $token',
    };
  }

  static Future<http.Response> _send(
      Uri url, Future<http.Response> Function() request) async {
    final sentToken = _token != null && _isApi(url);
    final response = await request();

    // _token != null: si varias peticiones fallan a la vez, se avisa una sola.
    if (sentToken && _token != null && _isSessionError(response)) {
      clearSession();
      onSessionExpired?.call();
    }
    return response;
  }

  /// Solo estos códigos cierran la sesión. Otros 401/403 (contraseña
  /// incorrecta al desactivar, sin permiso sobre un recurso) no.
  static bool _isSessionError(http.Response response) {
    if (response.statusCode != 401 && response.statusCode != 403) return false;
    try {
      final code = (jsonDecode(response.body) as Map)['code'];
      return code == 'SESSION_INVALID' || code == 'ACCOUNT_INACTIVE';
    } catch (_) {
      return false;
    }
  }
}
