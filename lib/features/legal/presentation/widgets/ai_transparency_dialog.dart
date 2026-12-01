import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:umbral_immujer/features/legal/data/compliance_repository.dart';
import 'package:umbral_immujer/features/legal/domain/legal_compliance_constants.dart';
import 'package:umbral_immujer/src/core/config/supabase_config.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';

/// Aviso explícito de transparencia antes de enviar consultas a Inteligencia Artificial.
class AiTransparencyDialog extends StatefulWidget {
  const AiTransparencyDialog({super.key});

  static Future<bool> ensureAccepted(BuildContext context) async {
    final repo = ComplianceRepository();
    final userId = SupabaseConfig.client.auth.currentUser?.id;
    if (await repo.hasAcknowledgedAiLocally(userId)) {
      return true;
    }
    if (!context.mounted) return false;
    final accepted = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const AiTransparencyDialog(),
    );
    return accepted == true;
  }

  @override
  State<AiTransparencyDialog> createState() => _AiTransparencyDialogState();
}

class _AiTransparencyDialogState extends State<AiTransparencyDialog> {
  final _repo = ComplianceRepository();
  bool _isSaving = false;

  Future<void> _accept() async {
    setState(() => _isSaving = true);
    final userId = SupabaseConfig.client.auth.currentUser?.id;
    await _repo.markAiDisclosureAcknowledgedLocally(userId);
    if (userId != null) {
      try {
        await _repo.recordConsent(acceptAi: true, source: 'modal');
      } catch (_) {
        // El consentimiento local ya quedó registrado para no bloquear soporte
      }
    }
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) {
    final textMain = AppTheme.dynamicText;
    final textMuted = AppTheme.dynamicTextMuted;

    return AlertDialog(
      backgroundColor: AppTheme.dynamicCard,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: AppTheme.primary.withValues(alpha: 0.4)),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Symbols.smart_toy, color: AppTheme.primary, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Uso de Inteligencia Artificial',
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
        width: 410,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'El asistente Umby utiliza Inteligencia Artificial externa (${LegalComplianceConstants.aiProviderName}) a través de Supabase para responder tus consultas.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: textMain,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                '• Se procesa el texto de tu consulta, el historial de esta conversación, tu rol, módulo activo y telemetría técnica básica (red/Bluetooth).\n'
                '• Tus consultas se guardan en auditoría de soporte técnico.\n'
                '• No ingreses contraseñas ni datos bancarios confidenciales.\n'
                '• Las respuestas de IA son orientativas y no sustituyen decisiones oficiales de IMMUJER.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  color: textMuted,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 10),
              TextButton.icon(
                onPressed: _isSaving ? null : () => context.push('/privacy'),
                style: TextButton.styleFrom(padding: EdgeInsets.zero),
                icon: const Icon(Symbols.policy, size: 17, color: AppTheme.primary),
                label: const Text(
                  'Leer Política de Privacidad y Terceros',
                  style: TextStyle(
                    color: AppTheme.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12.5,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: _isSaving ? null : _accept,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primary,
            foregroundColor: AppTheme.onPrimary,
          ),
          child: Text(
            _isSaving ? 'Guardando...' : 'Entendido, continuar',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}
