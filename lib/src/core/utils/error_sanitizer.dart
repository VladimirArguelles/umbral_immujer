import 'dart:async';
import 'dart:io';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Utilidad centralizada para mapear excepciones técnicas a mensajes seguros
/// comprensibles para el usuario final sin filtrar detalles internos (SQL,
/// tablas, rutas, stack traces o URLs de infraestructura).
class ErrorSanitizer {
  ErrorSanitizer._();

  static const String defaultUserMessage =
      'No se pudo completar la operación en este momento. Intenta nuevamente.';

  static final RegExp _internalMarkers = RegExp(
    r'(postgres|postgrest|supabase|sqlstate|pg_|exception:|stateerror:|rangeerror:|typeerror:|nosuchmethoderror:|formatexception:|stacktrace|https?://|package:|dart:|errno\s*=|statuscode|socketexception|clientexception|handshakeexception|row-level security|violates|relation\s+"|column\s+"|syntax error|constraint|database|query|payload|request id|jwt)',
    caseSensitive: false,
  );

  /// Devuelve un mensaje seguro para mostrar al usuario en UI (SnackBar/Dialog/Text).
  static String toUserMessage(
    Object? error, {
    String fallback = defaultUserMessage,
  }) {
    if (error == null) return fallback;

    if (error is TimeoutException) {
      return 'La operación tardó demasiado tiempo. Verifica tu conexión e intenta nuevamente.';
    }

    if (error is SocketException || error is HandshakeException) {
      return 'Error de conexión con el servidor. Verifica tu acceso a internet e intenta nuevamente.';
    }

    if (error is PostgrestException) {
      return _mapPostgrestError(error, fallback: fallback);
    }

    if (error is StorageException) {
      return _mapStorageError(error, fallback: fallback);
    }

    if (error is AuthException) {
      return _mapAuthError(error, fallback: fallback);
    }

    if (error is FunctionException) {
      return _mapFunctionError(error, fallback: fallback);
    }

    var raw = error.toString().trim();
    raw = raw
        .replaceFirst(RegExp(r'^Exception:\s*'), '')
        .replaceFirst(RegExp(r'^StateError:\s*'), '')
        .trim();

    if (raw.isEmpty) return fallback;

    final lower = raw.toLowerCase();
    if (_looksLikeNetworkError(lower)) {
      return 'Error de conexión con el servidor. Verifica tu acceso a internet e intenta nuevamente.';
    }
    if (lower.contains('42501') ||
        lower.contains('permission denied') ||
        lower.contains('row-level security')) {
      return 'No tienes permisos suficientes para realizar esta operación.';
    }
    if (lower.contains('jwt') &&
        (lower.contains('expired') || lower.contains('invalid'))) {
      return 'Tu sesión ha expirado o no es válida. Inicia sesión nuevamente.';
    }

    if (_internalMarkers.hasMatch(raw) || raw.contains('\n')) {
      return fallback;
    }

    return raw;
  }

  /// Combina una etiqueta contextual de módulo con el mensaje sanitizado.
  static String withContext(
    String prefix,
    Object? error, {
    String? fallbackDetail,
  }) {
    final safeDetail = toUserMessage(
      error,
      fallback: fallbackDetail ?? defaultUserMessage,
    );
    if (prefix.trim().isEmpty) return safeDetail;
    return '$prefix: $safeDetail';
  }

  static bool _looksLikeNetworkError(String lower) {
    return lower.contains('socketexception') ||
        lower.contains('failed host lookup') ||
        lower.contains('connection closed') ||
        lower.contains('connection reset') ||
        lower.contains('connection abort') ||
        lower.contains('connection timed out') ||
        lower.contains('timed out') ||
        lower.contains('broken pipe') ||
        lower.contains('network is unreachable') ||
        lower.contains('clientexception');
  }

  static String _mapPostgrestError(
    PostgrestException error, {
    required String fallback,
  }) {
    final code = (error.code ?? '').trim();
    final msg = error.message.toLowerCase();

    if (code == '42501' || msg.contains('row-level security')) {
      return 'No tienes permisos suficientes para realizar esta operación.';
    }
    if (code == '23505' || msg.contains('duplicate key')) {
      return 'Ya existe un registro con estos mismos datos.';
    }
    if (code == '23503' || msg.contains('foreign key')) {
      return 'No se puede completar la operación porque el registro está vinculado a otros datos.';
    }
    if (code == '23502' || code == '23514' || code == '22P02') {
      return 'Alguno de los datos ingresados no cumple el formato o restricciones requeridas.';
    }
    return fallback;
  }

  static String _mapStorageError(
    StorageException error, {
    required String fallback,
  }) {
    final msg = error.message.toLowerCase();
    if (error.statusCode == '401' ||
        error.statusCode == '403' ||
        msg.contains('unauthorized') ||
        msg.contains('row-level security')) {
      return 'No tienes permisos para acceder o subir archivos en este módulo.';
    }
    if (error.statusCode == '413' || msg.contains('size') || msg.contains('large')) {
      return 'El archivo supera el tamaño máximo permitido.';
    }
    if (msg.contains('mime') || msg.contains('type')) {
      return 'El formato de archivo seleccionado no está permitido.';
    }
    if (error.statusCode == '404' || msg.contains('not found')) {
      return 'El archivo solicitado no se encuentra disponible.';
    }
    return fallback;
  }

  static String _mapAuthError(
    AuthException error, {
    required String fallback,
  }) {
    final lower = error.message.toLowerCase();
    if (lower.contains('invalid login credentials')) {
      return 'Correo o contraseña incorrectos. Verifica tus datos.';
    }
    if (lower.contains('user is banned')) {
      return 'Tu acceso temporal ha sido revocado o suspendido por el administrador.';
    }
    if (lower.contains('rate limit') ||
        lower.contains('too many requests') ||
        error.statusCode == '429') {
      return 'Has alcanzado el límite de intentos permitidos. Espera unos minutos antes de reintentar.';
    }
    if (lower.contains('email not confirmed')) {
      return 'Debes confirmar tu correo electrónico antes de iniciar sesión.';
    }
    if (lower.contains('already registered') ||
        lower.contains('already been registered')) {
      return 'Ya existe una cuenta registrada con este correo electrónico.';
    }
    if (lower.contains('weak password') || lower.contains('password should be')) {
      return 'La contraseña no cumple con los requisitos mínimos de seguridad.';
    }
    if (lower.contains('token') &&
        (lower.contains('expired') || lower.contains('invalid'))) {
      return 'El código o enlace ha expirado o es inválido. Solicita uno nuevo.';
    }
    if (_looksLikeNetworkError(lower)) {
      return 'Error de conexión con el servicio de autenticación.';
    }
    return fallback;
  }

  static String _mapFunctionError(
    FunctionException error, {
    required String fallback,
  }) {
    final details = error.details;
    if (details is Map) {
      final candidate = (details['message'] ?? details['error'])?.toString().trim();
      if (candidate != null &&
          candidate.isNotEmpty &&
          candidate.length <= 240 &&
          !_internalMarkers.hasMatch(candidate)) {
        return candidate;
      }
    }
    if (error.status == 401) {
      return 'Tu sesión ha expirado. Inicia sesión nuevamente.';
    }
    if (error.status == 403) {
      return 'No tienes permisos suficientes para ejecutar esta acción.';
    }
    if (error.status == 429) {
      return 'Has alcanzado el límite de intentos permitidos. Espera unos minutos antes de reintentar.';
    }
    return fallback;
  }
}
