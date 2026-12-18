import 'package:flutter/material.dart';
import '../../models/user.dart';
import 'package:nodo/core/services/auth_service.dart';
import 'dart:convert';

class UserProvider with ChangeNotifier {
  User? _user;
  bool _isLoading = false;

  User? get user => _user;
  bool get isLoading => _isLoading;
  bool get isWorker => _user?.tipoUsuario == 'trabajador';

  final AuthService _authService = AuthService();

  Future<void> login(String identificador, String contrasena) async {
    _isLoading = true;
    notifyListeners();

    try {
      final user = await _authService.login(identificador, contrasena);
      debugPrint("usuario devuelto de db: ");

      debugPrint(const JsonEncoder.withIndent('  ').convert(user!.toJson()));

      _user = user; 
    } catch (e) {
      rethrow;
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  /// Entra a la app con una cuenta recién creada: el registro ya dejó la
  /// sesión abierta, así que no hace falta pasar por el login.
  Future<void> startSession(User user) async {
    _user = user;
    notifyListeners();
    await _authService.registrarDispositivo(user.id);
  }

  Future<void> logout() async {
    if (_user == null) return;
    await _authService.logout(_user!.id);
    _user = null;
    notifyListeners();
  }

  /// La sesión venció o la cuenta dejó de estar activa: se olvida el usuario
  /// sin llamar al backend (ya no aceptaría la sesión).
  void clearSession() {
    _user = null;
    notifyListeners();
  }

  void updateUsuario(User usuario) {
    _user = usuario;
    notifyListeners();
  }
}
