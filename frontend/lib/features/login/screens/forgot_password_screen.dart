import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:http/http.dart' as http;
import 'package:nodo/core/constants/api_constants.dart';
import 'package:nodo/core/services/phone_auth_service.dart';
import 'package:nodo/core/theme/app_theme.dart';
import 'package:nodo/features/register/logic/register_rules.dart';
import 'package:nodo/shared/widgets/elevated_button_widget.dart';

/// Recuperar la contraseña: se demuestra que el celular de la cuenta es propio
/// con un código SMS (igual que en el registro) y se elige una nueva. Cambiarla
/// cierra la sesión en todos los dispositivos.
class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _phoneAuth = PhoneAuthService();
  final _phoneController = TextEditingController();
  final _codeController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  bool _obscurePassword = true;
  bool _obscureConfirm = true;
  bool _isLoading = false;
  bool _codeSent = false;

  /// Android a veces lee el SMS solo: entonces el token llega sin escribir el código.
  String? _autoVerifiedToken;

  @override
  void dispose() {
    _phoneController.dispose();
    _codeController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _sendCode() async {
    final phone = _phoneController.text.replaceAll(RegExp(r'\D'), '');
    if (!RegExp(r'^3\d{9}$').hasMatch(phone)) {
      _showSnack('Escribe el celular de tu cuenta: 10 dígitos que empiezan por 3.');
      return;
    }

    setState(() => _isLoading = true);
    try {
      await _phoneAuth.sendCode(phone, onAutoVerified: (token) {
        if (mounted) setState(() => _autoVerifiedToken = token);
      });
      if (!mounted) return;
      setState(() => _codeSent = true);
      _showSnack('Te enviamos un código por SMS.');
    } catch (e) {
      if (mounted) _showSnack(PhoneAuthService.friendlyError(e));
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _submit() async {
    final code = _codeController.text.trim();
    // Recortada, igual que en el registro y el login.
    final password = _passwordController.text.trim();
    final confirm = _confirmPasswordController.text.trim();

    if (_autoVerifiedToken == null && code.length != 6) {
      _showSnack('Escribe el código de 6 dígitos que te llegó por SMS.');
      return;
    }
    // Mismas reglas que en el registro (y que valida el backend).
    final passwordError = RegisterRules.password(password);
    if (passwordError != null) {
      _showSnack(passwordError);
      return;
    }
    if (password != confirm) {
      _showSnack('Las contraseñas no coinciden.');
      return;
    }

    setState(() => _isLoading = true);

    String idToken;
    try {
      idToken = _autoVerifiedToken ?? await _phoneAuth.verifyCode(code);
    } catch (e) {
      if (mounted) {
        _showSnack(PhoneAuthService.friendlyError(e));
        setState(() => _isLoading = false);
      }
      return;
    }

    try {
      final response = await http
          .post(
            Uri.parse(ApiConstants.resetPassword),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'phoneIdToken': idToken, 'newPassword': password}),
          )
          .timeout(const Duration(seconds: 10));

      if (!mounted) return;

      switch (response.statusCode) {
        case 200:
          _showSnack('Contraseña actualizada. Inicia sesión con la nueva.');
          Navigator.of(context).pop();
        case 404:
          _showSnack('No hay ninguna cuenta activa con ese celular.');
        case 401:
          _autoVerifiedToken = null;
          _showSnack('El código venció. Pide uno nuevo.');
        case 429:
          _showSnack('Demasiados intentos. Espera 15 minutos e inténtalo de nuevo.');
        default:
          _showSnack('No pudimos actualizar la contraseña. Intenta de nuevo.');
      }
    } catch (_) {
      if (mounted) _showSnack('No se pudo conectar con el servidor.');
    } finally {
      // La sesión de Firebase solo servía para probar que el celular es propio.
      _phoneAuth.signOut().catchError((_) {});
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showSnack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SingleChildScrollView(
        child: Column(
          children: [
            SizedBox(
              height: 180.h,
              child: Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(horizontal: 20.w),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.blue,
                  borderRadius: BorderRadius.only(
                    bottomRight: Radius.circular(100),
                  ),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SizedBox(height: 30.h),
                    Icon(Icons.lock_reset, size: 48.h, color: AppColors.white),
                    SizedBox(height: 12.h),
                    Text(
                      'Restablecer contraseña',
                      style: AppTypography.title.copyWith(color: AppColors.white),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: 30.w, vertical: 32.h),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _codeSent
                        ? 'Escribe el código que te llegó por SMS y tu nueva contraseña.'
                        : 'Te enviaremos un código por SMS al celular de tu cuenta para confirmar que eres tú.',
                    style: AppTypography.body.copyWith(color: AppColors.blue),
                    textAlign: TextAlign.center,
                  ),
                  SizedBox(height: 24.h),
                  TextField(
                    controller: _phoneController,
                    enabled: !_codeSent,
                    keyboardType: TextInputType.phone,
                    inputFormatters: [
                      FilteringTextInputFormatter.digitsOnly,
                      LengthLimitingTextInputFormatter(10),
                    ],
                    decoration: const InputDecoration(labelText: 'Celular'),
                  ),
                  if (!_codeSent) ...[
                    SizedBox(height: 32.h),
                    CustomElevatedButton(
                      text: 'Enviar código',
                      loading: _isLoading,
                      onPressed: _isLoading ? null : _sendCode,
                    ),
                  ] else ...[
                    SizedBox(height: 14.h),
                    if (_autoVerifiedToken == null)
                      TextField(
                        controller: _codeController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(6),
                        ],
                        decoration:
                            const InputDecoration(labelText: 'Código de 6 dígitos'),
                      )
                    else
                      Text(
                        'Celular verificado automáticamente.',
                        style: AppTypography.body.copyWith(color: AppColors.blue),
                      ),
                    SizedBox(height: 14.h),
                    _buildPasswordField(
                      controller: _passwordController,
                      label: 'Nueva contraseña',
                      obscure: _obscurePassword,
                      onToggle: () => setState(() => _obscurePassword = !_obscurePassword),
                    ),
                    SizedBox(height: 14.h),
                    _buildPasswordField(
                      controller: _confirmPasswordController,
                      label: 'Confirmar contraseña',
                      obscure: _obscureConfirm,
                      onToggle: () => setState(() => _obscureConfirm = !_obscureConfirm),
                    ),
                    SizedBox(height: 32.h),
                    CustomElevatedButton(
                      text: 'Restablecer contraseña',
                      loading: _isLoading,
                      onPressed: _isLoading ? null : _submit,
                    ),
                    TextButton(
                      onPressed: _isLoading
                          ? null
                          : () => setState(() {
                                _codeSent = false;
                                _autoVerifiedToken = null;
                                _codeController.clear();
                              }),
                      child: Text(
                        'Cambiar el número o pedir otro código',
                        style: AppTypography.body.copyWith(color: AppColors.blue),
                      ),
                    ),
                  ],
                  SizedBox(height: 16.h),
                  Center(
                    child: TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'Volver al inicio de sesión',
                        style: AppTypography.body.copyWith(color: AppColors.orange),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPasswordField({
    required TextEditingController controller,
    required String label,
    required bool obscure,
    required VoidCallback onToggle,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      decoration: InputDecoration(
        labelText: label,
        suffixIcon: IconButton(
          icon: Icon(
            obscure ? Icons.visibility_off : Icons.visibility,
            color: AppColors.grey,
          ),
          onPressed: onToggle,
        ),
      ),
    );
  }
}
