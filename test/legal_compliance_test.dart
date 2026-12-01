import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:umbral_immujer/features/legal/domain/legal_compliance_constants.dart';
import 'package:umbral_immujer/features/legal/presentation/pages/account_deletion_info_page.dart';
import 'package:umbral_immujer/features/legal/presentation/pages/privacy_policy_page.dart';
import 'package:umbral_immujer/features/legal/presentation/widgets/privacy_consent_gate_dialog.dart';
import 'package:umbral_immujer/src/features/auth/domain/user_profile.dart';

void main() {
  group('LegalComplianceConstants & Consent Gate Tests', () {
    test('privacy sections cover privacy, data collection, AI disclosure and deletion', () {
      final ids = LegalComplianceConstants.privacySections.map((s) => s.id).toSet();
      expect(ids, containsAll(['responsable', 'datos_recopilados', 'uso_ia', 'derechos_eliminacion']));
    });

    test('third-party disclosures list all integrated external services', () {
      final names = LegalComplianceConstants.thirdParties.map((t) => t.name).join(' | ');
      expect(names, contains('Supabase'));
      expect(names, contains('Google Gemini'));
      expect(names, contains('Firebase'));
      expect(names, contains('Google Fonts'));
      expect(names, contains('GitHub'));
      expect(names, contains('BCV'));
    });

    test('UserProfile consent fields parse and PrivacyConsentGateDialog evaluates version', () {
      final withoutConsent = UserProfile.fromJson({
        'id': 'u-1',
        'correo': 'user@example.com',
        'nombre_completo': 'Ana Pérez',
        'rol': 'alumno',
      });
      expect(PrivacyConsentGateDialog.needsConsent(withoutConsent), isTrue);

      final outdatedConsent = UserProfile.fromJson({
        'id': 'u-2',
        'correo': 'user2@example.com',
        'nombre_completo': 'Ana Pérez',
        'rol': 'alumno',
        'privacy_policy_version': '2025-01-01',
      });
      expect(PrivacyConsentGateDialog.needsConsent(outdatedConsent), isTrue);

      final currentConsent = UserProfile.fromJson({
        'id': 'u-3',
        'correo': 'user3@example.com',
        'nombre_completo': 'Ana Pérez',
        'rol': 'alumno',
        'privacy_policy_version': LegalComplianceConstants.currentPrivacyPolicyVersion,
        'privacy_accepted_at': '2026-12-01T12:00:00Z',
        'ai_consent_accepted_at': '2026-12-01T12:00:00Z',
      });
      expect(PrivacyConsentGateDialog.needsConsent(currentConsent), isFalse);
      expect(currentConsent.privacyAcceptedAt, isNotNull);
      expect(currentConsent.aiConsentAcceptedAt, isNotNull);
    });
  });

  group('Legal Screens Widget Tests', () {
    testWidgets('PrivacyPolicyPage renders core sections on narrow mobile width', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(const MaterialApp(home: PrivacyPolicyPage()));

      expect(find.text('Privacidad, IA y Terceros'), findsOneWidget);
      expect(
        find.text('1. Responsable y Alcance de la Política'),
        findsOneWidget,
      );

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('2. Datos Personales y Operativos que Recopilamos'),
        300,
        scrollable: scrollable,
      );
      expect(
        find.text('2. Datos Personales y Operativos que Recopilamos'),
        findsOneWidget,
      );

      await tester.scrollUntilVisible(
        find.text('3. Uso de Inteligencia Artificial (Asistente Umby)'),
        300,
        scrollable: scrollable,
      );
      expect(
        find.text('3. Uso de Inteligencia Artificial (Asistente Umby)'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('AccountDeletionInfoPage renders deletion steps without auth session', (tester) async {
      await tester.binding.setSurfaceSize(const Size(360, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(const MaterialApp(home: AccountDeletionInfoPage()));

      expect(find.text('Eliminación de Cuenta y Datos'), findsOneWidget);
      expect(find.text('Derecho al Borrado Definitivo'), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Iniciar Sesión para Eliminar Cuenta'),
        300,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('Iniciar Sesión para Eliminar Cuenta'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}
