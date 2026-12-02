import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:umbral_immujer/features/legal/data/compliance_repository.dart';
import 'package:umbral_immujer/features/legal/domain/legal_compliance_constants.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';
import 'package:umbral_immujer/src/core/utils/error_sanitizer.dart';
import 'package:umbral_immujer/src/features/auth/domain/user_profile.dart';

/// Diálogo informativo y de consentimiento para cuentas ya existentes cuando se
/// actualiza o incorpora la Política de Privacidad, declaración de IA y terceros.
class PrivacyConsentGateDialog extends StatefulWidget {
  const PrivacyConsentGateDialog({super.key});

  static bool needsConsent(UserProfile profile) {
    return profile.privacyPolicyVersion !=
        LegalComplianceConstants.currentPrivacyPolicyVersion;
  }

  static Future<bool> showIfNeeded(
    BuildContext context, {
    required UserProfile profile,
  }) async {
    if (!needsConsent(profile)) return true;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const PrivacyConsentGateDialog(),
    );
    return accepted == true;
  }

  @override
  State<PrivacyConsentGateDialog> createState() =>
      _PrivacyConsentGateDialogState();
}

class _PrivacyConsentGateDialogState extends State<PrivacyConsentGateDialog> {
  final _repo = ComplianceRepository();
  bool _isSaving = false;
  String? _errorMsg;

  Future<void> _acceptPolicy() async {
    setState(() {
      _isSaving = true;
      _errorMsg = null;
    });
    try {
      await _repo.recordConsent(
        policyVersion: LegalComplianceConstants.currentPrivacyPolicyVersion,
        acceptAi: true,
        source: 'modal',
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMsg = ErrorSanitizer.withContext(
          'No se pudo registrar la aceptación',
          e,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final textMain = AppTheme.dynamicText;
    final textMuted = AppTheme.dynamicTextMuted;

    return AlertDialog(
      backgroundColor: AppTheme.dynamicCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppTheme.primary.withValues(alpha: 0.45)),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Symbols.policy, color: AppTheme.primary, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Política de Privacidad y Uso de IA',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w800,
                color: textMain,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 430,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Hemos actualizado la información de transparencia de UMBRAL - IMMUJER (versión ${LegalComplianceConstants.currentPrivacyPolicyVersion}):',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: textMain,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '• Detallamos qué datos recopilamos (identidad, matrícula, asistencias, justificativos, comprobantes, avatar y soporte técnico).\n'
                '• Declaramos el uso de Inteligencia Artificial (${LegalComplianceConstants.aiProviderName}) en el asistente Umby.\n'
                '• Listamos los terceros vinculados (Supabase, Google Gemini, Firebase FCM, Google Fonts, GitHub y fuentes BCV).\n'
                '• Tienes derecho a eliminar tu cuenta y todos tus datos desde Mi Perfil en cualquier momento.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.2,
                  color: textMuted,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  TextButton.icon(
                    onPressed: _isSaving ? null : () => context.push('/privacy'),
                    icon: const Icon(Symbols.description, size: 16, color: AppTheme.primary),
                    label: const Text(
                      'Leer Política Completa',
                      style: TextStyle(
                        color: AppTheme.primary,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: _isSaving
                        ? null
                        : () => context.push('/account-deletion'),
                    icon: const Icon(Symbols.delete_forever, size: 16, color: AppTheme.errorRed),
                    label: const Text(
                      'Eliminar mi cuenta',
                      style: TextStyle(
                        color: AppTheme.errorRed,
                        fontWeight: FontWeight.w700,
                        fontSize: 12.5,
                      ),
                    ),
                  ),
                ],
              ),
              if (_errorMsg != null) ...[
                const SizedBox(height: 8),
                Text(
                  _errorMsg!,
                  style: const TextStyle(color: AppTheme.errorRed, fontSize: 12),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        ElevatedButton(
          onPressed: _isSaving ? null : _acceptPolicy,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primary,
            foregroundColor: AppTheme.onPrimary,
          ),
          child: Text(
            _isSaving ? 'Registrando...' : 'Aceptar y Continuar',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}
