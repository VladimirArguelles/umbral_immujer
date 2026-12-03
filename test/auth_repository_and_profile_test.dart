import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';
import 'package:umbral_immujer/src/features/auth/data/auth_repository.dart';
import 'package:umbral_immujer/src/features/auth/data/password_recovery_coordinator.dart';
import 'package:umbral_immujer/src/features/auth/domain/user_profile.dart';
import 'package:umbral_immujer/src/features/auth/presentation/widgets/password_reset_form_widget.dart';

void main() {
  group('UserRole & UserProfile Unit Tests', () {
    test('UserRole.fromString parses valid and canonical database values correctly', () {
      expect(UserRole.fromString('super_admin'), UserRole.superAdmin);
      expect(UserRole.fromString('superadmin'), UserRole.superAdmin);
      expect(UserRole.fromString('coordinador'), UserRole.coordinador);
      expect(UserRole.fromString('coordinator'), UserRole.coordinador);
      expect(UserRole.fromString('profesor'), UserRole.profesor);
      expect(UserRole.fromString('teacher'), UserRole.profesor);
      expect(UserRole.fromString('alumno'), UserRole.alumno);
      expect(UserRole.fromString('student'), UserRole.alumno);
      expect(UserRole.fromString('unknown_role'), UserRole.alumno);
      expect(UserRole.fromString(null), UserRole.alumno);
    });

    test('UserRole.toDbString produces correct postgres/supabase values', () {
      expect(UserRole.superAdmin.toDbString(), 'super_admin');
      expect(UserRole.coordinador.toDbString(), 'coordinador');
      expect(UserRole.profesor.toDbString(), 'profesor');
      expect(UserRole.alumno.toDbString(), 'alumno');
    });

    test('UserProfile parses from Supabase JSON properly', () {
      final json = {
        'id': 'usr-123-uuid',
        'email': 'superadmin@immujer.gob.ve',
        'correo': 'superadmin@immujer.gob.ve',
        'nombre_completo': 'Directora General',
        'cedula': 'V-12345678',
        'telefono': '04121234567',
        'rol': 'super_admin',
        'created_at': '2026-01-01T12:00:00Z',
      };

      final profile = UserProfile.fromJson(json);

      expect(profile.id, 'usr-123-uuid');
      expect(profile.email, 'superadmin@immujer.gob.ve');
      expect(profile.fullName, 'Directora General');
      expect(profile.cedula, 'V-12345678');
      expect(profile.telefono, '04121234567');
      expect(profile.role, UserRole.superAdmin);
      expect(profile.rol, UserRole.superAdmin);
      expect(profile.isSuperAdmin, isTrue);
    });

    test('UserProfile handles missing optional fields gracefully', () {
      final json = {
        'id': 'usr-456-uuid',
        'correo': 'alumno@test.com',
      };

      final profile = UserProfile.fromJson(json);

      expect(profile.id, 'usr-456-uuid');
      expect(profile.email, 'alumno@test.com');
      expect(profile.fullName, 'Usuario');
      expect(profile.role, UserRole.alumno);
      expect(profile.isSuperAdmin, isFalse);
    });
  });

  group('AlumnoValidationResult Unit Tests', () {
    test('isValid returns true only when found, active and not linked', () {
      const valid = AlumnoValidationResult(
        foundInAlumnos: true,
        hasActiveInscripcion: true,
        isLinked: false,
      );
      expect(valid.isValid, isTrue);

      const notFound = AlumnoValidationResult(
        foundInAlumnos: false,
        hasActiveInscripcion: true,
        isLinked: false,
      );
      expect(notFound.isValid, isFalse);

      const noInscripcion = AlumnoValidationResult(
        foundInAlumnos: true,
        hasActiveInscripcion: false,
        isLinked: false,
      );
      expect(noInscripcion.isValid, isFalse);

      const alreadyLinked = AlumnoValidationResult(
        foundInAlumnos: true,
        hasActiveInscripcion: true,
        isLinked: true,
      );
      expect(alreadyLinked.isValid, isFalse);
    });
  });

  group('Password Recovery Redirect & Deep Link Tests', () {
    tearDown(() {
      PasswordRecoveryCoordinator.instance.resetForTesting();
    });

    test('resolvePasswordResetRedirectUrl returns valid RFC 3986 mobile deep link off web', () {
      final url = AuthRepository.resolvePasswordResetRedirectUrl(isWeb: false);
      expect(url, 'com.example.umbralimmujer://reset-password');
      expect(Uri.tryParse(url), isNotNull);
    });

    test('resolvePasswordResetRedirectUrl uses Cloudflare Pages origin on web and avoids github.io', () {
      expect(
        AuthRepository.resolvePasswordResetRedirectUrl(
          isWeb: true,
          baseUri: Uri.parse('https://umbral-immujer.pages.dev/#/login'),
        ),
        'https://umbral-immujer.pages.dev/#/reset-password',
      );
      expect(
        AuthRepository.resolvePasswordResetRedirectUrl(
          isWeb: true,
          baseUri: Uri.parse('https://vladimirarguelles.github.io/umbral_immujer/'),
        ),
        'https://umbral-immujer.pages.dev/#/reset-password',
      );
      expect(
        AuthRepository.resolvePasswordResetRedirectUrl(
          isWeb: true,
          baseUri: Uri.parse('http://localhost:8080/#/login'),
        ),
        'http://localhost:8080/#/reset-password',
      );
    });

    test('inspectUri detects mobile custom scheme and web PKCE recovery links', () {
      final mobileCode = PasswordRecoveryCoordinator.inspectUri(
        Uri.parse('com.example.umbralimmujer://reset-password?code=abc-123'),
      );
      expect(mobileCode.isRecoveryUri, isTrue);
      expect(mobileCode.code, 'abc-123');
      expect(mobileCode.hasError, isFalse);

      final webCode = PasswordRecoveryCoordinator.inspectUri(
        Uri.parse('https://umbral-immujer.pages.dev/?code=web-456#/reset-password'),
      );
      expect(webCode.isRecoveryUri, isTrue);
      expect(webCode.code, 'web-456');

      final webFallbackRootCode = PasswordRecoveryCoordinator.inspectUri(
        Uri.parse('https://umbral-immujer.pages.dev/?code=root-789'),
      );
      expect(webFallbackRootCode.isRecoveryUri, isTrue);
      expect(webFallbackRootCode.code, 'root-789');

      final normalLogin = PasswordRecoveryCoordinator.inspectUri(
        Uri.parse('https://umbral-immujer.pages.dev/#/login'),
      );
      expect(normalLogin.isRecoveryUri, isFalse);
      expect(normalLogin.hasAuthPayload, isFalse);
    });

    test('handleIncomingUri handles token_hash, PKCE code, and error callbacks properly', () {
      final coordinator = PasswordRecoveryCoordinator.instance;

      expect(
        coordinator.handleIncomingUri(
          Uri.parse('com.example.umbralimmujer://reset-password?code=pkce-code'),
        ),
        isTrue,
      );
      expect(coordinator.pendingNavigation, isTrue);
      expect(coordinator.isExchangingLink, isTrue);
      expect(coordinator.linkErrorMessage, isNull);

      coordinator.resetForTesting();

      expect(
        coordinator.handleIncomingUri(
          Uri.parse(
            'https://umbral-immujer.pages.dev/#/reset-password?token_hash=hash_123&type=recovery',
          ),
        ),
        isFalse,
      );
      expect(coordinator.pendingNavigation, isTrue);
      expect(coordinator.isExchangingLink, isTrue);

      coordinator.resetForTesting();

      expect(
        coordinator.handleIncomingUri(
          Uri.parse(
            'https://umbral-immujer.pages.dev/?error=access_denied&error_code=otp_expired#/reset-password',
          ),
        ),
        isFalse,
      );
      expect(coordinator.pendingNavigation, isTrue);
      expect(coordinator.isExchangingLink, isFalse);
      expect(coordinator.linkErrorMessage, contains('expir'));
    });

    test('formatRecoveryErrorMessage explains missing PKCE code verifier clearly', () {
      final msg = PasswordRecoveryCoordinator.formatRecoveryErrorMessage(
        rawMessage: 'Code verifier could not be found in local storage.',
      );
      expect(msg.toLowerCase(), contains('mismo dispositivo'));
    });
  });

  group('PasswordResetFormWidget Tests', () {
    testWidgets('renders Nueva Contraseña, Repite Contraseña, GUARDAR and validates mismatch and strength', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      String? savedPassword;

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: PasswordResetFormWidget(
                onSavePassword: (password) async {
                  savedPassword = password;
                },
              ),
            ),
          ),
        ),
      );

      expect(find.text('Nueva Contraseña'), findsOneWidget);
      expect(find.text('Repite Contraseña'), findsOneWidget);
      expect(find.text('GUARDAR'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('password_reset_new_field')),
        'abc',
      );
      await tester.enterText(
        find.byKey(const ValueKey('password_reset_repeat_field')),
        'xyz',
      );
      await tester.tap(find.byKey(const ValueKey('password_reset_save_button')));
      await tester.pump();

      expect(
        find.text('La contraseña debe contener al menos 8 caracteres.'),
        findsOneWidget,
      );
      expect(find.text('Las contraseñas no coinciden'), findsOneWidget);
      expect(savedPassword, isNull);

      await tester.enterText(
        find.byKey(const ValueKey('password_reset_new_field')),
        'Umbral2026',
      );
      await tester.enterText(
        find.byKey(const ValueKey('password_reset_repeat_field')),
        'Umbral2026',
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('password_reset_save_button')));
      await tester.pumpAndSettle();

      expect(savedPassword, 'Umbral2026');
      expect(tester.takeException(), isNull);
    });
  });
}
