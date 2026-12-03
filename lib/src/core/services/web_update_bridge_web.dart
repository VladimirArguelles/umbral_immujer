import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import 'package:flutter/foundation.dart';
import 'package:web/web.dart' as web;

/// Implementación Web (`package:web` + `dart:js_interop`) para detectar retorno
/// de foco a la pestaña y ejecutar recarga limpia sin borrar `localStorage`.
class WebUpdateBridge {
  WebUpdateBridge._();

  static VoidCallback listenVisibilityChange(VoidCallback onVisible) {
    final listener = ((web.Event _) {
      try {
        if (web.document.visibilityState == 'visible') {
          onVisible();
        }
      } catch (e) {
        debugPrint('[WebUpdateBridge] Error en visibilitychange: $e');
      }
    }).toJS;

    web.document.addEventListener('visibilitychange', listener);

    return () {
      try {
        web.document.removeEventListener('visibilitychange', listener);
      } catch (_) {}
    };
  }

  /// Limpia CacheStorage de Service Workers, intenta actualizar/desregistrar
  /// registros activos de Service Worker y recarga la página actual sin alterar `localStorage`.
  static Future<void> clearCachesUpdateServiceWorkerAndReload() async {
    try {
      if (web.window.hasProperty('caches'.toJS).toDart) {
        final keys = (await web.window.caches
                .keys()
                .toDart
                .timeout(const Duration(seconds: 2)))
            .toDart;
        await Future.wait(
          keys.map(
            (key) => web.window.caches
                .delete(key.toDart)
                .toDart
                .timeout(const Duration(seconds: 2))
                .catchError((_) => false.toJS),
          ),
        );
      }
    } catch (e) {
      debugPrint('[WebUpdateBridge] Limpieza de caches omitida: $e');
    }

    try {
      if (web.window.navigator.hasProperty('serviceWorker'.toJS).toDart) {
        final registrations = (await web.window.navigator.serviceWorker
                .getRegistrations()
                .toDart
                .timeout(const Duration(seconds: 2)))
            .toDart;
        for (final registration in registrations) {
          try {
            await registration
                .update()
                .toDart
                .timeout(const Duration(seconds: 2));
          } catch (_) {}
          try {
            await registration
                .unregister()
                .toDart
                .timeout(const Duration(seconds: 2));
          } catch (_) {}
        }
      }
    } catch (e) {
      debugPrint('[WebUpdateBridge] Desregistro/actualización SW omitido: $e');
    }

    try {
      web.window.location.reload();
    } catch (e) {
      debugPrint('[WebUpdateBridge] No se pudo recargar window.location: $e');
    }
  }
}
