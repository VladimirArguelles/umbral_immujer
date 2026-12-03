import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../widgets/web_update_dialog.dart';
import 'app_update_service.dart';
import 'web_update_bridge.dart';

/// Metadatos parseados desde `version.json` relativo en Flutter Web.
class WebVersionInfo {
  final String appName;
  final String version;
  final int? buildNumber;
  final String releaseNotes;
  final bool isMandatory;

  const WebVersionInfo({
    required this.appName,
    required this.version,
    this.buildNumber,
    this.releaseNotes = '',
    this.isMandatory = false,
  });

  String get displayVersion =>
      buildNumber != null ? '$version+$buildNumber' : version;

  String get versionKey =>
      '${AppUpdateService.formatSemver(version)}+${buildNumber ?? 0}';
}

/// Resultado de verificación de actualización para Flutter Web.
class WebUpdateCheckResult {
  final bool hasUpdate;
  final String currentVersion;
  final int? currentBuildNumber;
  final WebVersionInfo remoteInfo;
  final bool isMandatory;
  final String releaseNotes;

  const WebUpdateCheckResult({
    required this.hasUpdate,
    required this.currentVersion,
    this.currentBuildNumber,
    required this.remoteInfo,
    this.isMandatory = false,
    this.releaseNotes = '',
  });

  String get currentDisplayVersion =>
      currentBuildNumber != null ? '$currentVersion+$currentBuildNumber' : currentVersion;

  String get remoteDisplayVersion => remoteInfo.displayVersion;
}

typedef WebBackendPolicyFetcher =
    Future<({bool isMandatory, String releaseNotes})?> Function(
      WebVersionInfo remoteInfo,
      int? currentBuildNumber,
    );

/// Servicio de actualización controlada exclusivo para Flutter Web (`kIsWeb`).
///
/// Detecta nuevas publicaciones en GitHub Pages (`/docs`) consultando `version.json`
/// con ruta relativa (respetando `<base href>`), cabeceras no-caché y verificación
/// al inicio, de forma periódica y al recuperar el foco de la pestaña (`visibilitychange`).
class WebUpdateService {
  WebUpdateService._([
    this._httpClient,
    int Function()? nowMs,
    this._loadInitialVersion,
    this._fetchBackendPolicy,
    this._checkInterval = defaultCheckInterval,
    this._focusDebounce = defaultFocusDebounce,
    this._allowNonWebForTesting = false,
  ]) : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch);

  @visibleForTesting
  factory WebUpdateService.forTesting({
    http.Client? httpClient,
    int Function()? nowMs,
    Future<WebVersionInfo?> Function()? loadInitialVersion,
    WebBackendPolicyFetcher? fetchBackendPolicy,
    Duration checkInterval = defaultCheckInterval,
    Duration focusDebounce = defaultFocusDebounce,
  }) {
    return WebUpdateService._(
      httpClient,
      nowMs,
      loadInitialVersion,
      fetchBackendPolicy,
      checkInterval,
      focusDebounce,
      true,
    );
  }

  static final WebUpdateService instance = WebUpdateService._();

  static const Duration defaultCheckInterval = Duration(minutes: 5);
  static const Duration defaultFocusDebounce = Duration(seconds: 30);

  final http.Client? _httpClient;
  final int Function() _nowMs;
  final Future<WebVersionInfo?> Function()? _loadInitialVersion;
  final WebBackendPolicyFetcher? _fetchBackendPolicy;
  final Duration _checkInterval;
  final Duration _focusDebounce;
  final bool _allowNonWebForTesting;

  GlobalKey<NavigatorState>? _navigatorKey;
  Timer? _periodicTimer;
  VoidCallback? _removeVisibilityListener;
  Future<void>? _initialSnapshotFuture;

  bool _isInitialized = false;
  bool _isChecking = false;
  String? _loadedVersion;
  int? _loadedBuildNumber;
  String? _dismissedVersionKey;
  DateTime? _lastCheckAt;

  bool get _isWebEnabled => kIsWeb || _allowNonWebForTesting;
  bool get isInitialized => _isInitialized;
  String? get loadedVersion => _loadedVersion;
  int? get loadedBuildNumber => _loadedBuildNumber;
  String get loadedDisplayVersion {
    final v = _loadedVersion;
    if (v == null || v.isEmpty) return '';
    return _loadedBuildNumber != null ? '$v+$_loadedBuildNumber' : v;
  }

  /// Inicializa la detección automática Web al arrancar la app.
  Future<void> initialize({
    required GlobalKey<NavigatorState> navigatorKey,
  }) async {
    if (!_isWebEnabled || _isInitialized) return;

    _isInitialized = true;
    _navigatorKey = navigatorKey;

    await _ensureLoadedVersionSnapshot();

    if (!_isInitialized) return;

    _periodicTimer?.cancel();
    _periodicTimer = Timer.periodic(_checkInterval, (_) {
      unawaited(checkAndNotify());
    });

    _removeVisibilityListener?.call();
    _removeVisibilityListener = WebUpdateBridge.listenVisibilityChange(() {
      final last = _lastCheckAt;
      if (last != null && DateTime.now().difference(last) < _focusDebounce) {
        return;
      }
      unawaited(checkAndNotify());
    });

    await checkAndNotify();
  }

  /// Libera timers y listeners registrados en DOM.
  void dispose() {
    _periodicTimer?.cancel();
    _periodicTimer = null;
    _removeVisibilityListener?.call();
    _removeVisibilityListener = null;
    _navigatorKey = null;
    _isInitialized = false;
    _isChecking = false;
    _initialSnapshotFuture = null;
  }

  @visibleForTesting
  void resetSessionForTesting() {
    _dismissedVersionKey = null;
    _lastCheckAt = null;
    _loadedVersion = null;
    _loadedBuildNumber = null;
    _initialSnapshotFuture = null;
  }

  void dismissVersion(String versionKey) {
    _dismissedVersionKey = versionKey;
  }

  bool isVersionDismissed(String versionKey) =>
      _dismissedVersionKey == versionKey;

  /// Construye la URL relativa SIN barra inicial para respetar `<base href>` en GitHub Pages.
  Uri buildRelativeVersionUri() => Uri.parse('version.json?t=${_nowMs()}');

  Future<void> _ensureLoadedVersionSnapshot() {
    if (_loadedVersion != null) return Future.value();
    final existing = _initialSnapshotFuture;
    if (existing != null) return existing;

    final completer = _captureLoadedVersion();
    _initialSnapshotFuture = completer.whenComplete(() {
      _initialSnapshotFuture = null;
    });
    return _initialSnapshotFuture!;
  }

  Future<void> _captureLoadedVersion() async {
    try {
      if (_loadInitialVersion != null) {
        final injected = await _loadInitialVersion();
        if (injected != null && injected.version.trim().isNotEmpty) {
          _loadedVersion = AppUpdateService.formatSemver(injected.version);
          _loadedBuildNumber = injected.buildNumber;
          return;
        }
      }

      final info = await PackageInfo.fromPlatform();
      if (info.version.trim().isNotEmpty) {
        _loadedVersion = AppUpdateService.formatSemver(info.version);
        _loadedBuildNumber = AppUpdateService.parseBuildNumber(
          info.version,
          explicitBuildNumber: info.buildNumber,
        );
      }
    } catch (e) {
      debugPrint('[WebUpdateService] No se pudo capturar versión inicial: $e');
    }
  }

  /// Parsea de forma segura el cuerpo JSON de `version.json`.
  static WebVersionInfo? parseVersionJson(String rawBody) {
    try {
      final decoded = jsonDecode(rawBody);
      if (decoded is! Map<String, dynamic>) return null;

      final rawVersion = (decoded['version'] ?? '').toString().trim();
      if (rawVersion.isEmpty) return null;

      final cleanSemver = AppUpdateService.formatSemver(rawVersion);
      final buildNumber = AppUpdateService.parseBuildNumber(
        rawVersion,
        explicitBuildNumber: decoded['build_number'],
      );
      final rawNotes =
          (decoded['release_notes'] ?? decoded['notes'] ?? decoded['changelog'] ?? '')
              .toString()
              .trim();
      final mandatoryRaw = decoded['is_mandatory'] ?? decoded['mandatory'];
      final isMandatory =
          mandatoryRaw == true ||
          mandatoryRaw?.toString().trim().toLowerCase() == 'true';

      return WebVersionInfo(
        appName: (decoded['app_name'] ?? 'umbral_immujer').toString().trim(),
        version: cleanSemver,
        buildNumber: buildNumber,
        releaseNotes: rawNotes,
        isMandatory: isMandatory,
      );
    } catch (_) {
      return null;
    }
  }

  /// Determina si la versión remota es estrictamente más reciente que la cargada en memoria.
  static bool isRemoteUpdateAvailable({
    required String remoteVersion,
    required String currentVersion,
    int? remoteBuildNumber,
    int? currentBuildNumber,
  }) {
    if (AppUpdateService.isVersionGreater(remoteVersion, currentVersion)) {
      return true;
    }
    if (AppUpdateService.isVersionGreater(currentVersion, remoteVersion)) {
      return false;
    }

    final rBuild =
        remoteBuildNumber ?? AppUpdateService.parseBuildNumber(remoteVersion);
    final cBuild =
        currentBuildNumber ?? AppUpdateService.parseBuildNumber(currentVersion);

    if (rBuild != null && cBuild != null && rBuild > 0 && cBuild > 0) {
      return rBuild > cBuild;
    }
    return false;
  }

  /// Consulta `version.json` con ruta relativa y cabeceras de no-caché sin propagar errores de red.
  Future<WebUpdateCheckResult?> checkForUpdate() async {
    if (!_isWebEnabled) return null;

    await _ensureLoadedVersionSnapshot();
    final currentVersion = _loadedVersion;
    final currentBuild = _loadedBuildNumber;
    if (currentVersion == null || currentVersion.isEmpty) {
      return null;
    }

    final client = _httpClient ?? http.Client();
    final shouldCloseClient = _httpClient == null;

    try {
      _lastCheckAt = DateTime.now();
      final response = await client
          .get(
            buildRelativeVersionUri(),
            headers: const {
              'Cache-Control': 'no-cache',
              'Pragma': 'no-cache',
            },
          )
          .timeout(const Duration(seconds: 8));

      if (response.statusCode != 200) {
        return null;
      }

      final remoteInfo = parseVersionJson(response.body);
      if (remoteInfo == null) {
        return null;
      }

      final hasUpdate = isRemoteUpdateAvailable(
        remoteVersion: remoteInfo.version,
        currentVersion: currentVersion,
        remoteBuildNumber: remoteInfo.buildNumber,
        currentBuildNumber: currentBuild,
      );

      if (!hasUpdate) {
        return WebUpdateCheckResult(
          hasUpdate: false,
          currentVersion: currentVersion,
          currentBuildNumber: currentBuild,
          remoteInfo: remoteInfo,
          isMandatory: remoteInfo.isMandatory,
          releaseNotes: remoteInfo.releaseNotes,
        );
      }

      var effectiveMandatory = remoteInfo.isMandatory;
      var effectiveNotes = remoteInfo.releaseNotes;

      final backendPolicy = await _resolveBackendUpdatePolicy(
        remoteInfo,
        currentBuild,
      );
      if (backendPolicy != null) {
        effectiveMandatory = effectiveMandatory || backendPolicy.isMandatory;
        if (effectiveNotes.isEmpty && backendPolicy.releaseNotes.isNotEmpty) {
          effectiveNotes = backendPolicy.releaseNotes;
        }
      }

      return WebUpdateCheckResult(
        hasUpdate: true,
        currentVersion: currentVersion,
        currentBuildNumber: currentBuild,
        remoteInfo: remoteInfo,
        isMandatory: effectiveMandatory,
        releaseNotes: effectiveNotes,
      );
    } catch (e) {
      debugPrint('[WebUpdateService] Verificación silenciosa omitida: $e');
      return null;
    } finally {
      if (shouldCloseClient) {
        client.close();
      }
    }
  }

  Future<({bool isMandatory, String releaseNotes})?> _resolveBackendUpdatePolicy(
    WebVersionInfo remoteInfo,
    int? currentBuildNumber,
  ) async {
    try {
      if (_fetchBackendPolicy != null) {
        return await _fetchBackendPolicy(remoteInfo, currentBuildNumber);
      }

      final rows = await Supabase.instance.client
          .from('configuracion_general')
          .select('clave, valor')
          .inFilter('clave', [
            'app_update_mandatory',
            'app_update_notes',
            'app_build_number',
          ])
          .timeout(const Duration(seconds: 4));

      bool mandatory = false;
      String notes = '';
      int? backendBuild;

      for (final item in rows) {
        final clave = item['clave']?.toString();
        final valor = item['valor'];
        if (clave == 'app_update_mandatory' && valor != null) {
          mandatory =
              valor == true ||
              valor.toString().replaceAll('"', '').trim().toLowerCase() ==
                  'true';
        } else if (clave == 'app_update_notes' && valor != null) {
          notes = valor.toString().replaceAll('"', '').trim();
        } else if (clave == 'app_build_number' && valor != null) {
          backendBuild = AppUpdateService.parseBuildNumber(
            '',
            explicitBuildNumber: valor,
          );
        }
      }

      final appliesToCurrentSession =
          backendBuild == null ||
          currentBuildNumber == null ||
          backendBuild > currentBuildNumber;

      return (
        isMandatory: mandatory && appliesToCurrentSession,
        releaseNotes: appliesToCurrentSession ? notes : '',
      );
    } catch (_) {
      return null;
    }
  }

  /// Verifica usando el [NavigatorState] raíz registrado al inicializar.
  Future<bool> checkAndNotify({bool force = false}) async {
    if (!_isWebEnabled || _isChecking) return false;

    final navState = _navigatorKey?.currentState;
    final dialogContext = navState?.overlay?.context ?? _navigatorKey?.currentContext;
    if (dialogContext == null || !dialogContext.mounted) {
      return false;
    }

    return checkAndShowUpdateDialog(dialogContext, force: force);
  }

  /// Ejecuta la verificación en Web y abre el diálogo controlado Material 3 si corresponde.
  Future<bool> checkAndShowUpdateDialog(
    BuildContext context, {
    bool force = false,
  }) async {
    if (!_isWebEnabled || _isChecking || !context.mounted) return false;

    _isChecking = true;
    try {
      final result = await checkForUpdate();
      if (result == null || !result.hasUpdate || !context.mounted) {
        return false;
      }

      final remoteKey = result.remoteInfo.versionKey;
      if (!force &&
          !result.isMandatory &&
          _dismissedVersionKey == remoteKey) {
        return false;
      }

      await WebUpdateDialog.show(context, result);
      return true;
    } catch (e) {
      debugPrint('[WebUpdateService] No se pudo presentar el aviso Web: $e');
      return false;
    } finally {
      _isChecking = false;
    }
  }

  /// Ejecuta la limpieza de caché + actualización/desregistro de SW + recarga de ventana.
  Future<void> applyUpdate() async {
    if (!_isWebEnabled) return;
    await WebUpdateBridge.clearCachesUpdateServiceWorkerAndReload();
  }
}
