import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:http/http.dart' as http;
import 'package:nodo/core/services/api_client.dart';
import 'package:provider/provider.dart';
import 'package:nodo/core/constants/api_constants.dart';
import 'package:nodo/core/theme/app_theme.dart';
import 'package:nodo/core/utils/debug_log.dart';
import 'package:nodo/features/register/logic/registration_form.dart';
import 'package:nodo/models/user.dart';
import 'package:nodo/shared/providers/register_provider.dart';

/// Registro en dos pasos:
/// 1. [prepareRegistration] valida el formulario, confirma con el backend que
///    la cédula, el correo y el celular estén libres, y guarda los datos.
/// 2. [createAccount] crea la cuenta cuando el celular ya fue verificado por
///    SMS. Así nunca existen cuentas con un celular sin confirmar.
class RegisterController extends ChangeNotifier {
  static const _connectionError =
      'No pudimos conectar con el servidor. Verifica tu conexión e inténtalo de nuevo.';

  /// Sin esto, una petición sin respuesta deja el botón cargando para siempre.
  static const _requestTimeout = Duration(seconds: 20);

  /// Solo para pruebas: SKIP_PHONE_VERIFICATION=true en el .env de la app
  /// salta el código SMS y crea la cuenta sin token. Nunca aplica en release,
  /// y el backend lo rechaza salvo que tenga DEV_SKIP_PHONE_VERIFICATION=true.
  static bool get skipPhoneVerification =>
      kDebugMode && dotenv.env['SKIP_PHONE_VERIFICATION'] == 'true';

  bool _isLoading = false;
  bool get isLoading => _isLoading;

  Map<String, dynamic>? _pendingUser;

  /// Celular pendiente de verificar (10 dígitos), para el paso del código.
  String? get pendingPhone => _pendingUser?['phone'] as String?;

  /// Recorta la respuesta del backend para que el log sea legible.
  String _resumen(http.Response r) {
    final body = r.body.length > 300 ? '${r.body.substring(0, 300)}…' : r.body;
    return '${r.statusCode} · $body';
  }

  void _setLoading(bool value) {
    _isLoading = value;
    notifyListeners();
  }

  /// Paso 1: con el formulario ya validado en pantalla, revisa en el backend
  /// que los datos sean válidos y estén libres, y avanza al código.
  Future<void> prepareRegistration(
    BuildContext context, {
    required RegistrationForm form,
    required VoidCallback onContinue,
  }) async {
    logPaso('Paso 1', 'Preparando el registro');
    final user = form.toJson();

    _setLoading(true);
    try {
      logPaso('Paso 1', 'API configurada: ${ApiConstants.baseUrl}');
      logPaso('Paso 1', 'Consultando disponibilidad → POST ${ApiConstants.userAvailability} '
          '· celular ${enmascarar(form.phone)} · correo ${enmascarar(form.email)} · '
          'cédula ${enmascarar(form.dni, visibles: 2)}');
      // Antes de gastar un SMS, confirmar que los datos son válidos y que el
      // registro no va a chocar con una cuenta existente. La contraseña no
      // viaja en esta consulta.
      final response = await ApiClient.post(
        Uri.parse(ApiConstants.userAvailability),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode(Map.of(user)..remove("password")),
      ).timeout(_requestTimeout);
      logPaso('Paso 1', 'Respuesta de checkAvailability: ${_resumen(response)}');
      if (!context.mounted) {
        logPaso('Paso 1', '✗ La pantalla se cerró antes de recibir la respuesta');
        return;
      }

      if (response.statusCode == 200) {
        _pendingUser = user;
        logPaso('Paso 1', '✓ Datos libres. Avanzando a la verificación del celular');
        onContinue();
      } else {
        if (response.statusCode == 404) {
          logPaso('Paso 1', '✗ 404: el backend no tiene /user/availability. '
              '¿Aplicaste el parche en el backend y lo reiniciaste?');
        }
        logPaso('Paso 1', '✗ Se muestra: "${_friendlyRegisterError(response)}"');
        _showError(context, _friendlyRegisterError(response));
      }
    } catch (e, stack) {
      logPaso('Paso 1', '✗ Excepción (sin respuesta del backend): $e');
      logPaso('Paso 1', 'Revisa que el backend esté corriendo y que API_BASE_URL apunte a él');
      debugPrint('$stack');
      if (context.mounted) _showError(context, _exceptionMessage(e));
    } finally {
      _setLoading(false);
    }
  }

  /// Paso 2: crea la cuenta con el token que prueba que el celular es del usuario.
  Future<bool> createAccount(
    BuildContext context, {
    // null solo en desarrollo, con [skipPhoneVerification] activo.
    required String? phoneIdToken,
  }) async {
    final user = _pendingUser;
    if (user == null) {
      logPaso('Paso 2 · cuenta', '✗ No hay datos pendientes del formulario (_pendingUser es null)');
      _showError(context, 'Se perdieron los datos del registro. Vuelve a empezar.');
      return false;
    }
    logPaso('Paso 2 · cuenta', 'Creando la cuenta → POST ${ApiConstants.user()} '
        '· token ${enmascarar(phoneIdToken, visibles: 6)}');

    final registerProvider = context.read<RegisterProvider>();
    _setLoading(true);
    try {
      final response = await ApiClient.post(
        Uri.parse(ApiConstants.user()),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          ...user,
          if (phoneIdToken != null) "phoneIdToken": phoneIdToken,
        }),
      ).timeout(_requestTimeout);
      logPaso('Paso 2 · cuenta', 'Respuesta de createUser: ${_resumen(response)}');
      if (!context.mounted) return false;

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body);
        final created = User.fromJson(body['user'] as Map<String, dynamic>);
        // Sesión ya abierta: sirve para subir la foto y para entrar a la app
        // al terminar, sin pasar por el login.
        ApiClient.setToken(body['token'] as String?);
        registerProvider.setRegisteredUser(created);
        logPaso('Paso 2 · cuenta', '✓ Cuenta creada con id ${created.id}');
        _pendingUser = null;
        return true;
      }

      if (response.statusCode == 401) {
        logPaso('Paso 2 · cuenta', '✗ 401: el backend rechazó el token. Compara el proyecto de '
            'Firebase de la app (log "SMS") con el del backend (log "[firebase]")');
      }
      logPaso('Paso 2 · cuenta', '✗ Se muestra: "${_friendlyRegisterError(response)}"');
      _showError(context, _friendlyRegisterError(response));
      return false;
    } catch (e, stack) {
      logPaso('Paso 2 · cuenta', '✗ Excepción (sin respuesta del backend): $e');
      debugPrint('$stack');
      if (context.mounted) _showError(context, _exceptionMessage(e));
      return false;
    } finally {
      _setLoading(false);
    }
  }

  void _showError(BuildContext context, String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), backgroundColor: AppColors.error),
    );
  }

  String _friendlyRegisterError(http.Response response) {
    switch (response.statusCode) {
      case 409:
        return 'Ya existe una cuenta con esa cédula, correo o teléfono.';
      case 401:
        return 'No pudimos confirmar tu número. Pide un código nuevo e inténtalo otra vez.';
      case 400:
        // Si el backend dice qué campo falló (VALIDATION_ERROR), mostrarlo.
        return _serverMessage(response, 'VALIDATION_ERROR') ??
            'Revisa los datos del formulario: hay campos inválidos o incompletos.';
      case 429:
        // El backend dice cuánto esperar según la ruta.
        return _serverMessage(response, 'TOO_MANY_REQUESTS') ??
            'Demasiados intentos. Espera unos minutos e inténtalo de nuevo.';
      case 404:
        // En producción no debería pasar: es una URL mal configurada.
        return kDebugMode
            ? 'El servidor no tiene esta ruta (404). Revisa que API_BASE_URL '
                'termine en /api: ${ApiConstants.baseUrl}'
            : 'No pudimos completar el registro. Actualiza la app e inténtalo de nuevo.';
      default:
        if (response.statusCode >= 500) {
          return 'El servidor tuvo un problema. Intenta de nuevo en unos minutos.';
        }
        return 'No pudimos completar el registro. Intenta de nuevo en unos minutos.';
    }
  }

  /// Error sin respuesta del backend: se tardó demasiado o no hubo conexión.
  String _exceptionMessage(Object error) {
    if (error is TimeoutException) {
      return 'El servidor tardó demasiado en responder. Intenta de nuevo.';
    }
    return _connectionError;
  }

  /// El mensaje en español del backend, si la respuesta trae ese [code].
  String? _serverMessage(http.Response response, String code) {
    try {
      final body = jsonDecode(response.body);
      if (body is Map && body['code'] == code) {
        return body['message'] as String?;
      }
    } catch (_) {}
    return null;
  }
}
