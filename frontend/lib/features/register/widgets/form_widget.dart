import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:intl/intl.dart';
import 'package:nodo/core/theme/app_theme.dart';
import 'package:nodo/core/utils/debug_log.dart';
import 'package:nodo/features/register/logic/register_controller.dart';
import 'package:nodo/features/register/logic/register_rules.dart';
import 'package:nodo/features/register/logic/registration_form.dart';
import 'package:nodo/models/categorie.dart';
import 'package:nodo/models/location.dart';
import 'package:nodo/shared/providers/general_category_provider.dart';
import 'package:nodo/shared/providers/location_provider.dart';
import 'package:nodo/shared/widgets/elevated_button_widget.dart';
import 'package:nodo/shared/widgets/multi_select_dropdown.dart';
import 'package:nodo/shared/widgets/password_form_field.dart';
import 'package:nodo/shared/widgets/searchable_dropdown_field.dart';
import 'package:provider/provider.dart';

/// Paso 1 del registro: un solo formulario con los datos agrupados en
/// tarjetas, una barra de avance arriba y el botón siempre visible abajo.
class FormWidget extends StatefulWidget {
  final VoidCallback onContinue;
  final String? initialUserType;

  const FormWidget({
    super.key,
    required this.onContinue,
    this.initialUserType,
  });

  @override
  State<FormWidget> createState() => _FormWidgetState();
}

class _FormWidgetState extends State<FormWidget> {
  String? selectedUserType;
  DateTime? selectedDate;
  final _formKey = GlobalKey<FormState>();
  bool _obscurePasswords = true;
  bool _acceptedTerms = false;

  final TextEditingController nameController = TextEditingController();
  final TextEditingController lastName1Controller = TextEditingController();
  final TextEditingController lastName2Controller = TextEditingController();
  final TextEditingController idController = TextEditingController();
  final TextEditingController phoneController = TextEditingController();
  final TextEditingController dateController = TextEditingController();
  final TextEditingController locationController = TextEditingController();
  final TextEditingController descriptionController = TextEditingController();
  final TextEditingController passwordController = TextEditingController();
  final TextEditingController confirmPasswordController =
      TextEditingController();
  final TextEditingController emailController = TextEditingController();

  List<String> selectedCategories = [];

  bool get _isWorker => selectedUserType == "trabajador";

  @override
  void initState() {
    super.initState();
    selectedUserType = widget.initialUserType;
  }

  @override
  void dispose() {
    for (final controller in [
      nameController,
      lastName1Controller,
      lastName2Controller,
      idController,
      phoneController,
      dateController,
      locationController,
      descriptionController,
      passwordController,
      confirmPasswordController,
      emailController,
    ]) {
      controller.dispose();
    }
    super.dispose();
  }

  /// Los datos del formulario ya validado, recortados, para el backend.
  RegistrationForm _buildForm() => RegistrationForm(
        firstName: nameController.text.trim(),
        lastName: lastName1Controller.text.trim(),
        secondLastName: lastName2Controller.text.trim(),
        dni: idController.text.trim(),
        email: emailController.text.trim(),
        phone: phoneController.text.trim(),
        birthDate: dateController.text.trim(),
        password: passwordController.text.trim(),
        isWorker: _isWorker,
        location: locationController.text.trim(),
        description: descriptionController.text.trim(),
        categoryIds: List.of(selectedCategories),
        acceptedTerms: _acceptedTerms,
      );

  // ── Avance ─────────────────────────────────────────────────────────────
  // Una tarjeta está lista cuando todos sus campos pasan las mismas reglas
  // que se validan al enviar; la barra cuenta campos listos.

  bool get _roleDone => selectedUserType != null;

  List<bool> get _basicChecks => [
        RegisterRules.name(nameController.text) == null,
        RegisterRules.name(lastName1Controller.text) == null,
        RegisterRules.dni(idController.text) == null,
      ];

  List<bool> get _contactChecks => [
        RegisterRules.email(emailController.text) == null,
        RegisterRules.phone(phoneController.text) == null,
        RegisterRules.birthDate(selectedDate) == null,
        RegisterRules.password(passwordController.text.trim()) == null,
        confirmPasswordController.text.isNotEmpty &&
            confirmPasswordController.text == passwordController.text,
      ];

  List<bool> get _workerChecks => [
        selectedCategories.isNotEmpty,
        locationController.text.trim().isNotEmpty,
        RegisterRules.description(descriptionController.text) == null,
      ];

  double get _progress {
    final checks = [
      _roleDone,
      ..._basicChecks,
      ..._contactChecks,
      if (_isWorker) ..._workerChecks,
      _acceptedTerms,
    ];
    return checks.where((ok) => ok).length / checks.length;
  }

  Future<void> _submit() async {
    logPaso('Formulario', 'Botón "Continuar" presionado');
    final invalid = _formKey.currentState!.validateGranularly();
    if (invalid.isNotEmpty) {
      for (final field in invalid) {
        logPaso('Formulario', '✗ Campo inválido: ${field.errorText}');
      }
      // Un error puede estar en una tarjeta plegada: desplegarla.
      var expanded = false;
      for (final field in invalid) {
        expanded = _SectionCard.expandAround(field.context) || expanded;
      }
      // Si se desplegó alguna, esperar a que termine la animación para que
      // la posición del primer error ya sea la final.
      if (expanded) {
        await Future.delayed(_SectionCardState._duration);
        if (!mounted) return;
      }
      // El error puede quedar fuera de la pantalla: llevar al primero.
      final first = invalid.first.context;
      if (first.mounted) {
        Scrollable.ensureVisible(
          first,
          duration: const Duration(milliseconds: 300),
          alignment: 0.2,
        );
      }
      return;
    }
    logPaso('Formulario', '✓ Campos válidos · tipo de usuario: $selectedUserType');
    FocusScope.of(context).unfocus();
    await context.read<RegisterController>().prepareRegistration(
          context,
          form: _buildForm(),
          onContinue: widget.onContinue,
        );
  }

  @override
  Widget build(BuildContext context) {
    final registerController = context.watch<RegisterController>();
    final horizontal = MediaQuery.of(context).size.width > 600 ? 80.0 : 16.0;

    return Form(
      key: _formKey,
      // Cualquier cambio refresca la barra de avance y los ✓ de las tarjetas.
      onChanged: () => setState(() {}),
      child: Column(
        children: [
          _ProgressHeader(progress: _progress, horizontal: horizontal),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(horizontal, 12.h, horizontal, 16.h),
              child: AutofillGroup(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _roleCard(),
                    _basicCard(),
                    _contactCard(),
                    if (_isWorker) _workerCard(context),
                    _termsField(),
                  ],
                ),
              ),
            ),
          ),
          // Botón fijo abajo: siempre a la vista, sin tener que bajar.
          Container(
            padding: EdgeInsets.fromLTRB(horizontal, 10.h, horizontal, 12.h),
            decoration: BoxDecoration(
              color: AppColors.white,
              boxShadow: [
                BoxShadow(
                  color: AppColors.black.withValues(alpha: 0.06),
                  blurRadius: 8,
                  offset: const Offset(0, -2),
                ),
              ],
            ),
            child: SafeArea(
              top: false,
              child: CustomElevatedButton(
                text: 'Continuar',
                loading: registerController.isLoading,
                onPressed: registerController.isLoading ? null : _submit,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Tarjetas ───────────────────────────────────────────────────────────

  Widget _roleCard() => _SectionCard(
        key: const ValueKey('role'),
        initiallyExpanded: true,
        title: '¿Cómo quieres usar Nodo?',
        summary: switch (selectedUserType) {
          'cliente' => 'Busco servicios',
          'trabajador' => 'Ofrezco mis servicios',
          _ => null,
        },
        subtitle: 'Podrás cambiar de rol más adelante.',
        done: _roleDone,
        child: FormField<String>(
          initialValue: selectedUserType,
          validator: (value) =>
              value == null ? 'Elige cómo quieres usar Nodo' : null,
          builder: (field) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _RoleOption(
                icon: Icons.search_rounded,
                title: 'Busco servicios',
                description:
                    'Publica lo que necesitas y elige al trabajador indicado.',
                selected: field.value == 'cliente',
                onTap: () => _selectRole(field, 'cliente'),
              ),
              SizedBox(height: 10.h),
              _RoleOption(
                icon: Icons.handyman_outlined,
                title: 'Ofrezco mis servicios',
                description:
                    'Encuentra trabajos en tus rubros y postúlate a ellos.',
                selected: field.value == 'trabajador',
                onTap: () => _selectRole(field, 'trabajador'),
              ),
              if (field.errorText != null) _FieldError(field.errorText!),
            ],
          ),
        ),
      );

  void _selectRole(FormFieldState<String> field, String role) {
    field.didChange(role);
    setState(() => selectedUserType = role);
  }

  Widget _basicCard() => _SectionCard(
        key: const ValueKey('basic'),
        title: 'Información básica',
        summary: [
          nameController.text,
          lastName1Controller.text,
          lastName2Controller.text,
        ].map((s) => s.trim()).where((s) => s.isNotEmpty).join(' '),
        subtitle: 'Tal como aparece en tu cédula.',
        done: _basicChecks.every((ok) => ok) &&
            RegisterRules.name(lastName2Controller.text, required: false) ==
                null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: nameController,
              decoration: const InputDecoration(labelText: 'Nombre(s)'),
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.givenName],
              validator: RegisterRules.name,
            ),
            const _Gap(),
            TextFormField(
              controller: lastName1Controller,
              decoration: const InputDecoration(labelText: 'Primer apellido'),
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.familyName],
              validator: RegisterRules.name,
            ),
            const _Gap(),
            TextFormField(
              controller: lastName2Controller,
              decoration: const InputDecoration(labelText: 'Segundo apellido (opcional)'),
              textCapitalization: TextCapitalization.words,
              textInputAction: TextInputAction.next,
              validator: (v) => RegisterRules.name(v, required: false),
            ),
            const _Gap(),
            TextFormField(
              controller: idController,
              decoration: const InputDecoration(labelText: 'Cédula'),
              keyboardType: TextInputType.number,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              textInputAction: TextInputAction.next,
              validator: RegisterRules.dni,
            ),
          ],
        ),
      );

  Widget _contactCard() => _SectionCard(
        key: const ValueKey('contact'),
        title: 'Contacto y seguridad',
        summary: [
          emailController.text.trim(),
          if (phoneController.text.isNotEmpty) '+57 ${phoneController.text}',
        ].where((s) => s.isNotEmpty).join(' · '),
        subtitle: 'Te enviaremos un código por SMS para confirmar tu celular.',
        done: _contactChecks.every((ok) => ok),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextFormField(
              controller: emailController,
              decoration:
                  const InputDecoration(labelText: 'Correo electrónico'),
              keyboardType: TextInputType.emailAddress,
              textInputAction: TextInputAction.next,
              autocorrect: false,
              autofillHints: const [AutofillHints.email],
              validator: RegisterRules.email,
            ),
            const _Gap(),
            TextFormField(
              controller: phoneController,
              decoration: const InputDecoration(
                labelText: 'Celular',
                prefixText: '+57 ',
              ),
              keyboardType: TextInputType.phone,
              inputFormatters: [
                FilteringTextInputFormatter.digitsOnly,
                LengthLimitingTextInputFormatter(10),
              ],
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.telephoneNumberNational],
              // Firebase envía el código por SMS: tiene que ser un celular.
              validator: RegisterRules.phone,
            ),
            const _Gap(),
            _birthDateField(),
            const _Gap(),
            PasswordFormField(
              controller: passwordController,
              labelText: 'Contraseña',
              obscureText: _obscurePasswords,
              textInputAction: TextInputAction.next,
              autofillHints: const [AutofillHints.newPassword],
              onToggleVisibility: () =>
                  setState(() => _obscurePasswords = !_obscurePasswords),
              // Se valida recortada porque así se envía (y así la compara el login).
              validator: (value) => RegisterRules.password(value?.trim()),
            ),
            _PasswordStrength(password: passwordController.text),
            const _Gap(),
            PasswordFormField(
              controller: confirmPasswordController,
              labelText: 'Confirma tu contraseña',
              obscureText: _obscurePasswords,
              textInputAction: TextInputAction.done,
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Este campo es obligatorio';
                }
                if (value != passwordController.text) {
                  return 'Las contraseñas no coinciden';
                }
                return null;
              },
            ),
          ],
        ),
      );

  Widget _workerCard(BuildContext context) {
    final categorieProvider = context.watch<GeneralCategoryProvider>();
    final locationProvider = context.watch<LocationProvider>();
    return _SectionCard(
      key: const ValueKey('worker'),
      title: 'Datos de trabajador',
      summary: [
        if (selectedCategories.isNotEmpty)
          selectedCategories.length == 1
              ? '1 rubro'
              : '${selectedCategories.length} rubros',
        locationController.text.trim(),
      ].where((s) => s.isNotEmpty).join(' · '),
      subtitle: 'Cuéntales a los clientes qué haces y dónde trabajas.',
      done: _workerChecks.every((ok) => ok),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (categorieProvider.error != null)
            _LoadError(
              message: categorieProvider.error!,
              onRetry: categorieProvider.cargarCategorias,
            ),
          FormField<List<String>>(
            initialValue: selectedCategories,
            validator: (value) => (value == null || value.isEmpty)
                ? 'Selecciona al menos un rubro'
                : null,
            builder: (field) => MultiSelectDropdown<Categorie>(
              label: 'Rubros',
              hint: 'Áreas en las que ofreces tus servicios',
              options: categorieProvider.categories,
              selectedValues: categorieProvider.categories
                  .where((c) => selectedCategories.contains(c.id))
                  .toList(),
              labelBuilder: (categoria) => categoria.name,
              errorText: field.errorText,
              onChanged: (selected) {
                final ids = selected.map((c) => c.id).toList();
                field.didChange(ids);
                setState(() => selectedCategories = ids);
              },
            ),
          ),
          const _Gap(),
          if (locationProvider.error != null)
            _LoadError(
              message: locationProvider.error!,
              onRetry: locationProvider.cargarUbicaciones,
            ),
          FormField<String>(
            initialValue: locationController.text,
            validator: (value) => (value == null || value.trim().isEmpty)
                ? 'Selecciona tu ubicación o zona de servicio'
                : null,
            builder: (field) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SearchableDropdownField<Location>(
                  label: 'Ubicación o zona de servicio',
                  icon: Icons.location_on_outlined,
                  searchHint: 'Buscar ubicación...',
                  emptyMessage: 'No se encontraron ubicaciones',
                  options: locationProvider.locations,
                  labelBuilder: (location) => location.name,
                  value: locationProvider.locations
                      .cast<Location?>()
                      .firstWhere(
                        (l) => l!.name == locationController.text,
                        orElse: () => null,
                      ),
                  onChanged: (location) {
                    field.didChange(location.name);
                    setState(() => locationController.text = location.name);
                  },
                ),
                if (field.errorText != null) _FieldError(field.errorText!),
              ],
            ),
          ),
          const _Gap(),
          TextFormField(
            controller: descriptionController,
            decoration: const InputDecoration(
              labelText: 'Descripción breve de tus servicios',
              alignLabelWithHint: true,
            ),
            textCapitalization: TextCapitalization.sentences,
            validator: RegisterRules.description,
            maxLength: RegisterRules.descriptionMax,
            minLines: 3,
            maxLines: 5,
          ),
        ],
      ),
    );
  }

  /// Los términos se aceptan aquí, antes de enviar el SMS y de crear la
  /// cuenta: nunca existe una cuenta que no los aceptó.
  Widget _termsField() => Padding(
        padding: EdgeInsets.only(top: 4.h),
        child: FormField<bool>(
          initialValue: _acceptedTerms,
          validator: (value) => value == true
              ? null
              : 'Debes aceptar los Términos y la Política de Privacidad',
          builder: (field) => _TermsCheckbox(
            value: field.value ?? false,
            errorText: field.errorText,
            onChanged: (value) {
              field.didChange(value);
              setState(() => _acceptedTerms = value);
            },
          ),
        ),
      );

  Widget _birthDateField() {
    return FormField<DateTime>(
      initialValue: selectedDate,
      validator: RegisterRules.birthDate,
      builder: (field) {
        final isEmpty = field.value == null;
        return InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: () async {
            FocusScope.of(context).unfocus();
            final picked = await showDatePicker(
              context: field.context,
              initialDate: field.value ?? DateTime(2000, 1, 1),
              firstDate: DateTime(1900),
              // Solo mayores de edad (misma regla que el backend).
              lastDate: RegisterRules.latestBirthDate(),
              helpText: 'Fecha de nacimiento',
            );
            if (picked != null) {
              field.didChange(picked);
              setState(() {
                selectedDate = picked;
                dateController.text = DateFormat('dd/MM/yyyy').format(picked);
              });
            }
          },
          child: InputDecorator(
            isEmpty: isEmpty,
            decoration: InputDecoration(
              labelText: 'Fecha de nacimiento',
              errorText: field.errorText,
              suffixIcon: const Icon(Icons.calendar_today_outlined, size: 20),
            ),
            child: Text(
              isEmpty ? '' : DateFormat('dd/MM/yyyy').format(field.value!),
              style: AppTypography.body.copyWith(color: AppColors.black),
            ),
          ),
        );
      },
    );
  }
}

// ── Piezas visuales ──────────────────────────────────────────────────────

/// Barra de avance fija arriba del formulario.
class _ProgressHeader extends StatelessWidget {
  const _ProgressHeader({required this.progress, required this.horizontal});

  final double progress;
  final double horizontal;

  @override
  Widget build(BuildContext context) {
    final percent = (progress * 100).round();
    return Padding(
      padding: EdgeInsets.fromLTRB(horizontal, 4.h, horizontal, 6.h),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Crea tu cuenta',
                style: AppTypography.title.copyWith(
                  color: AppColors.blue,
                  fontFamily: 'GothamMedium',
                  fontSize: 20,
                ),
              ),
              const Spacer(),
              Text(
                '$percent%',
                style: AppTypography.label.copyWith(color: AppColors.slateGrey),
              ),
            ],
          ),
          SizedBox(height: 8.h),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: progress),
              duration: const Duration(milliseconds: 250),
              builder: (_, value, __) => LinearProgressIndicator(
                value: value,
                minHeight: 6,
                color: AppColors.orange,
                backgroundColor: AppColors.slateGrey.withValues(alpha: 0.2),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Tarjeta colapsable de una sección del formulario, con ✓ cuando está
/// completa. Plegada, muestra un resumen de lo ingresado.
///
/// Los campos siguen montados aunque la tarjeta esté plegada: así el Form
/// los valida igual y no se pierde lo escrito.
class _SectionCard extends StatefulWidget {
  const _SectionCard({
    super.key,
    required this.title,
    required this.child,
    required this.done,
    this.subtitle,
    this.summary,
    this.initiallyExpanded = false,
  });

  final String title;
  final String? subtitle;
  final bool done;
  final Widget child;

  /// Lo que se muestra en lugar del subtítulo cuando está plegada.
  final String? summary;

  /// Si la tarjeta empieza desplegada. Solo la primera lo hace.
  final bool initiallyExpanded;

  /// Despliega la tarjeta que contiene [context], si está plegada.
  /// Devuelve true si tuvo que desplegarla.
  static bool expandAround(BuildContext context) =>
      context.findAncestorStateOfType<_SectionCardState>()?.expand() ?? false;

  @override
  State<_SectionCard> createState() => _SectionCardState();
}

class _SectionCardState extends State<_SectionCard> {
  static const _duration = Duration(milliseconds: 250);
  late bool _collapsed = !widget.initiallyExpanded;

  bool expand() {
    if (!_collapsed) return false;
    setState(() => _collapsed = false);
    return true;
  }

  void _toggle() {
    FocusScope.of(context).unfocus();
    setState(() => _collapsed = !_collapsed);
  }

  @override
  Widget build(BuildContext context) {
    final done = widget.done;
    final summary = widget.summary?.trim() ?? '';
    final caption = _collapsed && summary.isNotEmpty ? summary : widget.subtitle;

    return Container(
      margin: EdgeInsets.only(bottom: 14.h),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: done
              ? AppColors.success.withValues(alpha: 0.5)
              : AppColors.slateGrey.withValues(alpha: 0.25),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.blue.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Encabezado: tocarlo pliega o despliega la tarjeta.
          Semantics(
            button: true,
            expanded: !_collapsed,
            child: InkWell(
              onTap: _toggle,
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                    16.w, 14.h, 12.w, _collapsed ? 14.h : 0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            widget.title,
                            style: AppTypography.subtitle
                                .copyWith(color: AppColors.blue),
                          ),
                        ),
                        AnimatedSwitcher(
                          duration: const Duration(milliseconds: 200),
                          child: done
                              ? const Icon(Icons.check_circle,
                                  key: ValueKey('done'),
                                  color: AppColors.success,
                                  size: 20)
                              : const SizedBox(key: ValueKey('todo'), width: 20),
                        ),
                        SizedBox(width: 4.w),
                        AnimatedRotation(
                          turns: _collapsed ? 0 : 0.5,
                          duration: _duration,
                          child: Icon(
                            Icons.keyboard_arrow_down_rounded,
                            color: AppColors.slateGrey,
                            semanticLabel:
                                _collapsed ? 'Desplegar' : 'Plegar',
                          ),
                        ),
                      ],
                    ),
                    if (caption != null) ...[
                      SizedBox(height: 4.h),
                      Text(
                        caption,
                        maxLines: _collapsed ? 1 : null,
                        overflow: _collapsed ? TextOverflow.ellipsis : null,
                        style: AppTypography.label.copyWith(
                          color: _collapsed && summary.isNotEmpty
                              ? AppColors.black
                              : AppColors.slateGrey,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          // Plegada: altura 0, pero los campos siguen montados (sin foco
          // ni toques) para que el Form los valide.
          ClipRect(
            child: AnimatedAlign(
              alignment: Alignment.topCenter,
              heightFactor: _collapsed ? 0 : 1,
              duration: _duration,
              curve: Curves.easeInOut,
              child: ExcludeFocus(
                excluding: _collapsed,
                child: IgnorePointer(
                  ignoring: _collapsed,
                  child: ExcludeSemantics(
                    excluding: _collapsed,
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(16.w, 14.h, 16.w, 16.h),
                      child: widget.child,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _Gap extends StatelessWidget {
  const _Gap();

  @override
  Widget build(BuildContext context) => SizedBox(height: 12.h);
}

class _FieldError extends StatelessWidget {
  const _FieldError(this.message);
  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(left: 12, top: 6),
      child: Text(
        message,
        style: AppTypography.caption.copyWith(color: AppColors.error),
      ),
    );
  }
}

/// Opción de rol (cliente o trabajador) dentro de su tarjeta.
class _RoleOption extends StatelessWidget {
  const _RoleOption({
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final accent = selected ? AppColors.orange : AppColors.blue;
    return Semantics(
      button: true,
      selected: selected,
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: EdgeInsets.symmetric(horizontal: 12.w, vertical: 12.h),
          decoration: BoxDecoration(
            color: selected
                ? AppColors.orange.withValues(alpha: 0.08)
                : AppColors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? AppColors.orange : AppColors.slateGrey,
              width: selected ? 2 : 1,
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: accent.withValues(alpha: 0.12),
                child: Icon(icon, color: accent),
              ),
              SizedBox(width: 12.w),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: AppTypography.subtitle
                          .copyWith(color: AppColors.blue, fontSize: 15),
                    ),
                    SizedBox(height: 2.h),
                    Text(
                      description,
                      style: AppTypography.label
                          .copyWith(color: AppColors.slateGrey),
                    ),
                  ],
                ),
              ),
              Icon(
                selected ? Icons.check_circle : Icons.circle_outlined,
                color: selected ? AppColors.orange : AppColors.slateGrey,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Barra que muestra cuántas reglas cumple la contraseña mientras se escribe.
class _PasswordStrength extends StatelessWidget {
  const _PasswordStrength({required this.password});
  final String password;

  @override
  Widget build(BuildContext context) {
    if (password.isEmpty) {
      return Padding(
        padding: const EdgeInsets.only(left: 12, top: 6),
        child: Text(
          RegisterRules.passwordHint,
          style: AppTypography.caption.copyWith(color: AppColors.slateGrey),
        ),
      );
    }
    final score = RegisterRules.passwordScore(password);
    final (label, color) = switch (score) {
      <= 2 => ('Débil', AppColors.error),
      3 || 4 => ('Casi lista', AppColors.orange),
      _ => ('Segura', AppColors.success),
    };
    final missing = RegisterRules.password(password.trim());
    return Padding(
      padding: const EdgeInsets.only(left: 4, right: 4, top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: score / 5,
                    minHeight: 5,
                    color: color,
                    backgroundColor: AppColors.slateGrey.withValues(alpha: 0.2),
                  ),
                ),
              ),
              SizedBox(width: 10.w),
              Text(label, style: AppTypography.caption.copyWith(color: color)),
            ],
          ),
          if (missing != null) ...[
            const SizedBox(height: 4),
            Text(
              missing,
              style: AppTypography.caption.copyWith(color: AppColors.slateGrey),
            ),
          ],
        ],
      ),
    );
  }
}

/// Aviso cuando no cargaron los rubros o las ubicaciones, con "Reintentar".
/// Sin ellos el trabajador no puede completar el formulario.
class _LoadError extends StatelessWidget {
  const _LoadError({
    required this.message,
    required this.onRetry,
  });

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Icon(Icons.error_outline, color: AppColors.error, size: 18),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              message,
              style: AppTypography.caption.copyWith(color: AppColors.error),
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text('Reintentar'),
          ),
        ],
      ),
    );
  }
}

/// Casilla "Acepto los Términos y Condiciones y la Política de Privacidad".
class _TermsCheckbox extends StatefulWidget {
  const _TermsCheckbox({
    required this.value,
    required this.onChanged,
    this.errorText,
  });

  final bool value;
  final ValueChanged<bool> onChanged;
  final String? errorText;

  @override
  State<_TermsCheckbox> createState() => _TermsCheckboxState();
}

class _TermsCheckboxState extends State<_TermsCheckbox> {
  late final TapGestureRecognizer _termsTap;
  late final TapGestureRecognizer _privacyTap;

  @override
  void initState() {
    super.initState();
    // TODO: abrir el texto real cuando exista; por ahora solo el título.
    _termsTap = TapGestureRecognizer()
      ..onTap = () => _show('Términos y Condiciones');
    _privacyTap = TapGestureRecognizer()
      ..onTap = () => _show('Política de Privacidad');
  }

  void _show(String title) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(title)),
    );
  }

  @override
  void dispose() {
    _termsTap.dispose();
    _privacyTap.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plain = AppTypography.caption.copyWith(color: AppColors.blue);
    final link = AppTypography.caption.copyWith(color: AppColors.orange);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Checkbox(
              value: widget.value,
              onChanged: (value) => widget.onChanged(value ?? false),
            ),
            Expanded(
              child: RichText(
                text: TextSpan(
                  style: AppTypography.body,
                  children: [
                    TextSpan(text: 'Acepto los ', style: plain),
                    TextSpan(
                      text: 'Términos y Condiciones',
                      style: link,
                      recognizer: _termsTap,
                    ),
                    TextSpan(text: ' y la ', style: plain),
                    TextSpan(
                      text: 'Política de Privacidad',
                      style: link,
                      recognizer: _privacyTap,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        if (widget.errorText != null)
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: Text(
              widget.errorText!,
              style: AppTypography.caption.copyWith(color: AppColors.error),
            ),
          ),
      ],
    );
  }
}
