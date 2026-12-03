import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:umbral_immujer/src/core/utils/app_logger.dart';

/// Resultado puro del análisis de una URI entrante para detectar flujos de
/// recuperación de contraseña (PKCE `code`, `token_hash`, implícito o errores).
class RecoveryUriInspection {
  final bool isRecoveryUri;
  final bool hasAuthPayload;
  final String? code;
  final String? tokenHash;
  final String? type;
  final String? error;
  final String? errorCode;
  final String? errorDescription;

  const RecoveryUriInspection({
    required this.isRecoveryUri,
    required this.hasAuthPayload,
    this.code,
    this.tokenHash,
    this.type,
    this.error,
    this.errorCode,
    this.errorDescription,
  });

  bool get hasError =>
      (error != null && error!.isNotEmpty) ||
      (errorCode != null && errorCode!.isNotEmpty) ||
      (errorDescription != null && errorDescription!.isNotEmpty);

  bool get hasTokenHashRecovery =>
      tokenHash != null &&
      tokenHash!.isNotEmpty &&
      (type == null || type == 'recovery');

  bool get hasCodeOrTokenExchange =>
      (code != null && code!.isNotEmpty) || hasTokenHashRecovery;
}

/// Coordina de forma centralizada los enlaces profundos (Web y Móvil) y eventos
/// de recuperación de contraseña de Supabase Auth, evitando condiciones de carrera
/// entre `Supabase.initialize()` y `GoRouter`.
class PasswordRecoveryCoordinator extends ChangeNotifier {
  PasswordRecoveryCoordinator._();

  static final PasswordRecoveryCoordinator instance =
      PasswordRecoveryCoordinator._();

  static const Duration _exchangeSafetyTimeout = Duration(seconds: 12);

  SupabaseClient? _client;
  StreamSubscription<AuthState>? _authSubscription;
  Timer? _exchangeTimeoutTimer;

  bool _pendingNavigation = false;
  bool _isExchangingLink = false;
  bool _capturedCodeExchangeAttempt = false;
  bool _suppressAutoNavigation = false;
  String? _pendingTokenHash;
  String? _linkErrorMessage;
  String? _lastHandledTokenHash;
  String? _lastPrimedUri;

  bool get pendingNavigation => _pendingNavigation;
  bool get isExchangingLink => _isExchangingLink;
  String? get linkErrorMessage => _linkErrorMessage;

  /// Determina si una URI corresponde a un enlace de recuperación de contraseña.
  static RecoveryUriInspection inspectUri(Uri uri) {
    final params = <String, String>{};
    params.addAll(uri.queryParameters);

    if (uri.fragment.isNotEmpty) {
      final fragmentAsQuery = uri.fragment.contains('=') &&
              !uri.fragment.startsWith('/')
          ? Uri(query: uri.fragment).queryParameters
          : Uri.tryParse(uri.fragment)?.queryParameters ?? const {};
      params.addAll(fragmentAsQuery);
    }

    final fragmentPath = uri.fragment.isNotEmpty
        ? (Uri.tryParse(uri.fragment)?.path ?? '')
        : '';

    final normalizedPath = uri.path.toLowerCase();
    final normalizedFragmentPath = fragmentPath.toLowerCase();
    final normalizedHost = uri.host.toLowerCase();

    final targetsResetRoute =
        normalizedHost == 'reset-password' ||
        normalizedPath == '/reset-password' ||
        normalizedPath.endsWith('/reset-password') ||
        normalizedFragmentPath == '/reset-password' ||
        normalizedFragmentPath.endsWith('/reset-password');

    final code = _cleanParam(params['code']);
    final tokenHash = _cleanParam(params['token_hash']);
    final accessToken = _cleanParam(params['access_token']);
    final type = _cleanParam(params['type'])?.toLowerCase();
    final error = _cleanParam(params['error']);
    final errorCode = _cleanParam(params['error_code']);
    final errorDescription = _cleanParam(params['error_description']);

    final hasAuthPayload =
        code != null ||
        tokenHash != null ||
        accessToken != null ||
        error != null ||
        errorCode != null ||
        errorDescription != null;

    // En UMBRAL el único callback Auth por enlace de correo es recuperación de contraseña.
    final isRecoveryUri =
        targetsResetRoute ||
        type == 'recovery' ||
        code != null ||
        tokenHash != null ||
        (accessToken != null && type == 'recovery') ||
        error != null ||
        errorCode != null;

    return RecoveryUriInspection(
      isRecoveryUri: isRecoveryUri,
      hasAuthPayload: hasAuthPayload,
      code: code,
      tokenHash: tokenHash,
      type: type,
      error: error,
      errorCode: errorCode,
      errorDescription: errorDescription,
    );
  }

  static bool isRecoveryDeepLink(Uri uri) {
    return inspectUri(uri).isRecoveryUri;
  }

  static String? _cleanParam(String? value) {
    final trimmed = value?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed;
  }

  /// Convierte errores de redirección o intercambio PKCE de Supabase Auth en
  /// mensajes claros en español para la pantalla de restablecimiento.
  static String formatRecoveryErrorMessage({
    String? errorCode,
    String? errorDescription,
    String? rawMessage,
  }) {
    final combined = [
      errorCode ?? '',
      errorDescription ?? '',
      rawMessage ?? '',
    ].join(' ').toLowerCase();

    if (combined.contains('code verifier') ||
        combined.contains('code_verifier')) {
      return 'Este enlace debe abrirse en el mismo dispositivo y navegador (o app) donde solicitaste recuperar tu contraseña. Solicita un nuevo correo desde este dispositivo o ingresa el código de verificación.';
    }

    if (combined.contains('otp_expired') ||
        combined.contains('expired') ||
        combined.contains('invalid') ||
        combined.contains('not found')) {
      return 'El enlace de recuperación ya fue utilizado, no es válido o expiró por límite de tiempo. Por favor, solicita uno nuevo.';
    }

    if (combined.contains('access_denied')) {
      return 'No se pudo validar el enlace de recuperación. Solicita un nuevo correo de recuperación e inténtalo nuevamente.';
    }

    return 'No se pudo validar el enlace de recuperación. Solicita uno nuevo para continuar.';
  }

  /// Prepara el estado inicial sin disparar aún verificación de red ni notificaciones,
  /// evitando parpadeos antes de que `Supabase.initialize()` o `app_links` emitan el URI.
  void primeFromPlatformUri(Uri uri) {
    final uriString = uri.toString();
    if (_lastPrimedUri == uriString) return;

    final inspection = inspectUri(uri);
    if (!inspection.isRecoveryUri) return;

    _lastPrimedUri = uriString;
    _pendingNavigation = true;
    if (inspection.hasError) {
      _isExchangingLink = false;
      _linkErrorMessage = formatRecoveryErrorMessage(
        errorCode: inspection.errorCode,
        errorDescription: inspection.errorDescription,
        rawMessage: inspection.error,
      );
      return;
    }

    if (inspection.hasCodeOrTokenExchange) {
      _linkErrorMessage = null;
      _capturedCodeExchangeAttempt = true;
      _startExchangingState();
    }
  }

  /// Captura el estado de la URI inicial antes o durante la inicialización de Supabase.
  /// Devuelve `true` si `supabase_flutter` debe procesar la URI mediante `getSessionFromUrl`.
  bool handleIncomingUri(Uri uri) {
    final inspection = inspectUri(uri);
    if (!inspection.isRecoveryUri) {
      return false;
    }

    if (inspection.hasError) {
      _cancelExchangeTimeout();
      _isExchangingLink = false;
      _capturedCodeExchangeAttempt = false;
      _pendingTokenHash = null;
      _pendingNavigation = true;
      _linkErrorMessage = formatRecoveryErrorMessage(
        errorCode: inspection.errorCode,
        errorDescription: inspection.errorDescription,
        rawMessage: inspection.error,
      );
      notifyListeners();
      // Devolvemos false para evitar que supabase_flutter vuelva a lanzar excepción no capturada.
      return false;
    }

    if (inspection.hasTokenHashRecovery) {
      final tokenHash = inspection.tokenHash!;
      if (_lastHandledTokenHash == tokenHash) {
        return false;
      }
      _lastHandledTokenHash = tokenHash;
      _pendingTokenHash = tokenHash;
      _linkErrorMessage = null;
      _pendingNavigation = true;
      _startExchangingState();
      notifyListeners();
      unawaited(_verifyPendingTokenHashIfReady());
      // `supabase_flutter` no soporta `token_hash` en `getSessionFromUrl`.
      return false;
    }

    if (inspection.code != null || inspection.hasAuthPayload) {
      _linkErrorMessage = null;
      _pendingNavigation = true;
      _capturedCodeExchangeAttempt = true;
      _startExchangingState();
      notifyListeners();
      return true;
    }

    // Deep link al host/ruta `/reset-password` sin parámetros de token.
    _pendingNavigation = true;
    notifyListeners();
    return false;
  }

  /// Vincula el coordinador al `SupabaseClient` inmediatamente después de `Supabase.initialize()`.
  void attach(SupabaseClient client) {
    if (_client == client && _authSubscription != null) {
      return;
    }

    unawaited(_authSubscription?.cancel());
    _client = client;

    if (_linkErrorMessage == null &&
        client.auth.currentSession != null &&
        _capturedCodeExchangeAttempt) {
      _cancelExchangeTimeout();
      _isExchangingLink = false;
      _capturedCodeExchangeAttempt = false;
      _linkErrorMessage = null;
      _pendingNavigation = true;
    } else if (kIsWeb &&
        _capturedCodeExchangeAttempt &&
        client.auth.currentSession == null &&
        _pendingTokenHash == null &&
        _linkErrorMessage == null) {
      // En Web, `Supabase.initialize()` ejecuta `getSessionFromUrl` antes de retornar.
      // Si terminó sin sesión y sin token_hash pendiente, el intercambio PKCE falló.
      _cancelExchangeTimeout();
      _isExchangingLink = false;
      _capturedCodeExchangeAttempt = false;
      _pendingNavigation = true;
      _linkErrorMessage = formatRecoveryErrorMessage(
        rawMessage: 'code verifier or expired link',
      );
    }

    _authSubscription = client.auth.onAuthStateChange.listen(
      (data) {
        if (data.event == AuthChangeEvent.passwordRecovery) {
          _cancelExchangeTimeout();
          _isExchangingLink = false;
          _capturedCodeExchangeAttempt = false;
          _linkErrorMessage = null;

          if (_suppressAutoNavigation) {
            notifyListeners();
            return;
          }

          AppLogger.info(
            'Evento AuthChangeEvent.passwordRecovery detectado',
            tag: 'AUTH_ROUTER',
          );
          _pendingNavigation = true;
          notifyListeners();
          return;
        }

        if (data.event == AuthChangeEvent.signedIn &&
            _isExchangingLink &&
            data.session != null) {
          _cancelExchangeTimeout();
          _isExchangingLink = false;
          _capturedCodeExchangeAttempt = false;
          _linkErrorMessage = null;
          notifyListeners();
        } else if (data.event == AuthChangeEvent.signedOut) {
          notifyListeners();
        }
      },
      onError: (Object error, StackTrace stackTrace) {
        _cancelExchangeTimeout();
        _isExchangingLink = false;
        _capturedCodeExchangeAttempt = false;
        _pendingNavigation = true;

        if (error is AuthException) {
          AppLogger.warning(
            'Error en enlace de recuperación Supabase: ${error.message}',
            tag: 'AUTH_RECOVERY',
          );
          _linkErrorMessage = formatRecoveryErrorMessage(
            errorCode: error.code,
            rawMessage: error.message,
          );
        } else {
          AppLogger.error(
            'Error inesperado procesando enlace de recuperación',
            tag: 'AUTH_RECOVERY',
            error: error,
            stackTrace: stackTrace,
          );
          _linkErrorMessage = formatRecoveryErrorMessage();
        }
        notifyListeners();
      },
    );

    if (_pendingTokenHash != null) {
      unawaited(_verifyPendingTokenHashIfReady());
    }

    notifyListeners();
  }

  Future<void> _verifyPendingTokenHashIfReady() async {
    final client = _client;
    final tokenHash = _pendingTokenHash;
    if (client == null || tokenHash == null) return;

    _pendingTokenHash = null;
    try {
      final res = await client.auth.verifyOTP(
        tokenHash: tokenHash,
        type: OtpType.recovery,
      );
      _cancelExchangeTimeout();
      _isExchangingLink = false;
      _capturedCodeExchangeAttempt = false;
      if (res.session == null) {
        _linkErrorMessage = formatRecoveryErrorMessage(errorCode: 'otp_expired');
      } else {
        _linkErrorMessage = null;
        _pendingNavigation = true;
      }
      notifyListeners();
    } on AuthException catch (e) {
      _cancelExchangeTimeout();
      _isExchangingLink = false;
      _capturedCodeExchangeAttempt = false;
      _pendingNavigation = true;
      _linkErrorMessage = formatRecoveryErrorMessage(
        errorCode: e.code,
        rawMessage: e.message,
      );
      AppLogger.warning(
        'Fallo al verificar token_hash de recuperación: ${e.message}',
        tag: 'AUTH_RECOVERY',
      );
      notifyListeners();
    } catch (e, stackTrace) {
      _cancelExchangeTimeout();
      _isExchangingLink = false;
      _capturedCodeExchangeAttempt = false;
      _pendingNavigation = true;
      _linkErrorMessage = formatRecoveryErrorMessage();
      AppLogger.error(
        'Excepción verificando token_hash de recuperación',
        tag: 'AUTH_RECOVERY',
        error: e,
        stackTrace: stackTrace,
      );
      notifyListeners();
    }
  }

  void _startExchangingState() {
    _isExchangingLink = true;
    _cancelExchangeTimeout();
    _exchangeTimeoutTimer = Timer(_exchangeSafetyTimeout, () {
      if (_isExchangingLink) {
        _isExchangingLink = false;
        if (_client?.auth.currentSession == null && _linkErrorMessage == null) {
          _linkErrorMessage = formatRecoveryErrorMessage(errorCode: 'otp_expired');
        }
        notifyListeners();
      }
    });
  }

  void _cancelExchangeTimeout() {
    _exchangeTimeoutTimer?.cancel();
    _exchangeTimeoutTimer = null;
  }

  /// Ejecuta un flujo interno (como verificación OTP desde diálogo) sin redirigir a `/reset-password`.
  Future<T> runWithoutAutoNavigation<T>(Future<T> Function() action) async {
    _suppressAutoNavigation = true;
    try {
      return await action();
    } finally {
      _suppressAutoNavigation = false;
    }
  }

  /// Indica al router si debe redirigir la ruta actual a `/reset-password`.
  bool shouldRedirectToReset(Uri currentUri) {
    return _pendingNavigation || isRecoveryDeepLink(currentUri);
  }

  /// Marca silenciosamente que `ResetPasswordScreen` ya fue montada para evitar bucles de redirección.
  void acknowledgeNavigation() {
    _pendingNavigation = false;
  }

  /// Limpia todo el estado temporal de recuperación cuando el usuario completa o cancela el flujo.
  void clear() {
    _cancelExchangeTimeout();
    _pendingNavigation = false;
    _isExchangingLink = false;
    _capturedCodeExchangeAttempt = false;
    _pendingTokenHash = null;
    _linkErrorMessage = null;
    notifyListeners();
  }

  @visibleForTesting
  void resetForTesting() {
    _cancelExchangeTimeout();
    unawaited(_authSubscription?.cancel());
    _authSubscription = null;
    _client = null;
    _pendingNavigation = false;
    _isExchangingLink = false;
    _capturedCodeExchangeAttempt = false;
    _suppressAutoNavigation = false;
    _pendingTokenHash = null;
    _linkErrorMessage = null;
    _lastHandledTokenHash = null;
    _lastPrimedUri = null;
  }
}
