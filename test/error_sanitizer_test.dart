import 'dart:async';
import 'dart:io';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:umbral_immujer/src/core/config/secure_local_storage.dart';
import 'package:umbral_immujer/src/core/utils/error_sanitizer.dart';

void main() {
  group('ErrorSanitizer Unit Tests', () {
    test('oculta detalles internos de PostgrestException según código SQL', () {
      const rlsError = PostgrestException(
        message: 'new row violates row-level security policy for table "alumnos"',
        code: '42501',
      );
      expect(
        ErrorSanitizer.toUserMessage(rlsError),
        'No tienes permisos suficientes para realizar esta operación.',
      );

      const dupError = PostgrestException(
        message: 'duplicate key value violates unique constraint "alumnos_pkey"',
        code: '23505',
      );
      expect(
        ErrorSanitizer.toUserMessage(dupError),
        'Ya existe un registro con estos mismos datos.',
      );

      const fkError = PostgrestException(
        message: 'insert or update violates foreign key constraint',
        code: '23503',
      );
      expect(
        ErrorSanitizer.toUserMessage(fkError),
        'No se puede completar la operación porque el registro está vinculado a otros datos.',
      );

      const genericDb = PostgrestException(
        message: 'column "secret_col" of relation "perfiles" does not exist',
        code: '42703',
      );
      expect(
        ErrorSanitizer.toUserMessage(genericDb),
        ErrorSanitizer.defaultUserMessage,
      );
    });

    test('mapea errores de AuthException sin exponer internals', () {
      const badCreds = AuthException('Invalid login credentials');
      expect(
        ErrorSanitizer.toUserMessage(badCreds),
        'Correo o contraseña incorrectos. Verifica tus datos.',
      );

      const rateLimit = AuthException('For security purposes, too many requests', statusCode: '429');
      expect(
        ErrorSanitizer.toUserMessage(rateLimit),
        'Has alcanzado el límite de intentos permitidos. Espera unos minutos antes de reintentar.',
      );

      const banned = AuthException('User is banned');
      expect(
        ErrorSanitizer.toUserMessage(banned),
        'Tu acceso temporal ha sido revocado o suspendido por el administrador.',
      );
    });

    test('mapea StorageException y FunctionException de forma segura', () {
      const denied = StorageException('Unauthorized access', statusCode: '403');
      expect(
        ErrorSanitizer.toUserMessage(denied),
        'No tienes permisos para acceder o subir archivos en este módulo.',
      );

      const tooLarge = StorageException('Payload too large', statusCode: '413');
      expect(
        ErrorSanitizer.toUserMessage(tooLarge),
        'El archivo supera el tamaño máximo permitido.',
      );

      final fnSafe = FunctionException(
        status: 400,
        details: {'error': 'La contraseña debe contener al menos 8 caracteres.'},
      );
      expect(
        ErrorSanitizer.toUserMessage(fnSafe),
        'La contraseña debe contener al menos 8 caracteres.',
      );

      final fnUnsafe = FunctionException(
        status: 500,
        details: {'error': 'postgres://secret@db.internal:5432/postgres'},
      );
      expect(
        ErrorSanitizer.toUserMessage(fnUnsafe),
        ErrorSanitizer.defaultUserMessage,
      );
    });

    test('neutraliza URLs, trazas y errores técnicos crudos y preserva mensajes limpios', () {
      expect(
        ErrorSanitizer.toUserMessage(TimeoutException('timeout')),
        'La operación tardó demasiado tiempo. Verifica tu conexión e intenta nuevamente.',
      );

      expect(
        ErrorSanitizer.toUserMessage(const SocketException('Failed host lookup')),
        'Error de conexión con el servidor. Verifica tu acceso a internet e intenta nuevamente.',
      );

      expect(
        ErrorSanitizer.toUserMessage(
          Exception('ClientException: https://kkgacvhbcxgoxjpnkxmw.supabase.co/rest/v1/alumnos'),
        ),
        'Error de conexión con el servidor. Verifica tu acceso a internet e intenta nuevamente.',
      );

      expect(
        ErrorSanitizer.toUserMessage(Exception('Línea 1\nstacktrace #0 package:umbral/foo.dart:10')),
        ErrorSanitizer.defaultUserMessage,
      );

      expect(
        ErrorSanitizer.withContext(
          'No se pudo guardar',
          Exception('Solo se permiten comprobantes en PDF o imagen.'),
        ),
        'No se pudo guardar: Solo se permiten comprobantes en PDF o imagen.',
      );
    });
  });

  group('SecureLocalStorage Unit Tests', () {
    const testKey = 'sb-kkgacvhbcxgoxjpnkxmw-auth-token';

    test('migra sesión heredada desde SharedPreferences y elimina copia sin cifrar', () async {
      SharedPreferences.setMockInitialValues({
        testKey: '{"access_token":"jwt-secret-123"}',
      });
      FlutterSecureStorage.setMockInitialValues({});

      final storage = SecureLocalStorage(persistSessionKey: testKey);
      await storage.initialize();

      expect(await storage.hasAccessToken(), isTrue);
      expect(await storage.accessToken(), '{"access_token":"jwt-secret-123"}');

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.containsKey(testKey), isFalse);
    });

    test('persiste y elimina tokens de sesión en almacenamiento seguro', () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});

      final storage = SecureLocalStorage(persistSessionKey: testKey);
      await storage.initialize();
      expect(await storage.hasAccessToken(), isFalse);

      await storage.persistSession('{"access_token":"new-token"}');
      expect(await storage.hasAccessToken(), isTrue);
      expect(await storage.accessToken(), '{"access_token":"new-token"}');

      await storage.removePersistedSession();
      expect(await storage.hasAccessToken(), isFalse);
      expect(await storage.accessToken(), isNull);
    });
  });
}
