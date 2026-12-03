import 'package:flutter/foundation.dart';

/// Puente no-op para plataformas nativas (Android/iOS/Desktop/VM tests) sin importar `package:web`.
class WebUpdateBridge {
  WebUpdateBridge._();

  static VoidCallback listenVisibilityChange(VoidCallback onVisible) => () {};

  static Future<void> clearCachesUpdateServiceWorkerAndReload() async {}
}
