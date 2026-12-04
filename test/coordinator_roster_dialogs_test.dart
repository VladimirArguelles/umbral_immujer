import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:umbral_immujer/features/coordinator/data/coordinator_repository.dart';
import 'package:umbral_immujer/features/coordinator/domain/coordinator_models.dart';
import 'package:umbral_immujer/features/coordinator/presentation/widgets/coordinator_roster_dialogs.dart';

class _FakeCoordinatorRepository implements CoordinatorRepository {
  bool shouldFail = false;
  String? capturedEmail;
  String? capturedTopic;

  @override
  Future<void> coordinatorAddStudent({
    required String courseId,
    required String courseName,
    required String nombre,
    required String cedula,
    String? telefono,
    String? email,
  }) async {
    capturedEmail = email;
    if (shouldFail) {
      throw const PostgrestException(
        message: 'column "email" of relation "alumnos" does not exist',
        code: '42703',
      );
    }
  }

  @override
  Future<void> coordinatorAddTema({
    required String courseId,
    required String tema,
  }) async {
    capturedTopic = tema;
    if (shouldFail) {
      throw const PostgrestException(message: 'permission denied', code: '42501');
    }
  }

  @override
  Future<void> coordinatorEditTema({
    required String courseId,
    required String oldTema,
    required String newTema,
  }) async {
    capturedTopic = newTema;
    if (shouldFail) {
      throw Exception('Error de red simulado');
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  final sampleCourse = CourseDashboardItem(
    id: 'curso-1',
    nombre: 'Repostería Básica',
    alumnosInscritos: 10,
    ausenciasHoy: 0,
  );

  group('Coordinator Roster Dialogs', () {
    testWidgets(
      'showCoordinatorAddStudentDialog validates required fields, handles error without closing, and closes on success',
      (tester) async {
        final fakeRepo = _FakeCoordinatorRepository()..shouldFail = true;
        var successCount = 0;

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Center(
                  child: ElevatedButton(
                    onPressed: () => showCoordinatorAddStudentDialog(
                      context,
                      repository: fakeRepo,
                      course: sampleCourse,
                      onSuccess: () => successCount++,
                    ),
                    child: const Text('Open'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('Open'));
        await tester.pumpAndSettle();

        // Empty fields show inline validation without closing dialog
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();
        expect(find.text('Nombre completo y cédula son obligatorios.'), findsOneWidget);
        expect(successCount, 0);

        // Fill required fields and trigger failing repository call
        await tester.enterText(
          find.widgetWithText(TextField, 'Nombre Completo *'),
          'Ana Pérez',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Cédula de Identidad *'),
          'V-12345678',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Correo Electrónico'),
          'ana@correo.com',
        );

        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();

        // Dialog stays open with sanitized message and does not call onSuccess
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.text('No se pudo inscribir al alumno en este momento.'),
          findsOneWidget,
        );
        expect(successCount, 0);

        // Switch repo to succeed and save again
        fakeRepo.shouldFail = false;
        await tester.tap(find.text('Guardar'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsNothing);
        expect(successCount, 1);
        expect(fakeRepo.capturedEmail, 'ana@correo.com');
      },
    );

    testWidgets(
      'showCoordinatorAddTemaDialog and showCoordinatorEditTemaDialog retain state on error and close on success',
      (tester) async {
        final fakeRepo = _FakeCoordinatorRepository()..shouldFail = true;
        final results = <String>[];

        await tester.pumpWidget(
          MaterialApp(
            home: Builder(
              builder: (context) => Scaffold(
                body: Column(
                  children: [
                    ElevatedButton(
                      onPressed: () => showCoordinatorAddTemaDialog(
                        context,
                        repository: fakeRepo,
                        course: sampleCourse,
                        onSuccess: results.add,
                      ),
                      child: const Text('AddTema'),
                    ),
                    ElevatedButton(
                      onPressed: () => showCoordinatorEditTemaDialog(
                        context,
                        repository: fakeRepo,
                        course: sampleCourse,
                        oldTema: 'Módulo 1',
                        onSuccess: results.add,
                      ),
                      child: const Text('EditTema'),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.text('AddTema'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Decoración');
        await tester.tap(find.text('Añadir'));
        await tester.pumpAndSettle();

        expect(find.byType(AlertDialog), findsOneWidget);
        expect(
          find.text('No tienes permisos suficientes para realizar esta operación.'),
          findsOneWidget,
        );
        expect(results, isEmpty);

        fakeRepo.shouldFail = false;
        await tester.tap(find.text('Añadir'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(results, ['Decoración']);

        await tester.tap(find.text('EditTema'));
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField), 'Decoración Avanzada');
        await tester.tap(find.text('Actualizar'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(results, ['Decoración', 'Decoración Avanzada']);
      },
    );
  });
}
