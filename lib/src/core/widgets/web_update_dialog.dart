import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';

import '../services/web_update_service.dart';
import '../theme/app_theme.dart';

/// Diálogo Material 3 controlado para notificar actualizaciones Web en GitHub Pages.
///
/// Nunca recarga automáticamente: pide al usuario guardar sus cambios y pulsar
/// "Actualizar ahora" (respetando el modo bloqueante si la actualización es obligatoria).
class WebUpdateDialog extends StatefulWidget {
  final WebUpdateCheckResult checkResult;
  final Future<void> Function()? onApplyUpdate;

  const WebUpdateDialog({
    super.key,
    required this.checkResult,
    this.onApplyUpdate,
  });

  static bool _isShowing = false;
  static String? _activeVersionKey;

  static Future<void> show(
    BuildContext context,
    WebUpdateCheckResult checkResult, {
    Future<void> Function()? onApplyUpdate,
  }) async {
    if (!context.mounted) return;
    final key = checkResult.remoteInfo.versionKey;
    if (_isShowing && _activeVersionKey == key) return;
    if (_isShowing) return;

    _isShowing = true;
    _activeVersionKey = key;
    try {
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        barrierDismissible: !checkResult.isMandatory,
        builder: (_) => WebUpdateDialog(
          checkResult: checkResult,
          onApplyUpdate: onApplyUpdate,
        ),
      );
    } finally {
      _isShowing = false;
      _activeVersionKey = null;
    }
  }

  @override
  State<WebUpdateDialog> createState() => _WebUpdateDialogState();
}

class _WebUpdateDialogState extends State<WebUpdateDialog> {
  bool _isReloading = false;

  Future<void> _handleApplyUpdate() async {
    if (_isReloading) return;
    setState(() => _isReloading = true);
    try {
      final callback = widget.onApplyUpdate;
      if (callback != null) {
        await callback();
      } else {
        await WebUpdateService.instance.applyUpdate();
      }
    } finally {
      if (mounted) {
        setState(() => _isReloading = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? const Color(0xFF1E2235) : Colors.white;
    final titleColor = isDark ? Colors.white : const Color(0xFF111827);
    final subtitleColor =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B);
    final accent =
        widget.checkResult.isMandatory
            ? AppTheme.warningOrange
            : AppTheme.primary;

    return PopScope(
      canPop: !widget.checkResult.isMandatory && !_isReloading,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop && !widget.checkResult.isMandatory) {
          WebUpdateService.instance.dismissVersion(
            widget.checkResult.remoteInfo.versionKey,
          );
        }
      },
      child: Dialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        backgroundColor: cardBg,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: accent.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Icon(
                        Symbols.system_update_alt,
                        color: accent,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.checkResult.isMandatory
                                ? 'Actualización Obligatoria'
                                : 'Actualización Disponible',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: titleColor,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: accent.withValues(alpha: 0.15),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  'v${widget.checkResult.remoteDisplayVersion}',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: accent,
                                  ),
                                ),
                              ),
                              Text(
                                'Actual: v${widget.checkResult.currentDisplayVersion}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  color: subtitleColor,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: accent.withValues(alpha: 0.32)),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        widget.checkResult.isMandatory
                            ? Icons.warning_amber_rounded
                            : Icons.info_outline_rounded,
                        size: 18,
                        color: accent,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Hay una nueva versión disponible. Guarda tus cambios y actualiza.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            height: 1.4,
                            color: titleColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.checkResult.releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Text(
                    'Novedades de la versión:',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: titleColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    constraints: const BoxConstraints(maxHeight: 120),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF131722)
                          : const Color(0xFFF8FAFC),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF2E384D)
                            : const Color(0xFFE2E8F0),
                      ),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        widget.checkResult.releaseNotes,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          height: 1.4,
                          color: subtitleColor,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 20),
                FilledButton.icon(
                  style: FilledButton.styleFrom(
                    backgroundColor: accent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 1,
                  ),
                  onPressed: _isReloading ? null : _handleApplyUpdate,
                  icon: _isReloading
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            valueColor: AlwaysStoppedAnimation<Color>(
                              Colors.white,
                            ),
                          ),
                        )
                      : const Icon(Symbols.refresh, size: 20),
                  label: Text(
                    _isReloading ? 'Actualizando...' : 'Actualizar ahora',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w800,
                      fontSize: 13.5,
                    ),
                  ),
                ),
                if (!widget.checkResult.isMandatory && !_isReloading) ...[
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () {
                      WebUpdateService.instance.dismissVersion(
                        widget.checkResult.remoteInfo.versionKey,
                      );
                      Navigator.of(context).pop();
                    },
                    child: Text(
                      'Recordarme más tarde',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: subtitleColor,
                      ),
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
