/// Reglas del formulario de registro. Son las mismas que aplica el backend
/// (backend/utils/registerValidation.js): si cambias una, cambia la otra.
class RegisterRules {
  RegisterRules._();

  static const int minAge = 18;
  static const int nameMax = 50;
  static const int descriptionMax = 500;
  static const int passwordMax = 72;

  static final _name = RegExp(r"^[a-zA-ZáéíóúÁÉÍÓÚüÜñÑ\s]+$");
  static final _dni = RegExp(r'^\d{6,10}$');
  static final _email = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]{2,}$');
  static final _phone = RegExp(r'^3\d{9}$');

  static const passwordHint =
      'Debe tener mínimo 8 caracteres, combinar letras mayúsculas, minúsculas, números y símbolos.';

  static String? name(String? value, {bool required = true}) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return required ? 'Este campo es obligatorio' : null;
    if (v.length > nameMax) return 'Máximo $nameMax caracteres';
    if (!_name.hasMatch(v)) return 'Solo se permiten letras';
    return null;
  }

  static String? dni(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Este campo es obligatorio';
    if (!_dni.hasMatch(v)) return 'La cédula debe tener entre 6 y 10 dígitos';
    return null;
  }

  static String? email(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Este campo es obligatorio';
    if (v.length > 254 || !_email.hasMatch(v)) {
      return 'Ingresa un correo electrónico válido';
    }
    return null;
  }

  static String? phone(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Este campo es obligatorio';
    if (!_phone.hasMatch(v)) {
      return 'Ingresa un celular de 10 dígitos que empiece por 3';
    }
    return null;
  }

  static String? password(String? value) {
    final v = value ?? '';
    if (v.isEmpty) return 'Este campo es obligatorio';
    if (v.length < 8) return 'Mínimo 8 caracteres';
    if (v.length > passwordMax) return 'Máximo $passwordMax caracteres';
    if (!RegExp(r'[a-z]').hasMatch(v) || !RegExp(r'[A-Z]').hasMatch(v)) {
      return 'Combina mayúsculas y minúsculas';
    }
    if (!RegExp(r'\d').hasMatch(v)) return 'Incluye al menos un número';
    if (!RegExp(r'[^A-Za-z0-9]').hasMatch(v)) {
      return 'Incluye al menos un símbolo';
    }
    return null;
  }

  /// Cuántas de las 5 reglas cumple la contraseña (para el indicador de fuerza).
  static int passwordScore(String value) {
    final v = value.trim();
    return [
      v.length >= 8,
      RegExp(r'[a-z]').hasMatch(v),
      RegExp(r'[A-Z]').hasMatch(v),
      RegExp(r'\d').hasMatch(v),
      RegExp(r'[^A-Za-z0-9]').hasMatch(v),
    ].where((ok) => ok).length;
  }

  static String? description(String? value) {
    final v = value?.trim() ?? '';
    if (v.isEmpty) return 'Este campo es obligatorio';
    if (v.length > descriptionMax) return 'Máximo $descriptionMax caracteres';
    return null;
  }

  /// Fecha más reciente que se puede elegir: hoy hace [minAge] años.
  static DateTime latestBirthDate([DateTime? today]) {
    final now = today ?? DateTime.now();
    return DateTime(now.year - minAge, now.month, now.day);
  }

  static String? birthDate(DateTime? value) {
    if (value == null) return 'Por favor selecciona una fecha';
    if (value.isAfter(latestBirthDate())) {
      return 'Debes tener al menos $minAge años para registrarte';
    }
    return null;
  }
}
