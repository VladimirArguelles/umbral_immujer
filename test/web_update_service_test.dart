import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:umbral_immujer/src/core/services/web_update_service.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';
import 'package:umbral_immujer/src/core/widgets/web_update_dialog.dart';

void main() {
  group('WebUpdateService Unit Tests', () {
    test('construye URL relativa version.json sin barra inicial y con cache-buster', () {
      final service = WebUpdateService.forTesting(
        nowMs: () => 1764652800123,
      );

      final uri = service.buildRelativeVersionUri();

      expect(uri.toString(), 'version.json?t=1764652800123');
      expect(uri.toString().startsWith('/'), isFalse);
      expect(uri.hasScheme, isFalse);
      expect(uri.path, 'version.json');
      expect(uri.queryParameters['t'], '1764652800123');
    });

    test('envía cabeceras no-cache y detecta nueva versión por build_number y semver', () async {
      late http.Request capturedRequest;

      final client = MockClient((request) async {
        capturedRequest = request;
        return http.Response(
          jsonEncode({
            'app_name': 'umbral_immujer',
            'version': '0.1.6',
            'build_number': '30',
            'package_name': 'umbral_immujer',
          }),
          200,
        );
      });

      final service = WebUpdateService.forTesting(
        httpClient: client,
        nowMs: () => 999888777,
        loadInitialVersion: () async => const WebVersionInfo(
          appName: 'umbral_immujer',
          version: '0.1.6',
          buildNumber: 29,
        ),
        fetchBackendPolicy: (_, _) async => null,
      );

      final result = await service.checkForUpdate();

      expect(capturedRequest.url.toString(), 'version.json?t=999888777');
      expect(capturedRequest.headers['Cache-Control'], 'no-cache');
      expect(capturedRequest.headers['Pragma'], 'no-cache');

      expect(result, isNotNull);
      expect(result!.hasUpdate, isTrue);
      expect(result.currentDisplayVersion, '0.1.6+29');
      expect(result.remoteDisplayVersion, '0.1.6+30');
    });

    test('respeta modo obligatorio de backend o version.json y evita falsos positivos/downgrades', () async {
      expect(
        WebUpdateService.isRemoteUpdateAvailable(
          remoteVersion: '0.1.6',
          currentVersion: '0.1.6',
          remoteBuildNumber: 29,
          currentBuildNumber: 29,
        ),
        isFalse,
      );
      expect(
        WebUpdateService.isRemoteUpdateAvailable(
          remoteVersion: '0.1.5',
          currentVersion: '0.1.6',
          remoteBuildNumber: 31,
          currentBuildNumber: 29,
        ),
        isFalse,
      );
      expect(
        WebUpdateService.isRemoteUpdateAvailable(
          remoteVersion: '0.2.0',
          currentVersion: '0.1.6',
          remoteBuildNumber: 29,
          currentBuildNumber: 29,
        ),
        isTrue,
      );

      final client = MockClient(
        (_) async => http.Response(
          jsonEncode({
            'app_name': 'umbral_immujer',
            'version': '0.1.7',
            'build_number': 30,
          }),
          200,
        ),
      );

      final service = WebUpdateService.forTesting(
        httpClient: client,
        loadInitialVersion: () async => const WebVersionInfo(
          appName: 'umbral_immujer',
          version: '0.1.6',
          buildNumber: 29,
        ),
        fetchBackendPolicy: (_, _) async => (
          isMandatory: true,
          releaseNotes: 'Parche crítico de seguridad web.',
        ),
      );

      final result = await service.checkForUpdate();

      expect(result, isNotNull);
      expect(result!.hasUpdate, isTrue);
      expect(result.isMandatory, isTrue);
      expect(result.releaseNotes, 'Parche crítico de seguridad web.');
    });

    test('maneja silenciosamente fallos de red, HTTP error y JSON inválido', () async {
      final offlineService = WebUpdateService.forTesting(
        httpClient: MockClient(
          (_) async => throw http.ClientException('Network down'),
        ),
        loadInitialVersion: () async => const WebVersionInfo(
          appName: 'umbral_immujer',
          version: '0.1.6',
          buildNumber: 29,
        ),
      );
      expect(await offlineService.checkForUpdate(), isNull);

      final badStatusService = WebUpdateService.forTesting(
        httpClient: MockClient((_) async => http.Response('Not Found', 404)),
        loadInitialVersion: () async => const WebVersionInfo(
          appName: 'umbral_immujer',
          version: '0.1.6',
          buildNumber: 29,
        ),
      );
      expect(await badStatusService.checkForUpdate(), isNull);

      final badJsonService = WebUpdateService.forTesting(
        httpClient: MockClient((_) async => http.Response('{invalid', 200)),
        loadInitialVersion: () async => const WebVersionInfo(
          appName: 'umbral_immujer',
          version: '0.1.6',
          buildNumber: 29,
        ),
      );
      expect(await badJsonService.checkForUpdate(), isNull);
    });
  });

  group('WebUpdateDialog Widget Tests', () {
    testWidgets('muestra aviso controlado y dispara callback al pulsar Actualizar ahora', (tester) async {
      bool applied = false;
      const result = WebUpdateCheckResult(
        hasUpdate: true,
        currentVersion: '0.1.6',
        currentBuildNumber: 29,
        remoteInfo: WebVersionInfo(
          appName: 'umbral_immujer',
          version: '0.1.6',
          buildNumber: 30,
          releaseNotes: 'Mejoras web en GitHub Pages.',
        ),
        releaseNotes: 'Mejoras web en GitHub Pages.',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  WebUpdateDialog.show(
                    context,
                    result,
                    onApplyUpdate: () async {
                      applied = true;
                    },
                  );
                },
                child: const Text('Abrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Abrir'));
      await tester.pumpAndSettle();

      expect(
        find.text(
          'Hay una nueva versión disponible. Guarda tus cambios y actualiza.',
        ),
        findsOneWidget,
      );
      expect(find.text('Actualizar ahora'), findsOneWidget);
      expect(find.text('Recordarme más tarde'), findsOneWidget);

      await tester.tap(find.text('Actualizar ahora'));
      await tester.pumpAndSettle();
      expect(applied, isTrue);
    });

    testWidgets('respeta modo bloqueante cuando isMandatory es true', (tester) async {
      const result = WebUpdateCheckResult(
        hasUpdate: true,
        currentVersion: '0.1.6',
        currentBuildNumber: 29,
        remoteInfo: WebVersionInfo(
          appName: 'umbral_immujer',
          version: '0.1.7',
          buildNumber: 30,
          isMandatory: true,
        ),
        isMandatory: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: WebUpdateDialog(
              checkResult: result,
              onApplyUpdate: () async {},
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Actualización Obligatoria'), findsOneWidget);
      expect(find.text('Actualizar ahora'), findsOneWidget);
      expect(find.text('Recordarme más tarde'), findsNothing);
    });
  });
}
