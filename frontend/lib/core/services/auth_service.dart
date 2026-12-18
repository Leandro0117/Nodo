import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:nodo/core/services/api_client.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import '../constants/api_constants.dart';
import 'package:nodo/models/user.dart';

class AuthService {
  Future<User?> login(String identificador, String contrasena) async {
    http.Response response;
    try {
      response = await ApiClient.post(
        Uri.parse(ApiConstants.login),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'identifier': identificador,
          'password': contrasena,
        }),
      ).timeout(const Duration(seconds: 5));
    } catch (_) {
      throw Exception(
          'No pudimos conectar con el servidor. Verifica tu conexión e inténtalo de nuevo.');
    }

    if (response.statusCode == 200) {
      final data = jsonDecode(response.body);
      final usuario = User.fromJson(data['user']);
      // Desde aquí cada petición a la API va con esta sesión.
      ApiClient.setToken(data['token'] as String?);
      await registrarDispositivo(usuario.id);
      return usuario;
    }

    if (response.statusCode == 401) {
      throw Exception('Usuario o contraseña incorrectos.');
    }

    if (response.statusCode == 403) {
      throw Exception(
          'Tu cuenta no está activa en este momento. Escríbenos si crees que es un error.');
    }

    if (response.statusCode == 429) {
      throw Exception(
          'Demasiados intentos fallidos. Espera 15 minutos e inténtalo de nuevo.');
    }

    throw Exception('Ocurrió un error al iniciar sesión. Intenta de nuevo.');
  }

  Future<void> logout(String userId) async {
    try {
      // Necesita la sesión todavía abierta: el backend borra el token push
      // del usuario de la sesión.
      await _deleteTokenFCM(userId);
    } catch (e) {
      debugPrint('Error al cerrar sesión: $e');
    } finally {
      ApiClient.clearSession();
    }
  }

  /// Registra el token push del dispositivo para la sesión abierta (tras el
  /// login o al terminar el registro). Es secundario: si falla (intermitente,
  /// depende de Play Services/red), no debe bloquear la entrada a la app.
  Future<void> registrarDispositivo(String userId) async {
    try {
      await _guardarTokenFCM(userId);
    } catch (e) {
      debugPrint('No se pudo guardar el token FCM: $e');
    }
  }

  Future<void> _guardarTokenFCM(String userId) async {
    final nuevoToken = await FirebaseMessaging.instance.getToken();
    if (nuevoToken == null) return;

    final prefs = await SharedPreferences.getInstance();
    final tokenGuardado = prefs.getString('fcm_token');

    if (tokenGuardado == nuevoToken) return;

    final response = await ApiClient.post(
      Uri.parse(ApiConstants.token),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'token': nuevoToken}),
    );

    if (response.statusCode == 200) {
      await prefs.setString('fcm_token', nuevoToken);
    } else {
      debugPrint('Error al guardar token FCM: ${response.body}');
    }
  }

  Future<void> _deleteTokenFCM(String userId) async {
    await FirebaseMessaging.instance.deleteToken();
    await ApiClient.delete(Uri.parse(ApiConstants.token));
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove('fcm_token');
  }
}
