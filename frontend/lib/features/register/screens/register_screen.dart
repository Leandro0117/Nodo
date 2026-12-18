import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:nodo/features/register/widgets/form_widget.dart';
import 'package:nodo/features/register/widgets/validation_widget.dart';
import 'package:nodo/features/register/widgets/profile_picture_widget.dart';
import 'package:nodo/features/login/screens/login_screen.dart';
import 'package:nodo/core/theme/app_theme.dart';
import 'package:nodo/core/utils/debug_log.dart';
import 'package:nodo/features/register/logic/profile_picture_controller.dart';
import 'package:provider/provider.dart';

class RegisterScreen extends StatefulWidget {
  final String? initialUserType;

  const RegisterScreen({super.key, this.initialUserType});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  int currentStep = 0;

  static const _pasos = ['formulario', 'código SMS', 'foto de perfil', 'fin'];

  String _nombrePaso(int i) => i < _pasos.length ? _pasos[i] : 'fin';

  void nextStep() {
    logPaso('Pantalla', 'Paso ${currentStep + 1} (${_nombrePaso(currentStep)}) → '
        'paso ${currentStep + 2} (${_nombrePaso(currentStep + 1)})');
    // Terminó: la sesión ya está abierta, así que entra directo a la app.
    // Se limpia todo el stack (bienvenida, login, registro) como en el login.
    if (currentStep >= 2) {
      Navigator.pushNamedAndRemoveUntil(context, '/home', (route) => false);
      return;
    }
    setState(() {
      currentStep++;
    });
  }

  /// "Atrás" en el paso de la foto: la cuenta ya existe, así que no se puede
  /// volver al formulario. Se ofrece entrar sin foto o quedarse.
  Future<void> _confirmLeavePhotoStep() async {
    final controller = context.read<ProfilePictureController>();
    if (controller.isLoading) return;
    final enter = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Tu cuenta ya está creada'),
        content: const Text(
            '¿Quieres entrar a Nodo sin foto de perfil? Puedes agregarla después desde tu perfil.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Quedarme'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Entrar sin foto'),
          ),
        ],
      ),
    );
    if (enter != true || !mounted) return;
    final ok = await controller.confirm(context, skipPhoto: true);
    if (ok && mounted) nextStep();
  }

  /// Del código SMS al formulario, con los campos tal como quedaron.
  void backToForm() {
    logPaso('Pantalla', 'Paso 2 (código SMS) → paso 1 (formulario) para corregir datos');
    setState(() => currentStep = 0);
  }

  /// Los pasos 2 y 3 se construyen solo cuando toca: el del código envía el
  /// SMS apenas aparece.
  Widget getStepWidget() {
    switch (currentStep) {
      case 1:
        return ValidationWidget(onContinue: nextStep, onBack: backToForm);
      case 2:
        return ProfilePictureWidget(onContinue: nextStep);
      default:
        return const SizedBox();
    }
  }

  @override
  Widget build(BuildContext context) {
    // "Atrás" (flecha o botón del sistema) solo sale del registro desde el
    // formulario. En el código regresa al formulario; en la foto, la cuenta
    // ya existe y se pregunta si entrar sin foto.
    return PopScope(
      canPop: currentStep == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (currentStep == 1) backToForm();
        if (currentStep == 2) _confirmLeavePhotoStep();
      },
      child: _buildScaffold(context),
    );
  }

  Widget _buildScaffold(BuildContext context) {
    return Scaffold(
      // Fondo gris muy claro para que resalten las tarjetas del formulario.
      backgroundColor: const Color(0xFFF4F6F8),
      appBar: AppBar(
        backgroundColor: AppColors.white,
        surfaceTintColor: AppColors.white,
        foregroundColor: AppColors.blue,
        elevation: 0,
        scrolledUnderElevation: 0,
        toolbarHeight: 60.h,
        centerTitle: true,
        // Con la cuenta ya creada no hay a dónde volver.
        automaticallyImplyLeading: currentStep != 2,
        title: Image.asset(
          'assets/icons/iconNodoBlue.png',
          height: 34.h,
          fit: BoxFit.contain,
          semanticLabel: 'Nodo',
        ),
        actions: [
          if (currentStep < 2)
            TextButton(
              onPressed: () {
                Navigator.pushReplacement(
                  context,
                  MaterialPageRoute(builder: (_) => const LoginScreen()),
                );
              },
              style: TextButton.styleFrom(foregroundColor: AppColors.orange),
              child: Text(
                'Ya tengo cuenta',
                style: AppTypography.label.copyWith(
                  color: AppColors.orange,
                  fontFamily: 'GothamMedium',
                ),
              ),
            ),
        ],
      ),
      body: Stack(
        children: [
          // El formulario sigue montado (solo oculto) mientras se verifica
          // el celular, para que al volver conserve todo lo escrito.
          Positioned.fill(
            child: Offstage(
              offstage: currentStep != 0,
              child: TickerMode(
                enabled: currentStep == 0,
                child: FormWidget(
                  onContinue: nextStep,
                  initialUserType: widget.initialUserType,
                ),
              ),
            ),
          ),
          if (currentStep > 0)
            Positioned.fill(
              child: ColoredBox(
                color: AppColors.white,
                child: getStepWidget(),
              ),
            ),
        ],
      ),
    );
  }
}
