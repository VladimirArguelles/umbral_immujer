import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';
import 'package:umbral_immujer/src/core/utils/error_sanitizer.dart';
import 'package:umbral_immujer/src/features/auth/data/auth_repository.dart';

/// Widget reutilizable de UMBRAL para restablecer o cambiar la contraseña.
///
/// Presenta los campos **Nueva Contraseña**, **Repite Contraseña**, indicadores en
/// vivo de seguridad y el botón **GUARDAR**, utilizando los tokens cromáticos
/// oficiales de [AppTheme] y superficie glassmorphic.
class PasswordResetFormWidget extends StatefulWidget {
  const PasswordResetFormWidget({
    super.key,
    required this.onSavePassword,
    this.title = 'Restablecer Contraseña',
    this.subtitle = 'Define tu nueva clave de acceso y confírmala para guardar.',
    this.saveButtonLabel = 'GUARDAR',
    this.secondaryActionLabel,
    this.onSecondaryAction,
    this.showGlassSurface = true,
  });

  final Future<void> Function(String newPassword) onSavePassword;
  final String title;
  final String subtitle;
  final String saveButtonLabel;
  final String? secondaryActionLabel;
  final VoidCallback? onSecondaryAction;
  final bool showGlassSurface;

  /// Muestra el widget dentro de un diálogo modal adaptado a la identidad visual
  /// de UMBRAL y devuelve `true` si la contraseña se guardó con éxito.
  static Future<bool?> showDialogModal(
    BuildContext context, {
    required Future<void> Function(String newPassword) onSavePassword,
    String title = 'Cambiar Contraseña',
    String subtitle = 'Ingresa tu nueva clave de acceso y confírmala para guardar.',
    String saveButtonLabel = 'GUARDAR',
  }) {
    return showDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        elevation: 0,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 440),
          child: SingleChildScrollView(
            child: PasswordResetFormWidget(
              title: title,
              subtitle: subtitle,
              saveButtonLabel: saveButtonLabel,
              secondaryActionLabel: 'Cancelar',
              onSecondaryAction: () => Navigator.of(ctx).pop(false),
              onSavePassword: (newPassword) async {
                await onSavePassword(newPassword);
                if (ctx.mounted) {
                  Navigator.of(ctx).pop(true);
                }
              },
            ),
          ),
        ),
      ),
    );
  }

  @override
  State<PasswordResetFormWidget> createState() =>
      _PasswordResetFormWidgetState();
}

class _PasswordResetFormWidgetState extends State<PasswordResetFormWidget> {
  final _formKey = GlobalKey<FormState>();
  final _newPasswordController = TextEditingController();
  final _repeatPasswordController = TextEditingController();

  bool _obscureNew = true;
  bool _obscureRepeat = true;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _newPasswordController.addListener(_onFieldChanged);
    _repeatPasswordController.addListener(_onFieldChanged);
  }

  @override
  void dispose() {
    _newPasswordController.removeListener(_onFieldChanged);
    _repeatPasswordController.removeListener(_onFieldChanged);
    _newPasswordController.dispose();
    _repeatPasswordController.dispose();
    super.dispose();
  }

  void _onFieldChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  Future<void> _handleSubmit() async {
    if (_isSaving) return;
    if (!_formKey.currentState!.validate()) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      final cleanPassword = _newPasswordController.text.trim();
      await widget.onSavePassword(cleanPassword);
      if (!mounted) return;
      setState(() => _isSaving = false);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = ErrorSanitizer.toUserMessage(
          e,
          fallback: 'No se pudo actualizar la contraseña.',
        );
      });
    }
  }

  InputDecoration _buildInputDecoration({
    required bool isDark,
    required String hintText,
    required IconData prefixIcon,
    required bool isObscured,
    required VoidCallback onToggleObscure,
  }) {
    final fillColor =
        isDark ? AppTheme.surfaceContainerLowest : const Color(0xFFF8FAFC);
    final borderColor = AppTheme.dynamicBorder;
    final muted = AppTheme.dynamicTextMuted;

    final baseBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(color: borderColor),
    );

    return InputDecoration(
      hintText: hintText,
      hintStyle: TextStyle(color: muted, fontSize: 13.5),
      prefixIcon: Icon(prefixIcon, color: AppTheme.primary, size: 20),
      suffixIcon: IconButton(
        tooltip: isObscured ? 'Mostrar contraseña' : 'Ocultar contraseña',
        icon: Icon(
          isObscured ? Icons.visibility_off_rounded : Icons.visibility_rounded,
          color: muted,
          size: 20,
        ),
        onPressed: _isSaving ? null : onToggleObscure,
      ),
      filled: true,
      fillColor: fillColor,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      border: baseBorder,
      enabledBorder: baseBorder,
      focusedBorder: baseBorder.copyWith(
        borderSide: const BorderSide(color: AppTheme.primary, width: 1.8),
      ),
      errorBorder: baseBorder.copyWith(
        borderSide: const BorderSide(color: AppTheme.errorRed),
      ),
      focusedErrorBorder: baseBorder.copyWith(
        borderSide: const BorderSide(color: AppTheme.errorRed, width: 1.8),
      ),
      errorStyle: const TextStyle(color: AppTheme.errorRed, fontSize: 12),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textMain = AppTheme.dynamicText;
    final textMuted = AppTheme.dynamicTextMuted;
    final cardBg = AppTheme.dynamicCard;

    final passwordText = _newPasswordController.text.trim();
    final repeatText = _repeatPasswordController.text.trim();
    final hasMinLength = passwordText.length >= 8;
    final hasLetterAndNumber =
        passwordText.contains(RegExp(r'[a-zA-Z]')) &&
        passwordText.contains(RegExp(r'[0-9]'));
    final passwordsMatch =
        passwordText.isNotEmpty &&
        repeatText.isNotEmpty &&
        passwordText == repeatText;

    final formContent = Form(
      key: _formKey,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: AppTheme.primary.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: AppTheme.primary.withValues(alpha: 0.4),
                  ),
                ),
                child: const Icon(
                  Symbols.lock_reset,
                  color: AppTheme.primary,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.title,
                      style: GoogleFonts.plusJakartaSans(
                        color: textMain,
                        fontSize: 19,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      widget.subtitle,
                      style: GoogleFonts.plusJakartaSans(
                        color: textMuted,
                        fontSize: 12.5,
                        height: 1.35,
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
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: AppTheme.errorRed.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: AppTheme.errorRed.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.error_outline_rounded,
                    color: AppTheme.errorRed,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      _errorMessage!,
                      style: GoogleFonts.plusJakartaSans(
                        color: AppTheme.errorRed,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],
          Text(
            'Nueva Contraseña',
            style: GoogleFonts.plusJakartaSans(
              color: textMain,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            key: const ValueKey('password_reset_new_field'),
            controller: _newPasswordController,
            obscureText: _obscureNew,
            enabled: !_isSaving,
            textInputAction: TextInputAction.next,
            style: GoogleFonts.plusJakartaSans(color: textMain, fontSize: 14),
            decoration: _buildInputDecoration(
              isDark: isDark,
              hintText: 'Mínimo 8 caracteres, letras y números',
              prefixIcon: Icons.lock_outline_rounded,
              isObscured: _obscureNew,
              onToggleObscure: () => setState(() => _obscureNew = !_obscureNew),
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'Ingresa la nueva contraseña';
              }
              return AuthRepository.validatePasswordStrength(val);
            },
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _RequirementChip(label: '8+ caracteres', met: hasMinLength),
              _RequirementChip(
                label: 'Letras y números',
                met: hasLetterAndNumber,
              ),
              _RequirementChip(label: 'Coinciden', met: passwordsMatch),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'Repite Contraseña',
            style: GoogleFonts.plusJakartaSans(
              color: textMain,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          TextFormField(
            key: const ValueKey('password_reset_repeat_field'),
            controller: _repeatPasswordController,
            obscureText: _obscureRepeat,
            enabled: !_isSaving,
            textInputAction: TextInputAction.done,
            onFieldSubmitted: (_) => _handleSubmit(),
            style: GoogleFonts.plusJakartaSans(color: textMain, fontSize: 14),
            decoration: _buildInputDecoration(
              isDark: isDark,
              hintText: 'Vuelve a escribir tu nueva contraseña',
              prefixIcon: Symbols.verified_user,
              isObscured: _obscureRepeat,
              onToggleObscure: () =>
                  setState(() => _obscureRepeat = !_obscureRepeat),
            ),
            validator: (val) {
              if (val == null || val.trim().isEmpty) {
                return 'Repite la nueva contraseña';
              }
              if (val.trim() != _newPasswordController.text.trim()) {
                return 'Las contraseñas no coinciden';
              }
              return null;
            },
          ),
          const SizedBox(height: 22),
          ElevatedButton(
            key: const ValueKey('password_reset_save_button'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.primary,
              foregroundColor: AppTheme.onPrimaryContainer,
              disabledBackgroundColor: AppTheme.primary.withValues(alpha: 0.45),
              padding: const EdgeInsets.symmetric(vertical: 14),
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            onPressed: _isSaving ? null : _handleSubmit,
            child: _isSaving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: AppTheme.onPrimary,
                    ),
                  )
                : Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.save_rounded, size: 19),
                      const SizedBox(width: 8),
                      Text(
                        widget.saveButtonLabel,
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w800,
                          fontSize: 14,
                          letterSpacing: 0.8,
                        ),
                      ),
                    ],
                  ),
          ),
          if (widget.secondaryActionLabel != null &&
              widget.onSecondaryAction != null) ...[
            const SizedBox(height: 10),
            TextButton(
              onPressed: _isSaving ? null : widget.onSecondaryAction,
              child: Text(
                widget.secondaryActionLabel!,
                style: GoogleFonts.plusJakartaSans(
                  color: AppTheme.primary,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ],
      ),
    );

    if (!widget.showGlassSurface) {
      return formContent;
    }

    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.12),
            blurRadius: 28,
            offset: const Offset(0, 12),
          ),
          if (isDark)
            BoxShadow(
              color: AppTheme.primary.withValues(alpha: 0.12),
              blurRadius: 24,
              spreadRadius: -4,
            ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(22),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: cardBg.withValues(alpha: isDark ? 0.9 : 0.97),
              borderRadius: BorderRadius.circular(22),
              border: Border.all(
                color: isDark
                    ? AppTheme.primary.withValues(alpha: 0.28)
                    : AppTheme.dynamicBorder,
              ),
            ),
            child: formContent,
          ),
        ),
      ),
    );
  }
}

class _RequirementChip extends StatelessWidget {
  const _RequirementChip({required this.label, required this.met});

  final String label;
  final bool met;

  @override
  Widget build(BuildContext context) {
    final color = met ? AppTheme.mintNeon : AppTheme.dynamicTextMuted;
    final bgColor = met
        ? AppTheme.mintNeon.withValues(alpha: 0.14)
        : AppTheme.dynamicSurfaceHighest.withValues(alpha: 0.65);
    final borderColor = met
        ? AppTheme.mintNeon.withValues(alpha: 0.45)
        : AppTheme.dynamicBorder;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 180),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            met ? Icons.check_circle_rounded : Icons.circle_outlined,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 5),
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              color: color,
              fontSize: 11.5,
              fontWeight: met ? FontWeight.w700 : FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
