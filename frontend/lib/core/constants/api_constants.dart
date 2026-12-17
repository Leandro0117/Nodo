import 'package:flutter_dotenv/flutter_dotenv.dart';

class ApiConstants {
  static String get baseUrl => dotenv.env['API_BASE_URL']!;

  /// Converts the HTTP base URL to its WebSocket equivalent.
  /// e.g. http://10.0.2.2:3001/api → ws://10.0.2.2:3001
  static String get _wsBase => baseUrl
      .replaceFirst('https://', 'wss://')
      .replaceFirst('http://', 'ws://')
      .replaceAll(RegExp(r'/api/?$'), '');

  static String chatWsUrl(String conversationId) =>
      '$_wsBase/chat?conversationId=$conversationId';

  // Auth
  static String get login => "$baseUrl/login";
  static String get resetPassword => "$baseUrl/resetPassword";
  // POST guarda el token FCM, DELETE lo elimina.
  static String get token => "$baseUrl/token";

  // Usuarios
  static String user([String? id]) =>
      id == null ? "$baseUrl/user" : "$baseUrl/user/$id";
  // Antes de enviar el SMS del registro: ¿cédula, correo y celular libres?
  static String get userAvailability => "$baseUrl/user/availability";
  // Irreversible: bloquea la cuenta y borra sus datos personales.
  static String deactivateUser(String id) => "$baseUrl/user/$id/deactivate";
  static String activateWorker(String id) => "$baseUrl/activateWorker/$id";

  // Publicaciones
  static String get posts => "$baseUrl/posts";
  static String post([String? id]) =>
      id == null ? "$baseUrl/post" : "$baseUrl/post/$id";
  static String postsForWorker(String workerId) =>
      "$baseUrl/postsForWorker/$workerId";
  static String postsByUserId(String id) => "$baseUrl/postsByUserId/$id";

  // Categorías
  static String get generalCategories => "$baseUrl/generalCategories";
  static String generalCategory([String? id]) =>
      id == null ? "$baseUrl/generalCategory" : "$baseUrl/generalCategory/$id";

  static String get specificCategories => "$baseUrl/specificCategories";
  static String specificCategory([String? id]) => id == null
      ? "$baseUrl/specificCategory"
      : "$baseUrl/specificCategory/$id";

  static String get workerCategories => "$baseUrl/workerCategories";
  static String get workerCategory => "$baseUrl/workerCategory";

  // Ubicaciones
  static String get locations => "$baseUrl/locations";

  // Postulaciones y trabajos
  static String get apply => "$baseUrl/apply";
  static String get finishJob => "$baseUrl/finishJob";
  static String get cancelJob => "$baseUrl/cancelJob";
  static String application(String id) => "$baseUrl/application/$id";
  static String applicationsByPostId(String id) =>
      "$baseUrl/applicationsByPostId/$id";
  static String applicationsByUserId(String id) =>
      "$baseUrl/applicationsByUserId/$id";

  // Notificaciones
  static String notificationsByUserId(String id) =>
      "$baseUrl/notificationsByUserId/$id";

  // Reportes
  static String get report => "$baseUrl/report";

  // Chat (el WebSocket en tiempo real está en chatWsUrl)
  static String conversationByApplicationId(String applicationId) =>
      "$baseUrl/conversationByApplicationId/$applicationId";
  static String messages(String conversationId) =>
      "$baseUrl/messages/$conversationId";
  static String get message => "$baseUrl/message";

  // Reseñas
  static String get review => "$baseUrl/review";
  static String ratingsByUserId(String userId) =>
      "$baseUrl/ratingsByUserId/$userId";
  // La reseña que el usuario de la sesión dejó en ese servicio.
  static String myReview(String serviceId) => "$baseUrl/myReview/$serviceId";

  // Almacenamiento
  static String generateUploadUrl(String fileName, String contentType) =>
      "$baseUrl/generateUploadUrl"
      "?fileName=${Uri.encodeQueryComponent(fileName)}"
      "&contentType=${Uri.encodeQueryComponent(contentType)}";
}
