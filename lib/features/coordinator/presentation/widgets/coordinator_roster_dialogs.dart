import 'package:flutter/material.dart';
import 'package:umbral_immujer/features/coordinator/data/coordinator_repository.dart';
import 'package:umbral_immujer/features/coordinator/domain/coordinator_models.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';
import 'package:umbral_immujer/src/core/utils/error_sanitizer.dart';

Widget _buildDialogErrorBanner(String? errorMessage) {
  if (errorMessage == null || errorMessage.trim().isEmpty) {
    return const SizedBox.shrink();
  }
  return Padding(
    padding: const EdgeInsets.only(top: 12),
    child: Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppTheme.errorRed.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: AppTheme.errorRed.withValues(alpha: 0.35)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: AppTheme.errorRed, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              errorMessage,
              style: const TextStyle(color: AppTheme.errorRed, fontSize: 12.5),
            ),
          ),
        ],
      ),
    ),
  );
}

/// Opens a dialog to enroll a new student directly into [course].
Future<void> showCoordinatorAddStudentDialog(
  BuildContext context, {
  required CoordinatorRepository repository,
  required CourseDashboardItem course,
  required VoidCallback onSuccess,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CoordinatorAddStudentDialog(
      repository: repository,
      course: course,
      onSuccess: onSuccess,
    ),
  );
}

/// Opens a dialog to add a topic to [course].
Future<void> showCoordinatorAddTemaDialog(
  BuildContext context, {
  required CoordinatorRepository repository,
  required CourseDashboardItem course,
  required ValueChanged<String> onSuccess,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CoordinatorSingleTopicDialog(
      title: 'Añadir Tema al Curso',
      actionLabel: 'Añadir',
      emptyValidationMessage: 'Ingresa el título del tema.',
      fallbackErrorMessage: 'No se pudo añadir el tema.',
      onSubmit: (value) => repository.coordinatorAddTema(
        courseId: course.id,
        tema: value,
      ),
      onSuccess: onSuccess,
    ),
  );
}

/// Opens a dialog to rename an existing topic in [course].
Future<void> showCoordinatorEditTemaDialog(
  BuildContext context, {
  required CoordinatorRepository repository,
  required CourseDashboardItem course,
  required String oldTema,
  required ValueChanged<String> onSuccess,
}) {
  return showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => _CoordinatorSingleTopicDialog(
      title: 'Editar Tema',
      actionLabel: 'Actualizar',
      initialValue: oldTema,
      emptyValidationMessage: 'El título del tema no puede estar vacío.',
      fallbackErrorMessage: 'No se pudo actualizar el tema.',
      onSubmit: (value) => repository.coordinatorEditTema(
        courseId: course.id,
        oldTema: oldTema,
        newTema: value,
      ),
      onSuccess: onSuccess,
    ),
  );
}

class _CoordinatorAddStudentDialog extends StatefulWidget {
  final CoordinatorRepository repository;
  final CourseDashboardItem course;
  final VoidCallback onSuccess;

  const _CoordinatorAddStudentDialog({
    required this.repository,
    required this.course,
    required this.onSuccess,
  });

  @override
  State<_CoordinatorAddStudentDialog> createState() =>
      _CoordinatorAddStudentDialogState();
}

class _CoordinatorAddStudentDialogState
    extends State<_CoordinatorAddStudentDialog> {
  final _nombreCtrl = TextEditingController();
  final _cedulaCtrl = TextEditingController();
  final _tlfCtrl = TextEditingController();
  final _emailCtrl = TextEditingController();
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void dispose() {
    _nombreCtrl.dispose();
    _cedulaCtrl.dispose();
    _tlfCtrl.dispose();
    _emailCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_nombreCtrl.text.trim().isEmpty || _cedulaCtrl.text.trim().isEmpty) {
      setState(() {
        _errorMessage = 'Nombre completo y cédula son obligatorios.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await widget.repository.coordinatorAddStudent(
        courseId: widget.course.id,
        courseName: widget.course.nombre,
        nombre: _nombreCtrl.text.trim(),
        cedula: _cedulaCtrl.text.trim(),
        telefono: _tlfCtrl.text.trim(),
        email: _emailCtrl.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onSuccess();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = ErrorSanitizer.toUserMessage(
          e,
          fallback: 'No se pudo inscribir al alumno en este momento.',
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        title: Text('Añadir Alumno a ${widget.course.nombre}'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                controller: _nombreCtrl,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: 'Nombre Completo *',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _cedulaCtrl,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: 'Cédula de Identidad *',
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _tlfCtrl,
                enabled: !_isSaving,
                decoration: const InputDecoration(labelText: 'Teléfono'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _emailCtrl,
                enabled: !_isSaving,
                decoration: const InputDecoration(
                  labelText: 'Correo Electrónico',
                ),
              ),
              _buildDialogErrorBanner(_errorMessage),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: _isSaving ? null : _submit,
            child: _isSaving
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Guardar'),
          ),
        ],
      ),
    );
  }
}

class _CoordinatorSingleTopicDialog extends StatefulWidget {
  final String title;
  final String actionLabel;
  final String initialValue;
  final String emptyValidationMessage;
  final String fallbackErrorMessage;
  final Future<void> Function(String value) onSubmit;
  final ValueChanged<String> onSuccess;

  const _CoordinatorSingleTopicDialog({
    required this.title,
    required this.actionLabel,
    this.initialValue = '',
    required this.emptyValidationMessage,
    required this.fallbackErrorMessage,
    required this.onSubmit,
    required this.onSuccess,
  });

  @override
  State<_CoordinatorSingleTopicDialog> createState() =>
      _CoordinatorSingleTopicDialogState();
}

class _CoordinatorSingleTopicDialogState
    extends State<_CoordinatorSingleTopicDialog> {
  late final TextEditingController _temaCtrl;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _temaCtrl = TextEditingController(text: widget.initialValue);
  }

  @override
  void dispose() {
    _temaCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final value = _temaCtrl.text.trim();
    if (value.isEmpty) {
      setState(() {
        _errorMessage = widget.emptyValidationMessage;
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    try {
      await widget.onSubmit(value);
      if (!mounted) return;
      Navigator.of(context).pop();
      widget.onSuccess(value);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _errorMessage = ErrorSanitizer.toUserMessage(
          e,
          fallback: widget.fallbackErrorMessage,
        );
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !_isSaving,
      child: AlertDialog(
        title: Text(widget.title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _temaCtrl,
              enabled: !_isSaving,
              decoration: const InputDecoration(labelText: 'Título del Tema *'),
              autofocus: true,
            ),
            _buildDialogErrorBanner(_errorMessage),
          ],
        ),
        actions: [
          TextButton(
            onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
            child: const Text('Cancelar'),
          ),
          ElevatedButton(
            onPressed: _isSaving ? null : _submit,
            child: _isSaving
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(widget.actionLabel),
          ),
        ],
      ),
    );
  }
}
