import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:umbral_immujer/features/legal/domain/legal_compliance_constants.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';

/// Vista pública e institucional con la Política de Privacidad,
/// declaración de datos recopilados, uso de IA y terceros vinculados.
class PrivacyPolicyPage extends StatelessWidget {
  const PrivacyPolicyPage({super.key});

  void _handleBack(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    } else {
      context.go('/');
    }
  }

  @override
  Widget build(BuildContext context) {
    final bg = AppTheme.dynamicBackground;
    final cardBg = AppTheme.dynamicCard;
    final textMain = AppTheme.dynamicText;
    final textMuted = AppTheme.dynamicTextMuted;
    final border = AppTheme.dynamicBorder;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: cardBg,
        foregroundColor: textMain,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          tooltip: 'Volver',
          onPressed: () => _handleBack(context),
        ),
        title: Text(
          'Privacidad, IA y Terceros',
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
            constraints: const BoxConstraints(maxWidth: 820),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
              children: [
                _buildHeaderCard(cardBg, border, textMain, textMuted),
                const SizedBox(height: 16),
                for (final section in LegalComplianceConstants.privacySections) ...[
                  _LegalSectionCard(section: section),
                  const SizedBox(height: 14),
                ],
                _ThirdPartySectionCard(
                  cardBg: cardBg,
                  border: border,
                  textMain: textMain,
                  textMuted: textMuted,
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  onPressed: () => context.push('/account-deletion'),
                  icon: const Icon(Symbols.delete_forever, color: AppTheme.errorRed),
                  label: const Text(
                    'Ver procedimiento de eliminación de cuenta y datos',
                    style: TextStyle(
                      color: AppTheme.errorRed,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: OutlinedButton.styleFrom(
                    side: BorderSide(color: AppTheme.errorRed.withValues(alpha: 0.5)),
                    padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 16),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCard(
    Color cardBg,
    Color border,
    Color textMain,
    Color textMuted,
  ) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.primary.withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: AppTheme.primary.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.primary.withValues(alpha: 0.4)),
            ),
            child: Text(
              'VERSIÓN ${LegalComplianceConstants.currentPrivacyPolicyVersion}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: AppTheme.primary,
                letterSpacing: 0.5,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Política de Privacidad y Transparencia Digital',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: textMain,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${LegalComplianceConstants.platformName} • ${LegalComplianceConstants.organizationName}\nActualizado: ${LegalComplianceConstants.lastUpdatedLabel}',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              color: textMuted,
              height: 1.45,
            ),
          ),
        ],
      ),
    );
  }
}

class _LegalSectionCard extends StatelessWidget {
  const _LegalSectionCard({required this.section});

  final LegalInfoSection section;

  @override
  Widget build(BuildContext context) {
    final textMain = AppTheme.dynamicText;
    final textMuted = AppTheme.dynamicTextMuted;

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
          Text(
            section.title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.mintNeon,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            section.summary,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: textMain,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 10),
          for (final bullet in section.bullets)
            Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 6),
                    child: Icon(Icons.circle, size: 6, color: AppTheme.primary),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      bullet,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12.5,
                        color: textMuted,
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

class _ThirdPartySectionCard extends StatelessWidget {
  const _ThirdPartySectionCard({
    required this.cardBg,
    required this.border,
    required this.textMain,
    required this.textMuted,
  });

  final Color cardBg;
  final Color border;
  final Color textMain;
  final Color textMuted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            '5. Terceros y APIs Vinculadas que Procesan Datos',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15.5,
              fontWeight: FontWeight.w800,
              color: AppTheme.mintNeon,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Para operar autenticación, almacenamiento, asistencia inteligente, notificaciones y actualizaciones, la aplicación se integra con los siguientes servicios externos:',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: textMain,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 12),
          for (final item in LegalComplianceConstants.thirdParties)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppTheme.dynamicBackground,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: textMain,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Finalidad: ${item.purpose}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: textMuted,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Datos tratados: ${item.dataShared}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: textMuted,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          Text(
            'UMBRAL - IMMUJER no utiliza redes publicitarias, analítica comercial de terceros ni pasarelas automáticas de pago con tarjeta.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontStyle: FontStyle.italic,
              color: textMuted,
            ),
          ),
        ],
      ),
    );
  }
}
