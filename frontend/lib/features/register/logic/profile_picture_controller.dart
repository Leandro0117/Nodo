import 'dart:io';
import 'dart:convert';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:nodo/core/constants/api_constants.dart';
import 'package:nodo/core/services/api_client.dart';
import 'package:nodo/shared/providers/register_provider.dart';
import 'package:mime/mime.dart';
import 'package:path/path.dart' as path;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:provider/provider.dart';
// import 'package:nodo/shared/providers/user_provider.dart';
// import 'package:mime/mime.dart';

class ProfilePictureController extends ChangeNotifier {
  bool acceptedTerms = false;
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

  /// Enviar URL de la imagen al backend
  Future<void> sendImageToBackend(String id, String urlFoto) async {
    debugPrint("Enviando URL de imagen al backend para el usuario: $id");
    final String apiUrl = ApiConstants.user(id);
    try {
      final response = await ApiClient.put(
        Uri.parse(apiUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'profilePhoto': urlFoto}),
      );

      if (response.statusCode != 200) {
        debugPrint('Error al actualizar imagen: ${response.body}');
      }
    } catch (e) {
      debugPrint('Excepción al enviar imagen: $e');
    }
  }

  /// Confirmar acción final del registro
  Future<bool> confirm(BuildContext context) async {
    if (!acceptedTerms || isLoading) return false;

    isLoading = true;
    notifyListeners();

    try {
      final registerProvider =
          Provider.of<RegisterProvider>(context, listen: false);
      final id = registerProvider.id;
      if (id == null) throw Exception('ID de usuario no encontrado');
      // La cuenta ya está creada en este punto: si la foto falla, el registro
      // sigue y el usuario puede subirla luego desde su perfil.
      if (imageFile.path.isNotEmpty && await imageFile.exists()) {
        try {
          final urlFoto = await uploadProfileImage(id, imageFile);
          await sendImageToBackend(id, urlFoto);
        } catch (e) {
          debugPrint('No se pudo subir la foto de perfil: $e');
        }
      }
      /*
      final urlImagen = imageFile != null
          ? await subirImagenAFirebase(imageFile!, id)
          : "https://firebasestorage.googleapis.com/v0/b/nodo-b1ff4.firebasestorage.app/o/perfiles%2FiconNodoBlue.png?alt=media&token=22b11580-c0ac-403e-89e3-5f09cc5cd25c";

      await enviarImagenAlBackend(id, urlImagen);
      */
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('seen_welcome', true);

      return true;
    } catch (e) {
      debugPrint('Error en confirmar: $e');
      return false;
    } finally {
      isLoading = false;
      notifyListeners();
    }
  }

  /// Actualizar el estado de aceptación de términos
  void toggleAccepted(bool? value) {
    acceptedTerms = value ?? false;
    notifyListeners();
  }
}
