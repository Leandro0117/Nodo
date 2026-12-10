import 'dart:convert';
import 'package:nodo/core/constants/api_constants.dart';
import 'package:nodo/core/services/api_client.dart';

/// Conversación de una postulación. [canWrite] es false cuando la postulación
/// o la publicación ya se cerraron: el historial se ve pero no se escribe.
class ChatConversation {
  final String id;
  final bool canWrite;

  const ChatConversation({required this.id, required this.canWrite});
}

class ChatService {
  static Future<ChatConversation> getOrCreateConversation(
      String applicationId) async {
    final response = await ApiClient.get(
      Uri.parse(ApiConstants.conversationByApplicationId(applicationId)),
    );
    if (response.statusCode == 200) {
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      return ChatConversation(
        id: data['id'] as String,
        canWrite: data['canWrite'] as bool? ?? false,
      );
    }
    throw Exception('Error al obtener la conversación (${response.statusCode})');
  }

  static Future<List<Map<String, dynamic>>> getMessages(
      String conversationId) async {
    final response = await ApiClient.get(
      Uri.parse(ApiConstants.messages(conversationId)),
    );
    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List<dynamic>;
      return list.cast<Map<String, dynamic>>();
    }
    throw Exception('Error al cargar mensajes (${response.statusCode})');
  }
}
