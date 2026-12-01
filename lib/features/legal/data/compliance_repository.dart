import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:umbral_immujer/features/legal/domain/legal_compliance_constants.dart';
import 'package:umbral_immujer/features/teacher/data/attendance_offline_service.dart';
import 'package:umbral_immujer/src/core/config/supabase_config.dart';
import 'package:umbral_immujer/src/core/services/app_update_service.dart';

/// Repositorio encargado del registro de consentimiento legal/IA y
/// de la ejecución segura de eliminación integral de cuenta y datos.
class ComplianceRepository {
  ComplianceRepository([SupabaseClient? client])
      : _supabase = client ?? SupabaseConfig.client;

  final SupabaseClient _supabase;

  static const String _aiAckPrefix = 'umbral_ai_disclosure_ack_v1_';

  /// Registra el consentimiento de Política de Privacidad y/o uso de IA en Supabase.
  Future<void> recordConsent({
    String policyVersion = LegalComplianceConstants.currentPrivacyPolicyVersion,
    required bool acceptAi,
    String source = 'app',
  }) async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      throw Exception('Debes iniciar sesión para registrar tu consentimiento.');
    }

    await _supabase.rpc(
      'registrar_consentimiento_privacidad',
      params: {
        'p_policy_version': policyVersion,
        'p_accept_ai': acceptAi,
        'p_source': source,
      },
    );

    if (acceptAi) {
      await markAiDisclosureAcknowledgedLocally(user.id);
    }
  }

  /// Verifica si el usuario ya reconoció el aviso de Inteligencia Artificial localmente.
  Future<bool> hasAcknowledgedAiLocally(String? userId) async {
    if (userId == null || userId.trim().isEmpty) return false;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool('$_aiAckPrefix$userId') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// Guarda en almacenamiento local que el usuario ya vio y aceptó el aviso de IA.
  Future<void> markAiDisclosureAcknowledgedLocally(String? userId) async {
    if (userId == null || userId.trim().isEmpty) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('$_aiAckPrefix$userId', true);
    } catch (_) {}
  }

  /// Ejecuta la eliminación definitiva de la cuenta autenticada y purga todos sus datos.
  Future<void> deleteMyAccount({required String confirmation}) async {
    final user = _supabase.auth.currentUser;
    if (user == null) {
      throw Exception('No existe una sesión activa para eliminar.');
    }

    final cleanConfirm = confirmation.trim().toUpperCase();
    if (cleanConfirm != LegalComplianceConstants.deletionConfirmationWord) {
      throw Exception(
        'Debes escribir ${LegalComplianceConstants.deletionConfirmationWord} para confirmar.',
      );
    }

    final response = await _supabase.functions.invoke(
      'delete-my-account',
      body: {'confirmation': cleanConfirm},
    );

    if (response.status < 200 || response.status >= 300) {
      final msg = _extractErrorMessage(response.data) ??
          'No se pudo completar la eliminación de la cuenta.';
      throw Exception(msg);
    }

    final data = response.data;
    if (data is Map && data['success'] != true) {
      throw Exception(
        _extractErrorMessage(data) ??
            'El servidor rechazó la solicitud de eliminación.',
      );
    }

    // Limpiar caché offline local y preferencias del usuario en el dispositivo
    await _clearLocalDeviceData(user.id);
    AppUpdateService.resetSessionCheck();

    try {
      await _supabase.auth.signOut(scope: SignOutScope.local);
    } catch (_) {
      try {
        await _supabase.auth.signOut();
      } catch (_) {}
    }
  }

  Future<void> _clearLocalDeviceData(String userId) async {
    await AttendanceOfflineService.instance.clearAllLocalData();
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('$_aiAckPrefix$userId');
      await prefs.remove('umbral_theme_mode');
    } catch (_) {}
  }

  String? _extractErrorMessage(dynamic raw) {
    if (raw is Map && raw['error'] != null) {
      return raw['error'].toString();
    }
    if (raw is String && raw.trim().isNotEmpty) {
      try {
        final parsed = jsonDecode(raw);
        if (parsed is Map && parsed['error'] != null) {
          return parsed['error'].toString();
        }
      } catch (_) {}
      return raw;
    }
    return null;
  }
}
