import 'dart:async';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:umbral_immujer/core/services/error_tracking_service.dart';
import 'package:umbral_immujer/src/core/config/supabase_config.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';
import 'package:umbral_immujer/src/core/utils/error_sanitizer.dart';
import 'package:umbral_immujer/src/features/auth/data/auth_repository.dart';
import 'package:umbral_immujer/src/features/auth/domain/user_profile.dart';

import 'auth_form_styles.dart';

class RegisterScreen extends StatefulWidget {
  final UserRole? initialRole;

  const RegisterScreen({super.key, this.initialRole});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _cedulaController = TextEditingController();
  final _nombreController = TextEditingController();
  final _telefonoController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();

  late UserRole _selectedRole;
  String _documentType = 'V';
  bool _isLoading = false;
  bool _isValidatingCedula = false;
  bool _cedulaValidated = false;
  bool _obscurePassword = true;
  bool _acceptedPrivacyPolicy = false;
  String? _validationMessage;

  late final AuthRepository _authRepo;

  @override
  void initState() {
    super.initState();
    _authRepo = AuthRepository(SupabaseConfig.client);
    _selectedRole = widget.initialRole ?? UserRole.alumno;
    if (_selectedRole == UserRole.operadorInscripcion ||
        _selectedRole == UserRole.superAdmin) {
      _selectedRole = UserRole.alumno;
    }
    if (_selectedRole == UserRole.coordinador) {
      _cedulaValidated = true;
      _validationMessage = 'Registro de rol administrativo/coordinador.';
    }
  }

  /// Valida en tiempo real si la persona está en el padrón oficial antes de registrarse
  Future<void> _validatePreRegistration() async {
    final documentNumber = _cedulaController.text.trim();
    final documentError = _validateDocument(documentNumber);
    if (documentError != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(documentError)));
      return;
    }
    final document = '$_documentType$documentNumber';

    if (_selectedRole == UserRole.alumno &&
        _emailController.text.trim().isEmpty) {
      setState(() {
        _cedulaValidated = false;
        _validationMessage =
            'Ingresa el correo registrado en el padrón para validar tu identidad.';
      });
      return;
    }

    setState(() {
      _isValidatingCedula = true;
      _validationMessage = null;
    });

    try {
      if (_selectedRole == UserRole.alumno) {
        final result = await _authRepo.validateAlumnoEligibility(
          cedula: document,
          email: _emailController.text.trim().isNotEmpty
              ? _emailController.text.trim()
              : null,
        );

        if (result.isValid) {
          final data = result.data!;
          final emailHint = data['correo_hint']?.toString();
          final phoneHint = data['telefono_hint']?.toString();
          final hints = <String>[
            if (emailHint != null && emailHint.isNotEmpty) 'correo: $emailHint',
            if (phoneHint != null && phoneHint.isNotEmpty) 'teléfono: $phoneHint',
          ];

          setState(() {
            _cedulaValidated = true;
            _validationMessage = hints.isEmpty
                ? '¡Identidad e inscripción activa verificadas! Completa tus datos para continuar.'
                : '¡Identidad e inscripción activa verificadas! Referencias del padrón: ${hints.join(', ')}. Completa tus datos para continuar.';
          });
        } else {
          setState(() {
            _cedulaValidated = false;
            _validationMessage =
                result.errorMessage ??
                'Acceso denegado: El documento $document no cumple los requisitos de registro de alumno.';
          });
        }
      } else if (_selectedRole == UserRole.profesor) {
        final data = await _authRepo.checkProfesorPreRegistered(
          cedula: document,
          email: _emailController.text.trim().isNotEmpty
              ? _emailController.text.trim()
              : null,
          telefono: _telefonoController.text.trim().isNotEmpty
              ? _telefonoController.text.trim()
              : null,
        );
        if (data != null) {
          setState(() {
            _cedulaValidated = true;
            _nombreController.text =
                data['nombre_completo'] ?? data['full_name'] ?? '';
            _telefonoController.text =
                data['telefono'] ?? data['phone'] ?? '';
            final existingEmail = data['correo'] ?? data['email'];
            if (existingEmail != null &&
                existingEmail.toString().isNotEmpty) {
              _emailController.text = existingEmail.toString();
            }
            _validationMessage = '¡Identidad docente verificada!';
          });
        } else {
          setState(() {
            _cedulaValidated = false;
            _validationMessage =
                'Acceso denegado: El documento $document no se encuentra registrado como docente autorizado.';
          });
        }
      } else {
        // Coordinador
        setState(() {
          _cedulaValidated = true;
          _validationMessage = 'Registro de rol administrativo/coordinador.';
        });
      }
    } catch (e) {
      setState(() {
        _validationMessage = ErrorSanitizer.withContext(
          'No se pudo validar en el padrón',
          e,
          fallbackDetail: 'Verifica tu conexión e intenta nuevamente.',
        );
      });
    } finally {
      setState(() => _isValidatingCedula = false);
    }
  }

  String? _validateDocument(String? value) {
    final document = value?.trim() ?? '';
    if (document.isEmpty) {
      return _documentType == 'V'
          ? 'Ingresa tu cédula'
          : 'Ingresa tu número de pasaporte';
    }

    final isValid = _documentType == 'V'
        ? RegExp(r'^\d{5,12}$').hasMatch(document)
        : RegExp(r'^[A-Za-z0-9]{5,20}$').hasMatch(document);
    if (!isValid) {
      return _documentType == 'V'
          ? 'Ingresa una cédula válida (5 a 12 dígitos)'
          : 'Ingresa un pasaporte válido (5 a 20 letras o números)';
    }
    return null;
  }

  Future<void> _handleRegister() async {
    if (!_formKey.currentState!.validate()) return;

    if (_selectedRole != UserRole.coordinador && !_cedulaValidated) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Debes verificar tu cédula en el padrón institucional antes de registrarte.',
          ),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    if (!_acceptedPrivacyPolicy) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Debes aceptar la Política de Privacidad, datos recopilados y uso de IA para continuar.',
          ),
          backgroundColor: AppTheme.errorRed,
        ),
      );
      return;
    }

    setState(() => _isLoading = true);

    try {
      final profile = await _authRepo.registerUser(
        email: _emailController.text.trim(),
        password: _passwordController.text.trim(),
        cedula: '$_documentType${_cedulaController.text.trim()}',
        nombreCompleto: _nombreController.text.trim(),
        telefono: _telefonoController.text.trim(),
        role: _selectedRole,
        acceptedPrivacyPolicy: _acceptedPrivacyPolicy,
      );

      if (mounted) {
        final path = switch (profile.role) {
          UserRole.superAdmin => '/coordinator',
          UserRole.alumno => '/student',
          UserRole.profesor => '/teacher',
          UserRole.coordinador => '/coordinator',
          UserRole.operadorInscripcion => '/inscripciones',
        };
        context.go(path);
      }
    } catch (e, stackTrace) {
      unawaited(
        ErrorTrackingService.instance.reportException(
          error: e,
          stackTrace: stackTrace,
          module: 'Autenticación / Registro',
          severity: 'error',
          metadata: {
            'selected_role': _selectedRole.name,
          },
        ),
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              ErrorSanitizer.toUserMessage(
                e,
                fallback: 'No se pudo completar el registro. Intenta nuevamente.',
              ),
            ),
            backgroundColor: AppTheme.errorRed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _cedulaController.dispose();
    _nombreController.dispose();
    _telefonoController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final title = switch (_selectedRole) {
      UserRole.alumno => 'Registro de Alumnos',
      UserRole.profesor => 'Registro de Profesores',
      UserRole.coordinador => 'Registro de Coordinadores',
      UserRole.superAdmin => 'Registro Administrativo',
      UserRole.operadorInscripcion => 'Acceso de Operador',
    };

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        context.go('/');
      },
      child: Scaffold(
        backgroundColor: AppTheme.background,
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560),
              child: Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: AuthFormStyles.background,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  title,
                                  style: const TextStyle(
                                    color: AppTheme.onSurface,
                                    fontSize: 22,
                                    fontWeight: FontWeight.bold,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Crea tu cuenta institucional en la plataforma',
                                  style: TextStyle(
                                    color: AuthFormStyles.softAccent,
                                    fontSize: 13,
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton(
                            tooltip: 'Volver',
                            icon: const Icon(
                              Icons.close,
                              color: AuthFormStyles.softAccent,
                            ),
                            onPressed: () => context.go('/'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Validación de Padrón Institucional',
                        style: TextStyle(
                          color: AppTheme.onSurface,
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _selectedRole == UserRole.alumno
                            ? 'Solo alumnos que estén formalmente inscritos en la Tabla de Alumnos pueden registrarse.'
                            : _selectedRole == UserRole.profesor
                            ? 'Solo profesores previamente incorporados en el registro docente pueden registrarse.'
                            : 'Acceso para el equipo de coordinación y supervisión de IMMUJER.',
                        style: const TextStyle(
                          fontSize: 13,
                          color: AppTheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 20),
                      Text('Tipo de cuenta', style: AuthFormStyles.labelStyle),
                      const SizedBox(height: 6),
                      SegmentedButton<UserRole>(
                        style: SegmentedButton.styleFrom(
                          foregroundColor: AppTheme.onSurface,
                          backgroundColor: AuthFormStyles.panel,
                          selectedForegroundColor: AppTheme.onPrimaryContainer,
                          selectedBackgroundColor: AuthFormStyles.neonAccent,
                          side: const BorderSide(
                            color: AuthFormStyles.softAccent,
                          ),
                          visualDensity: VisualDensity.compact,
                          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 0),
                          textStyle: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
                        ),
                        segments: const [
                          ButtonSegment(
                            value: UserRole.alumno,
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Alumno', maxLines: 1, softWrap: false),
                            ),
                          ),
                          ButtonSegment(
                            value: UserRole.profesor,
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Profesor', maxLines: 1, softWrap: false),
                            ),
                          ),
                          ButtonSegment(
                            value: UserRole.coordinador,
                            label: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text('Coordinador', maxLines: 1, softWrap: false),
                            ),
                          ),
                        ],
                        selected: {_selectedRole},
                        onSelectionChanged: (val) {
                          setState(() {
                            _selectedRole = val.first;
                            _cedulaValidated =
                                _selectedRole == UserRole.coordinador;
                            _validationMessage =
                                _selectedRole == UserRole.coordinador
                                ? 'Registro de rol administrativo/coordinador.'
                                : null;
                          });
                        },
                      ),
                      const SizedBox(height: 16),
                      Text(
                        'Documento de Identidad',
                        style: AuthFormStyles.labelStyle,
                      ),
                      const SizedBox(height: 6),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            decoration: BoxDecoration(
                              color: AuthFormStyles.panel,
                              border: Border.all(
                                color: AuthFormStyles.softAccent,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: DropdownButtonHideUnderline(
                              child: DropdownButton<String>(
                                value: _documentType,
                                dropdownColor: AuthFormStyles.panel,
                                style: const TextStyle(
                                  color: AppTheme.onSurface,
                                  fontWeight: FontWeight.bold,
                                ),
                                icon: const Icon(
                                  Icons.arrow_drop_down,
                                  color: AuthFormStyles.softAccent,
                                ),
                                items: const [
                                  DropdownMenuItem(
                                    value: 'V',
                                    child: Text('V'),
                                  ),
                                  DropdownMenuItem(
                                    value: 'P',
                                    child: Text('P'),
                                  ),
                                ],
                                onChanged: (value) {
                                  if (value == null) return;
                                  setState(() {
                                    _documentType = value;
                                    _cedulaValidated = false;
                                    _validationMessage = null;
                                  });
                                  _formKey.currentState?.validate();
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextFormField(
                              controller: _cedulaController,
                              keyboardType: _documentType == 'V'
                                  ? TextInputType.number
                                  : TextInputType.text,
                              style: const TextStyle(color: AppTheme.onSurface),
                              decoration: AuthFormStyles.inputDecoration(
                                hintText: _documentType == 'V'
                                    ? 'Número de cédula'
                                    : 'Número de pasaporte',
                                prefixIcon: Icons.badge_outlined,
                              ),
                              validator: _validateDocument,
                              onChanged: (_) {
                                if (_cedulaValidated ||
                                    _validationMessage != null) {
                                  setState(() {
                                    _cedulaValidated = false;
                                    _validationMessage = null;
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 8),
                          Padding(
                            padding: const EdgeInsets.only(top: 4),
                            child: ElevatedButton(
                              style: AuthFormStyles.actionButtonStyle.copyWith(
                                padding: WidgetStateProperty.all(
                                  const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 14,
                                  ),
                                ),
                              ),
                              onPressed: _isValidatingCedula
                                  ? null
                                  : _validatePreRegistration,
                              child: _isValidatingCedula
                                  ? const SizedBox(
                                      width: 16,
                                      height: 16,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                        color: AppTheme.onSurface,
                                      ),
                                    )
                                  : const Text('Verificar'),
                            ),
                          ),
                        ],
                      ),
                      if (_validationMessage != null) ...[
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: _cedulaValidated
                                ? AppTheme.tertiary.withValues(alpha: 0.12)
                                : AppTheme.errorRed.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: _cedulaValidated
                                  ? AppTheme.successGreen
                                  : AppTheme.errorRed,
                            ),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                _cedulaValidated
                                    ? Icons.check_circle
                                    : Icons.error_outline,
                                color: _cedulaValidated
                                    ? AppTheme.successGreen
                                    : AppTheme.errorRed,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _validationMessage!,
                                  style: TextStyle(
                                    color: _cedulaValidated
                                        ? AppTheme.tertiary
                                        : AppTheme.errorRed,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                      const SizedBox(height: 16),
                      Text('Nombre Completo', style: AuthFormStyles.labelStyle),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _nombreController,
                        style: const TextStyle(color: AppTheme.onSurface),
                        decoration: AuthFormStyles.inputDecoration(
                          hintText: 'Tu nombre completo',
                          prefixIcon: Icons.person_outline,
                        ),
                        validator: (val) => (val == null || val.trim().isEmpty)
                            ? 'Ingresa tu nombre'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      Text('Teléfono', style: AuthFormStyles.labelStyle),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _telefonoController,
                        keyboardType: TextInputType.phone,
                        style: const TextStyle(color: AppTheme.onSurface),
                        decoration: AuthFormStyles.inputDecoration(
                          hintText: 'Número de teléfono',
                          prefixIcon: Icons.phone_outlined,
                        ),
                        validator: (val) => (val == null || val.trim().isEmpty)
                            ? 'Ingresa tu teléfono'
                            : null,
                      ),
                      const SizedBox(height: 14),
                      Text(
                        'Correo Electrónico',
                        style: AuthFormStyles.labelStyle,
                      ),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _emailController,
                        keyboardType: TextInputType.emailAddress,
                        style: const TextStyle(color: AppTheme.onSurface),
                        decoration: AuthFormStyles.inputDecoration(
                          hintText: 'correo@ejemplo.com',
                          prefixIcon: Icons.mail_outline,
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Ingresa tu correo';
                          }
                          if (!val.contains('@')) return 'Correo inválido';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      Text('Contraseña', style: AuthFormStyles.labelStyle),
                      const SizedBox(height: 6),
                      TextFormField(
                        controller: _passwordController,
                        obscureText: _obscurePassword,
                        style: const TextStyle(color: AppTheme.onSurface),
                        decoration: AuthFormStyles.inputDecoration(
                          hintText: '••••••••',
                          prefixIcon: Icons.lock_outline,
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                              color: AuthFormStyles.softAccent,
                            ),
                            onPressed: () {
                              setState(() {
                                _obscurePassword = !_obscurePassword;
                              });
                            },
                          ),
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Ingresa una contraseña';
                          }
                          return AuthRepository.validatePasswordStrength(val);
                        },
                      ),
                      const SizedBox(height: 16),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: AuthFormStyles.panel,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: _acceptedPrivacyPolicy
                                ? AppTheme.successGreen.withValues(alpha: 0.6)
                                : AuthFormStyles.softAccent.withValues(alpha: 0.4),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CheckboxListTile(
                              value: _acceptedPrivacyPolicy,
                              onChanged: _isLoading
                                  ? null
                                  : (val) => setState(
                                        () => _acceptedPrivacyPolicy = val ?? false,
                                      ),
                              contentPadding: EdgeInsets.zero,
                              controlAffinity: ListTileControlAffinity.leading,
                              activeColor: AppTheme.primary,
                              title: const Text(
                                'He leído y acepto la Política de Privacidad, la declaración de datos recopilados, terceros vinculados y el uso de Inteligencia Artificial en UMBRAL.',
                                style: TextStyle(
                                  color: AppTheme.onSurface,
                                  fontSize: 12.2,
                                  height: 1.4,
                                ),
                              ),
                            ),
                            Align(
                              alignment: Alignment.centerLeft,
                              child: TextButton.icon(
                                onPressed: () => context.push('/privacy'),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                  minimumSize: Size.zero,
                                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                ),
                                icon: const Icon(
                                  Icons.privacy_tip_outlined,
                                  size: 15,
                                  color: AuthFormStyles.softAccent,
                                ),
                                label: const Text(
                                  'Leer Política de Privacidad, IA y Terceros',
                                  style: TextStyle(
                                    color: AuthFormStyles.softAccent,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 20),
                      ElevatedButton(
                        style: AuthFormStyles.actionButtonStyle,
                        onPressed: _isLoading ? null : _handleRegister,
                        child: _isLoading
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: AppTheme.onPrimary,
                                ),
                              )
                            : const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    'REGISTRARSE',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                      letterSpacing: 1,
                                    ),
                                  ),
                                  SizedBox(width: 8),
                                  Icon(Icons.arrow_forward, size: 18),
                                ],
                              ),
                      ),
                      const SizedBox(height: 16),
                      Center(
                        child: TextButton(
                          onPressed: () => context.go('/login'),
                          child: RichText(
                            text: const TextSpan(
                              text: '¿Ya tienes cuenta? ',
                              style: TextStyle(
                                color: AppTheme.onSurfaceVariant,
                                fontSize: 14,
                              ),
                              children: [
                                TextSpan(
                                  text: 'Inicia sesión',
                                  style: TextStyle(
                                    color: AuthFormStyles.softAccent,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
}
