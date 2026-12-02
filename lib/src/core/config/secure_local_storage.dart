import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Persistencia cifrada de tokens de sesión Supabase para plataformas nativas
/// (Android KeyStore / iOS Keychain) con migración transparente desde
/// [SharedPreferences] para no cerrar sesiones ya existentes tras actualizar.
class SecureLocalStorage extends LocalStorage {
  SecureLocalStorage({
    required this.persistSessionKey,
    FlutterSecureStorage? secureStorage,
  }) : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  final String persistSessionKey;
  final FlutterSecureStorage _secureStorage;

  @override
  Future<void> initialize() async {
    if (kIsWeb) return;

    final preferences = await SharedPreferences.getInstance();
    try {
      final existingSecure = await _secureStorage.read(key: persistSessionKey);
      if (existingSecure == null || existingSecure.isEmpty) {
        final legacyValue = preferences.getString(persistSessionKey);
        if (legacyValue != null && legacyValue.isNotEmpty) {
          await _secureStorage.write(
            key: persistSessionKey,
            value: legacyValue,
          );
        }
      }
    } catch (_) {
      await preferences.remove(persistSessionKey);
      rethrow;
    }

    if (preferences.containsKey(persistSessionKey)) {
      final removed = await preferences.remove(persistSessionKey);
      if (!removed) {
        throw StateError(
          'No se pudo eliminar la copia de sesión sin cifrar de SharedPreferences.',
        );
      }
    }
  }

  @override
  Future<bool> hasAccessToken() async {
    final value = await _secureStorage.read(key: persistSessionKey);
    return value != null && value.isNotEmpty;
  }

  @override
  Future<String?> accessToken() async {
    return _secureStorage.read(key: persistSessionKey);
  }

  @override
  Future<void> removePersistedSession() async {
    await _secureStorage.delete(key: persistSessionKey);
  }

  @override
  Future<void> persistSession(String persistSessionString) async {
    await _secureStorage.write(
      key: persistSessionKey,
      value: persistSessionString,
    );
  }
}
