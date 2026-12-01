import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:umbral_immujer/features/legal/presentation/widgets/delete_account_dialog.dart';
import 'package:umbral_immujer/src/core/config/supabase_config.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';

/// Pantalla pública con instrucciones claras de eliminación de cuenta y datos,
/// además de acceso directo si el usuario ya tiene sesión iniciada.
class AccountDeletionInfoPage extends StatelessWidget {
  const AccountDeletionInfoPage({super.key});

  void _handleBack(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/');
    }
  }

  bool _hasActiveSession() {
    try {
      return SupabaseConfig.client.auth.currentUser != null;
    } catch (_) {
      return false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAuthenticated = _hasActiveSession();
    final textMain = AppTheme.dynamicText;
    final textMuted = AppTheme.dynamicTextMuted;

    return Scaffold(
      backgroundColor: AppTheme.dynamicBackground,
      appBar: AppBar(
        backgroundColor: AppTheme.dynamicCard,
        foregroundColor: textMain,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Volver',
          onPressed: () => _handleBack(context),
        ),
        title: Text(
          'Eliminación de Cuenta y Datos',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 17,
            fontWeight: FontWeight.w800,
            color: textMain,
          ),
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
              children: [
                _InfoBlock(
                  title: 'Derecho al Borrado Definitivo',
                  icon: Symbols.delete_forever,
                  accent: AppTheme.errorRed,
                  description:
                      'Puedes solicitar o ejecutar la eliminación completa e irreversible de tu cuenta y todos tus datos personales almacenados en UMBRAL - IMMUJER en cualquier momento.',
                  items: const [
                    '1. Ingresa a la aplicación e inicia sesión con tu cuenta.',
                    '2. Pulsa tu avatar en la esquina superior derecha para abrir "Mi Perfil".',
                    '3. En el bloque "Privacidad y Datos", selecciona "Eliminar mi cuenta y datos".',
                    '4. Confirma el aviso irreversible escribiendo ELIMINAR.',
                  ],
                ),
                const SizedBox(height: 14),
                _InfoBlock(
                  title: 'Qué Datos se Eliminan Efectivamente',
                  icon: Symbols.verified_user,
                  accent: AppTheme.mintNeon,
                  description:
                      'Al ejecutarse el borrado, el sistema purga en cascada la base de datos, Storage y dispositivo:',
                  items: const [
                    'Credencial de autenticación y sesiones activas.',
                    'Perfil institucional (nombre, cédula, teléfono, correo, rol y token FCM).',
                    'Registros vinculados de alumno o docente, inscripciones, asistencias y justificativos.',
                    'Respuestas de encuestas y comprobantes de Pago Móvil.',
                    'Archivos en Supabase Storage (avatar, comprobantes y justificativos).',
                    'Historial de consultas con el asistente IA Umby, tickets, notificaciones, logs de errores, consentimientos y caché local.',
                  ],
                ),
                const SizedBox(height: 18),
                if (isAuthenticated) ...[
                  ElevatedButton.icon(
                    onPressed: () async {
                      final deleted = await DeleteAccountDialog.show(context);
                      if (deleted == true && context.mounted) {
                        context.go('/login');
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.errorRed,
                      foregroundColor: AppTheme.pureWhite,
                      padding: const EdgeInsets.symmetric(vertical: 15, horizontal: 18),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    icon: const Icon(Symbols.delete_forever),
                    label: Text(
                      'Eliminar mi cuenta y datos ahora',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w800,
                        fontSize: 14,
                      ),
                    ),
                  ),
                ] else ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppTheme.dynamicCard,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppTheme.dynamicBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          '¿Deseas eliminar tu cuenta ahora?',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: textMain,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Inicia sesión para verificar tu identidad y ejecutar la eliminación inmediata, o contacta a Coordinación / Super Administración de IMMUJER si perdiste el acceso.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            color: textMuted,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 12),
                        ElevatedButton.icon(
                          onPressed: () => context.go('/login'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppTheme.primary,
                            foregroundColor: AppTheme.onPrimary,
                            padding: const EdgeInsets.symmetric(vertical: 13),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          icon: const Icon(Icons.login_rounded, size: 18),
                          label: const Text(
                            'Iniciar Sesión para Eliminar Cuenta',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoBlock extends StatelessWidget {
  const _InfoBlock({
    required this.title,
    required this.icon,
    required this.accent,
    required this.description,
    required this.items,
  });

  final String title;
  final IconData icon;
  final Color accent;
  final String description;
  final List<String> items;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.dynamicCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.dynamicBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: accent, size: 22),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.dynamicText,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            description,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: AppTheme.dynamicText,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 10),
          for (final item in items)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Icon(Icons.circle, size: 6, color: accent),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      item,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        color: AppTheme.dynamicTextMuted,
                        height: 1.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
