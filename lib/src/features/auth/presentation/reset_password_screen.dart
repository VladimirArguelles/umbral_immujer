import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:umbral_immujer/src/core/config/supabase_config.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';
import 'package:umbral_immujer/src/features/auth/data/auth_repository.dart';
import 'package:umbral_immujer/src/features/auth/data/password_recovery_coordinator.dart';

import 'forgot_password_dialog.dart';
import 'widgets/password_reset_form_widget.dart';

/// Pantalla para el restablecimiento de contraseña tras acceder mediante Deep Link o enlace de recuperación.
class ResetPasswordScreen extends StatefulWidget {
  const ResetPasswordScreen({super.key});

  @override
  State<ResetPasswordScreen> createState() => _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends State<ResetPasswordScreen> {
  late final AuthRepository _authRepo;

  @override
  void initState() {
    super.initState();
    _authRepo = AuthRepository(SupabaseConfig.client);
    PasswordRecoveryCoordinator.instance.acknowledgeNavigation();
  }

  Future<void> _handleSaveNewPassword(String newPassword) async {
    await _authRepo.updateUserPassword(newPassword);

    if (!mounted) return;

    // Cerramos la sesión temporal de recuperación para forzar el login formal.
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
  }

  Future<void> _handleCancel() async {
    try {
      await _authRepo.signOut();
    } catch (_) {}
    PasswordRecoveryCoordinator.instance.clear();
    if (mounted) context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final coordinator = PasswordRecoveryCoordinator.instance;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return ListenableBuilder(
      listenable: coordinator,
      builder: (context, _) {
        final session = SupabaseConfig.client.auth.currentSession;
        final hasActiveSession = session != null;

        final Widget bodyCard;
        if (hasActiveSession) {
          bodyCard = PasswordResetFormWidget(
            title: 'Restablecer Contraseña',
            subtitle:
                'Ingresa tu nueva clave de acceso y repítela para guardar.',
            saveButtonLabel: 'GUARDAR',
            secondaryActionLabel: 'Cancelar y volver al inicio de sesión',
            onSecondaryAction: _handleCancel,
            onSavePassword: _handleSaveNewPassword,
          );
        } else if (coordinator.isExchangingLink) {
          bodyCard = _StatusGlassCard(
            isDark: isDark,
            child: _buildVerifyingState(),
          );
        } else {
          bodyCard = _StatusGlassCard(
            isDark: isDark,
            child: _buildInvalidSessionState(
              errorDetails: coordinator.linkErrorMessage,
            ),
          );
        }

        return Scaffold(
          backgroundColor: AppTheme.dynamicBackground,
          body: Stack(
            children: [
              // Halos ambientales sutiles coherentes con la identidad UMBRAL
              Positioned(
                top: -90,
                left: -70,
                child: _AmbientGlowOrb(
                  color: AppTheme.violet.withValues(alpha: isDark ? 0.16 : 0.08),
                  size: 280,
                ),
              ),
              Positioned(
                bottom: -100,
                right: -80,
                child: _AmbientGlowOrb(
                  color: AppTheme.mintNeon.withValues(
                    alpha: isDark ? 0.10 : 0.06,
                  ),
                  size: 260,
                ),
              ),
              SafeArea(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 24,
                    ),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: bodyCard,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildVerifyingState() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(
            width: 36,
            height: 36,
            child: CircularProgressIndicator(
              strokeWidth: 3,
              color: AppTheme.primary,
            ),
          ),
          const SizedBox(height: 18),
          Text(
            'Verificando enlace de recuperación...',
            style: GoogleFonts.plusJakartaSans(
              color: AppTheme.dynamicText,
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 8),
          Text(
            'Estamos validando tu solicitud de forma segura. Espera un momento.',
            style: GoogleFonts.plusJakartaSans(
              color: AppTheme.dynamicTextMuted,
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
        Text(
          'Enlace Expirado o Inválido',
          style: GoogleFonts.plusJakartaSans(
            color: AppTheme.dynamicText,
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 10),
        Text(
          description,
          style: GoogleFonts.plusJakartaSans(
            color: AppTheme.dynamicTextMuted,
            fontSize: 13,
            height: 1.4,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primary,
            foregroundColor: AppTheme.onPrimaryContainer,
            padding: const EdgeInsets.symmetric(vertical: 14),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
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
          child: Text(
            'SOLICITAR NUEVO ENLACE',
            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 10),
        TextButton(
          onPressed: () {
            PasswordRecoveryCoordinator.instance.clear();
            context.go('/login');
          },
          child: Text(
            'Volver al inicio de sesión',
            style: GoogleFonts.plusJakartaSans(
              color: AppTheme.primary,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }
}

class _StatusGlassCard extends StatelessWidget {
  const _StatusGlassCard({required this.isDark, required this.child});

  final bool isDark;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: AppTheme.dynamicCard.withValues(alpha: isDark ? 0.9 : 0.97),
            borderRadius: BorderRadius.circular(22),
            border: Border.all(color: AppTheme.dynamicBorder),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

class _AmbientGlowOrb extends StatelessWidget {
  const _AmbientGlowOrb({required this.color, required this.size});

  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(colors: [color, color.withValues(alpha: 0)]),
        ),
      ),
    );
  }
}
