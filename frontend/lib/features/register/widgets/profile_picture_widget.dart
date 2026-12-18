import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:nodo/core/theme/app_theme.dart';
import 'package:nodo/features/register/logic/profile_picture_controller.dart';
import 'package:nodo/shared/widgets/elevated_button_widget.dart';
import 'package:provider/provider.dart';

/// Paso 3 del registro: la cuenta ya existe y la foto es opcional. Al
/// terminar, el usuario entra directo a la app.
class ProfilePictureWidget extends StatelessWidget {
  const ProfilePictureWidget({super.key, required this.onContinue});
  final VoidCallback onContinue;

  Future<void> _finish(BuildContext context, {bool skipPhoto = false}) async {
    final controller = context.read<ProfilePictureController>();
    final success = await controller.confirm(context, skipPhoto: skipPhoto);
    if (!context.mounted) return;
    if (success) {
      onContinue();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
              'No encontramos tu cuenta recién creada. Inicia sesión para continuar.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = Provider.of<ProfilePictureController>(context);
    final hasImage = controller.imageFile.path.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Text(
            'Personalización y Configuración',
            style: AppTypography.title.copyWith(color: AppColors.blue),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 5.h),
          Text(
            'Tu foto de perfil es importante para generar confianza con los clientes. '
            'Asegúrate de subir una imagen clara y profesional.',
            style: AppTypography.label.copyWith(color: AppColors.blue),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 24),
          GestureDetector(
            onTap: controller.isLoading ? null : controller.pickImage,
            child: Stack(
              alignment: Alignment.bottomRight,
              children: [
                CircleAvatar(
                  radius: 60,
                  backgroundImage:
                      hasImage ? FileImage(controller.imageFile) : null,
                  backgroundColor: Colors.grey.shade400.withValues(alpha: 0.4),
                  child: hasImage
                      ? null
                      : Icon(Icons.person, size: 60, color: Colors.white),
                ),
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: CircleAvatar(
                    radius: 16,
                    backgroundColor: Colors.white,
                    child: Icon(Icons.edit,
                        size: 18, color: Colors.orange.shade700),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          CustomElevatedButton(
            text: hasImage ? 'Guardar y entrar' : 'Entrar a Nodo',
            loading: controller.isLoading,
            onPressed: controller.isLoading ? null : () => _finish(context),
          ),
          if (hasImage && !controller.isLoading)
            TextButton(
              onPressed: () => _finish(context, skipPhoto: true),
              child: Text(
                'Omitir la foto por ahora',
                style: AppTypography.caption.copyWith(color: AppColors.orange),
              ),
            ),
        ],
      ),
    );
  }
}
