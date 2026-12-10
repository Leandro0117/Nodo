import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:nodo/core/constants/api_constants.dart';
import 'package:nodo/core/services/api_client.dart';

class RatingService {
  /// Califica a la otra parte del servicio [serviceId]. Quién califica y a
  /// quién lo decide el backend con la sesión: el trabajador al cliente y el
  /// cliente al trabajador.
  static Future<void> submitRating({
    required String serviceId,
    required int score,
    String? comment,
  }) async {
    final response = await ApiClient.post(
      Uri.parse(ApiConstants.review),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'serviceId': serviceId,
        'score': score,
        if (comment != null && comment.isNotEmpty) 'comment': comment,
      }),
    );
    if (response.statusCode == 409) {
      throw Exception('Ya calificaste este servicio.');
    }
    if (response.statusCode != 200 && response.statusCode != 201) {
      debugPrint('❌ Error al enviar calificación: ${response.body}');
      throw Exception('Error al enviar calificación (${response.statusCode})');
    }
    debugPrint('✅ Calificación enviada');
  }

  /// Devuelve las calificaciones de un usuario separadas por rol.
  /// Estructura: `{ asWorker: { avg, count }, asClient: { avg, count } }`
  static Future<Map<String, dynamic>?> getUserRatings(String userId) async {
    try {
      final response = await ApiClient.get(
        Uri.parse(ApiConstants.ratingsByUserId(userId)),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('⚠️ No se pudieron cargar calificaciones del usuario: $e');
      return null;
    }
  }

  /// La calificación que el usuario de la sesión dejó en [serviceId], o null
  /// si todavía no calificó.
  static Future<Map<String, dynamic>?> getMyRating(String serviceId) async {
    try {
      final response = await ApiClient.get(
        Uri.parse(ApiConstants.myReview(serviceId)),
      );
      if (response.statusCode == 200) {
        return jsonDecode(response.body) as Map<String, dynamic>;
      }
      return null;
    } catch (e) {
      debugPrint('⚠️ No se pudo cargar calificación previa: $e');
      return null;
    }
  }
}
