import 'dart:convert';
import 'dart:io';

import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mime/mime.dart';
import 'package:nodo/core/constants/api_constants.dart';
import 'package:nodo/core/services/api_client.dart';
import 'package:nodo/models/user.dart';
import 'package:nodo/shared/providers/register_provider.dart';
import 'package:nodo/shared/providers/user_provider.dart';
import 'package:path/path.dart' as path;
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Último paso del registro: foto de perfil (opcional) y entrada a la app.
class ProfilePictureController extends ChangeNotifier {
  File imageFile = File('');
  bool isLoading = false;

  /// Seleccionar imagen desde galería
  Future<void> pickImage() async {
    final pickedFile =
        await ImagePicker().pickImage(source: ImageSource.gallery);
    if (pickedFile != null) {
      imageFile = File(pickedFile.path);
      notifyListeners();
    }
  }

  /// Sube la foto de perfil a Firebase Storage (igual que las fotos de las
  /// publicaciones) y devuelve su URL de descarga.
  Future<String> uploadProfileImage(String id, File imagen) async {
    final fileName = '${id}_${path.basename(imagen.path)}';
    debugPrint("Subiendo foto de perfil: $fileName");
    final mimeType = lookupMimeType(imagen.path) ?? 'application/octet-stream';
    final ref = FirebaseStorage.instance.ref().child('perfiles/$fileName');
    final snapshot =
        await ref.putFile(imagen, SettableMetadata(contentType: mimeType));
    return snapshot.ref.getDownloadURL();
  }

  /// Guarda la URL de la foto en el backend. Devuelve si lo logró.
  Future<bool> sendImageToBackend(String id, String urlFoto) async {
    debugPrint("Enviando URL de imagen al backend para el usuario: $id");
    final response = await ApiClient.put(
      Uri.parse(ApiConstants.user(id)),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({'profilePhoto': urlFoto}),
    );
    if (response.statusCode != 200) {
      debugPrint('Error al actualizar imagen: ${response.body}');
    }
    return response.statusCode == 200;
  }

  /// Termina el registro: sube la foto si hay una (y [skipPhoto] es false) y
  /// abre la sesión en la app. Devuelve false solo si no hay cuenta creada.
  Future<bool> confirm(BuildContext context, {bool skipPhoto = false}) async {
    if (isLoading) return false;

    final registerProvider = context.read<RegisterProvider>();
    final userProvider = context.read<UserProvider>();
    final created = registerProvider.user;
    if (created == null) {
      debugPrint('Error en confirmar: no hay cuenta recién creada');
      return false;
    }
    User user = created;

    isLoading = true;
    notifyListeners();

    try {
      // La cuenta ya existe: si la foto falla, el registro sigue y el usuario
      // puede subirla luego desde su perfil.
      if (!skipPhoto && imageFile.path.isNotEmpty && await imageFile.exists()) {
        try {
          final urlFoto = await uploadProfileImage(user.id, imageFile);
          if (await sendImageToBackend(user.id, urlFoto)) {
            user = await _fetchUser(user.id) ?? user;
          }
        } catch (e) {
          debugPrint('No se pudo subir la foto de perfil: $e');
        }
      }

      await userProvider.startSession(user);
      registerProvider.clear();

      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('seen_welcome', true);
      return true;
    } finally {
      // El controlador vive en toda la app: limpiarlo para el próximo registro.
      imageFile = File('');
      isLoading = false;
      notifyListeners();
    }
  }

  /// El usuario con la foto ya guardada. null si no se pudo leer.
  Future<User?> _fetchUser(String id) async {
    try {
      final response = await ApiClient.get(Uri.parse(ApiConstants.user(id)));
      if (response.statusCode != 200) return null;
      return User.fromJson(jsonDecode(response.body) as Map<String, dynamic>);
    } catch (e) {
      debugPrint('No se pudo leer el usuario tras subir la foto: $e');
      return null;
    }
  }
}
