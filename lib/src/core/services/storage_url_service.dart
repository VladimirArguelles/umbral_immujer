import 'package:supabase_flutter/supabase_flutter.dart';
import '../config/supabase_config.dart';
import '../utils/app_logger.dart';

/// Resultado normalizado del parseo de una ruta o URL de Supabase Storage.
class StorageLocation {
  const StorageLocation({
    required this.bucket,
    required this.path,
    this.isExternalUrl = false,
  });

  final String bucket;
  final String path;
  final bool isExternalUrl;
}

/// Servicio centralizado para resolución de URLs firmadas temporales (Time-limited Signed URLs).
/// Garantiza la privacidad y cumplimiento de acceso seguro a comprobantes y justificativos
/// sin exponer buckets de Supabase al público general.
class StorageUrlService {
  StorageUrlService._();

  static const Set<String> privateBuckets = {'comprobantes', 'justificativos'};

  static SupabaseClient get _supabase => SupabaseConfig.client;

  /// Extrae el bucket y la ruta relativa del objeto tanto de rutas relativas nuevas
  /// como de URLs públicas o firmadas anteriores almacenadas en base de datos.
  static StorageLocation extractStorageLocation(
    String rawPathOrUrl, {
    String defaultBucket = 'comprobantes',
  }) {
    final trimmed = rawPathOrUrl.trim();
    if (trimmed.isEmpty) {
      return StorageLocation(bucket: defaultBucket, path: '');
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final uri = Uri.tryParse(trimmed);
      if (uri == null) {
        return StorageLocation(
          bucket: defaultBucket,
          path: trimmed,
          isExternalUrl: true,
        );
      }

      final segments = uri.pathSegments.where((s) => s.isNotEmpty).toList();
      final objectIdx = segments.indexOf('object');

      if (objectIdx != -1 && objectIdx + 2 < segments.length) {
        final mode = segments[objectIdx + 1];
        if (mode == 'public' || mode == 'sign' || mode == 'authenticated') {
          final bucket = segments[objectIdx + 2];
          final objectPath = segments.sublist(objectIdx + 3).join('/');
          if (objectPath.isNotEmpty) {
            return StorageLocation(bucket: bucket, path: objectPath);
          }
        }
      }

      final compIdx = segments.indexOf('comprobantes');
      final justIdx = segments.indexOf('justificativos');

      if (compIdx != -1 && compIdx < segments.length - 1) {
        return StorageLocation(
          bucket: 'comprobantes',
          path: segments.sublist(compIdx + 1).join('/'),
        );
      }
      if (justIdx != -1 && justIdx < segments.length - 1) {
        return StorageLocation(
          bucket: 'justificativos',
          path: segments.sublist(justIdx + 1).join('/'),
        );
      }

      return StorageLocation(
        bucket: defaultBucket,
        path: trimmed,
        isExternalUrl: true,
      );
    }

    final cleanRelative = trimmed.replaceFirst(RegExp(r'^/+'), '');

    if (cleanRelative.startsWith('comprobantes/comprobantes/')) {
      return StorageLocation(
        bucket: 'comprobantes',
        path: cleanRelative.substring('comprobantes/'.length),
      );
    }
    if (cleanRelative.startsWith('justificativos/justificativos/')) {
      return StorageLocation(
        bucket: 'justificativos',
        path: cleanRelative.substring('justificativos/'.length),
      );
    }
    if (cleanRelative.startsWith('comprobantes/')) {
      return StorageLocation(bucket: 'comprobantes', path: cleanRelative);
    }
    if (cleanRelative.startsWith('justificativos/')) {
      return StorageLocation(bucket: 'justificativos', path: cleanRelative);
    }
    if (cleanRelative.startsWith('justificativo_')) {
      return StorageLocation(
        bucket: 'justificativos',
        path: 'justificativos/$cleanRelative',
      );
    }

    return StorageLocation(bucket: defaultBucket, path: cleanRelative);
  }

  /// Resuelve una URL firmada segura temporal (por defecto 1 hora / 3600s)
  /// a partir de una ruta interna o de una URL existente.
  static Future<String> getSignedUrl(
    String rawPathOrUrl, {
    String defaultBucket = 'comprobantes',
    int expiresInSeconds = 3600,
  }) async {
    final trimmed = rawPathOrUrl.trim();
    if (trimmed.isEmpty) return '';

    final location = extractStorageLocation(
      trimmed,
      defaultBucket: defaultBucket,
    );

    if (location.isExternalUrl) {
      return trimmed;
    }
    if (location.path.isEmpty) {
      return trimmed;
    }

    try {
      return await _supabase.storage
          .from(location.bucket)
          .createSignedUrl(location.path, expiresInSeconds);
    } catch (primaryError) {
      // Compatibilidad con objetos legados guardados en la raíz del bucket sin subcarpeta
      final prefix = '${location.bucket}/';
      if (location.path.startsWith(prefix)) {
        final rootPath = location.path.substring(prefix.length);
        if (rootPath.isNotEmpty) {
          try {
            return await _supabase.storage
                .from(location.bucket)
                .createSignedUrl(rootPath, expiresInSeconds);
          } catch (_) {}
        }
      }

      AppLogger.warning(
        'No se pudo generar un enlace temporal para el archivo privado.',
        tag: 'STORAGE_URL',
        error: primaryError,
      );
      rethrow;
    }
  }
}
