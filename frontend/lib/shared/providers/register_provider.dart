import 'package:flutter/material.dart';
import 'package:nodo/models/user.dart';

/// La cuenta recién creada, mientras el usuario termina el registro (foto de
/// perfil). No guarda la contraseña: la sesión ya está abierta con el token
/// que devolvió el backend.
class RegisterProvider with ChangeNotifier {
  User? user;

  String? get id => user?.id;

  void setRegisteredUser(User value) {
    user = value;
    notifyListeners();
  }

  /// Al terminar o abandonar el registro.
  void clear() {
    user = null;
    notifyListeners();
  }
}
