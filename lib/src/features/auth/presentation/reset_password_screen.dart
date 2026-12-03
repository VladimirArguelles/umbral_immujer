import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:umbral_immujer/src/core/config/supabase_config.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';
import 'package:umbral_immujer/src/core/utils/error_sanitizer.dart';
import 'package:umbral_immujer/src/features/auth/data/auth_repository.dart';
import 'package:umbral_immujer/src/features/auth/data/password_recovery_coordinator.dart';

import 'auth_form_styles.dart';
import 'forgot_password_dialog.dart';

/// Pantalla para el restablecimiento de contraseña tras acceder mediante Deep Link o enlace de recuperación.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();

  late final AuthRepository _authRepo;
  bool _isLoading = false;
  bool _obscurePassword = true;
  bool _obscureConfirmPassword = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _authRepo = AuthRepository(SupabaseConfig.client);
    PasswordRecoveryCoordinator.instance.acknowledgeNavigation();
  }

  @override
  void dispose() {
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  Future<void> _handleResetPassword() async {
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final newPassword = _passwordController.text.trim();
      await _authRepo.updateUserPassword(newPassword);

      if (!mounted) return;

      // Cerramos la sesión temporal de recuperación para forzar el login formal
      try {
        await _authRepo.signOut();
      } catch (_) {}

      PasswordRecoveryCoordinator.instance.clear();

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Row(
            children: [
              Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  '¡Contraseña actualizada exitosamente! Inicia sesión con tus nuevas credenciales.',
                ),
              ),
            ],
          ),
          backgroundColor: AppTheme.primary,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: 4),
        ),
      );

      context.go('/login');
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = ErrorSanitizer.toUserMessage(
            e,
            fallback: 'No se pudo actualizar la contraseña.',
          );
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final coordinator = PasswordRecoveryCoordinator.instance;

    return ListenableBuilder(
      listenable: coordinator,
      builder: (context, _) {
        final session = SupabaseConfig.client.auth.currentSession;
        final hasActiveSession = session != null;

        final Widget content;
        if (hasActiveSession) {
          content = _buildResetForm();
        } else if (coordinator.isExchangingLink) {
          content = _buildVerifyingState();
        } else {
          content = _buildInvalidSessionState(
            errorDetails: coordinator.linkErrorMessage,
          );
        }

        return Scaffold(
          backgroundColor: AppTheme.background,
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Container(
                    padding: const EdgeInsets.all(24),
                    decoration: BoxDecoration(
                      color: AuthFormStyles.background,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: AppTheme.outlineVariant),
                      boxShadow: const [
                        BoxShadow(
                          color: Colors.black54,
                          blurRadius: 20,
                          offset: Offset(0, 8),
                        ),
                      ],
                    ),
                    child: content,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildResetForm() {
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AuthFormStyles.panel,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.lock_reset_rounded,
                  color: AuthFormStyles.neonAccent,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Nueva Contraseña',
                      style: TextStyle(
                        color: AppTheme.onSurface,
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Ingresa y confirma tu nueva clave de acceso',
                      style: TextStyle(
                        color: AuthFormStyles.softAccent,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (_errorMessage != null) ...[
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: AppTheme.errorRed.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: AppTheme.errorRed.withValues(alpha: 0.3),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline,
                    color: AppTheme.errorRed,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        color: AppTheme.errorRed,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          Text('Nueva Contraseña', style: AuthFormStyles.labelStyle),
          const SizedBox(height: 6),
          TextFormField(
            controller: _passwordController,
            obscureText: _obscurePassword,
            enabled: !_isLoading,
            style: const TextStyle(color: AppTheme.onSurface),
            decoration: AuthFormStyles.inputDecoration(
              hintText: 'Mínimo 6 caracteres',
              prefixIcon: Icons.lock_outline,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscurePassword ? Icons.visibility_off : Icons.visibility,
                  color: AuthFormStyles.softAccent,
                ),
                onPressed: () {
                  setState(() => _obscurePassword = !_obscurePassword);
                },
              ),
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'Ingresa la nueva contraseña';
              }
              return AuthRepository.validatePasswordStrength(val);
            },
          ),
          const SizedBox(height: 16),
          Text('Confirmar Nueva Contraseña', style: AuthFormStyles.labelStyle),
          const SizedBox(height: 6),
          TextFormField(
            controller: _confirmPasswordController,
            obscureText: _obscureConfirmPassword,
            enabled: !_isLoading,
            style: const TextStyle(color: AppTheme.onSurface),
            decoration: AuthFormStyles.inputDecoration(
              hintText: 'Repite la nueva contraseña',
              prefixIcon: Icons.lock_outline,
              suffixIcon: IconButton(
                icon: Icon(
                  _obscureConfirmPassword
                      ? Icons.visibility_off
                      : Icons.visibility,
                  color: AuthFormStyles.softAccent,
                ),
                onPressed: () {
                  setState(
                    () => _obscureConfirmPassword = !_obscureConfirmPassword,
                  );
                },
              ),
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'Confirma tu nueva contraseña';
              }
              if (val.trim() != _passwordController.text.trim()) {
                return 'Las contraseñas no coinciden';
              }
              return null;
            },
          ),
          const SizedBox(height: 24),
          ElevatedButton(
            style: AuthFormStyles.actionButtonStyle,
            onPressed: _isLoading ? null : _handleResetPassword,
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
                      Icon(Icons.check_rounded, size: 18),
                      SizedBox(width: 8),
                      Text(
                        'GUARDAR NUEVA CONTRASEÑA',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: 12),
          TextButton(
            onPressed: _isLoading
                ? null
                : () async {
                    try {
                      await _authRepo.signOut();
                    } catch (_) {}
                    PasswordRecoveryCoordinator.instance.clear();
                    if (mounted) context.go('/login');
                  },
            child: const Text(
              'Cancelar y volver al inicio de sesión',
              style: TextStyle(color: AuthFormStyles.softAccent, fontSize: 13),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVerifyingState() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AppTheme.primary,
            ),
          ),
          SizedBox(height: 18),
          Text(
            'Verificando enlace de recuperación...',
            style: TextStyle(
              color: AppTheme.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          SizedBox(height: 8),
          Text(
            'Estamos validando tu solicitud de forma segura. Espera un momento.',
            style: TextStyle(
              color: AppTheme.onSurfaceVariant,
              fontSize: 13,
              height: 1.4,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildInvalidSessionState({String? errorDetails}) {
    final description = (errorDetails != null && errorDetails.trim().isNotEmpty)
        ? errorDetails
        : 'El enlace de recuperación de contraseña no es válido, ya ha sido utilizado o ha expirado por límite de tiempo. Por favor, solicita uno nuevo.';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.link_off_rounded, size: 48, color: AppTheme.errorRed),
        const SizedBox(height: 16),
        const Text(
          'Enlace Expirado o Inválido',
          style: TextStyle(
            color: AppTheme.onSurface,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
        Text(
          description,
          style: const TextStyle(
            color: AppTheme.onSurfaceVariant,
            fontSize: 13,
            height: 1.4,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          style: AuthFormStyles.actionButtonStyle,
          onPressed: () {
            ForgotPasswordDialog.show(
              context,
              authRepository: _authRepo,
              onPasswordResetSuccess: () {
                PasswordRecoveryCoordinator.instance.clear();
                if (mounted) context.go('/login');
              },
            );
          },
          child: const Text(
            'SOLICITAR NUEVO ENLACE',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () {
            PasswordRecoveryCoordinator.instance.clear();
            context.go('/login');
          },
          child: const Text(
            'Volver al inicio de sesión',
            style: TextStyle(color: AuthFormStyles.softAccent, fontSize: 13),
          ),
        ),
      ],
    );
  }
}
