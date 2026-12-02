import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:umbral_immujer/features/legal/data/compliance_repository.dart';
import 'package:umbral_immujer/features/legal/domain/legal_compliance_constants.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';
import 'package:umbral_immujer/src/core/utils/error_sanitizer.dart';

/// Diálogo de confirmación estricta para eliminar permanentemente la cuenta y todos los datos.
class DeleteAccountDialog extends StatefulWidget {
  const DeleteAccountDialog({super.key});

  /// Retorna `true` si la cuenta fue eliminada definitivamente en el servidor.
  static Future<bool?> show(BuildContext context) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => const DeleteAccountDialog(),
    );
  }

  @override
  State<DeleteAccountDialog> createState() => _DeleteAccountDialogState();
}

class _DeleteAccountDialogState extends State<DeleteAccountDialog> {
  final _formKey = GlobalKey<FormState>();
  final _confirmCtrl = TextEditingController();
  final _repo = ComplianceRepository();

  bool _understoodIrreversible = false;
  bool _isDeleting = false;
  String? _errorMsg;

  @override
  void dispose() {
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _executeDeletion() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    if (!_understoodIrreversible) {
      setState(() {
        _errorMsg = 'Marca la casilla de confirmación antes de continuar.';
      });
      return;
    }

    setState(() {
      _isDeleting = true;
      _errorMsg = null;
    });

    try {
      await _repo.deleteMyAccount(confirmation: _confirmCtrl.text);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isDeleting = false;
        _errorMsg = ErrorSanitizer.toUserMessage(
          e,
          fallback: 'No se pudo completar la eliminación de la cuenta.',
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
        side: BorderSide(color: AppTheme.errorRed.withValues(alpha: 0.45)),
      ),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.errorRed.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(
              Symbols.delete_forever,
              color: AppTheme.errorRed,
              size: 22,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'Eliminar Cuenta y Datos',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: textMain,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Esta acción eliminará permanentemente tu cuenta de acceso y todos tus datos personales en la plataforma:',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    color: textMain,
                    height: 1.45,
                  ),
                ),
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.dynamicBackground,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.dynamicBorder),
                  ),
                  child: Text(
                    '• Perfil, credencial Auth y token de notificaciones.\n'
                    '• Registros de alumno/docente, inscripciones, asistencias y justificativos.\n'
                    '• Respuestas de encuestas, comprobantes y avatar en Storage.\n'
                    '• Historial del asistente IA Umby, tickets, trazas de error y caché local.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: textMuted,
                      height: 1.45,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                CheckboxListTile(
                  value: _understoodIrreversible,
                  onChanged: _isDeleting
                      ? null
                      : (v) => setState(() => _understoodIrreversible = v ?? false),
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  activeColor: AppTheme.errorRed,
                  title: Text(
                    'Entiendo que esta acción es permanente, irreversible y eliminará toda mi información.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: textMain,
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _confirmCtrl,
                  enabled: !_isDeleting,
                  textCapitalization: TextCapitalization.characters,
                  style: TextStyle(color: textMain, fontWeight: FontWeight.w700),
                  decoration: InputDecoration(
                    labelText:
                        'Escribe ${LegalComplianceConstants.deletionConfirmationWord} para confirmar',
                    hintText: LegalComplianceConstants.deletionConfirmationWord,
                    prefixIcon: const Icon(Symbols.warning, size: 18),
                  ),
                  validator: (val) {
                    if ((val ?? '').trim().toUpperCase() !=
                        LegalComplianceConstants.deletionConfirmationWord) {
                      return 'Debes escribir ${LegalComplianceConstants.deletionConfirmationWord}';
                    }
                    return null;
                  },
                ),
                if (_errorMsg != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _errorMsg!,
                    style: const TextStyle(
                      color: AppTheme.errorRed,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
      actionsOverflowButtonSpacing: 8,
      actionsOverflowAlignment: OverflowBarAlignment.end,
      actions: [
        TextButton(
          onPressed: _isDeleting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Cancelar'),
        ),
        ElevatedButton.icon(
          onPressed: _isDeleting ? null : _executeDeletion,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.errorRed,
            foregroundColor: AppTheme.pureWhite,
          ),
          icon: _isDeleting
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: AppTheme.pureWhite,
                  ),
                )
              : const Icon(Symbols.delete_forever, size: 18),
          label: Text(_isDeleting ? 'Eliminando...' : 'Eliminar Definitivamente'),
        ),
      ],
    );
  }
}
