import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:umbral_immujer/src/core/config/supabase_config.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';
import 'package:umbral_immujer/src/core/utils/error_sanitizer.dart';
import 'package:umbral_immujer/src/core/widgets/skeleton_loader.dart';

class GestionCursosPage extends StatefulWidget {
  const GestionCursosPage({super.key});

  @override
  State<GestionCursosPage> createState() => _GestionCursosPageState();
}

class _GestionCursosPageState extends State<GestionCursosPage> {
  final SupabaseClient _supabase = SupabaseConfig.client;

  bool _isLoading = true;
  String? _errorMessage;

  List<Map<String, dynamic>> _cursos = [];
  List<Map<String, dynamic>> _filteredCursos = [];
  List<Map<String, dynamic>> _profesores = [];

  String? _selectedStatus; // null means 'Todos'
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _loadData();
    _searchController.addListener(_applyFilters);
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      // 1. Obtener lista de profesores disponibles para asignación
      final profResponse = await _supabase
          .from('perfiles')
          .select('id, nombre_completo, cedula')
          .inFilter('rol', ['profesor', 'teacher'])
          .order('nombre_completo');

      // 2. Obtener lista de cursos con profesor, cupos y temas
      final cursosResponse = await _supabase
          .from('cursos')
          .select('''
            id,
            nombre,
            descripcion,
            horario,
            estado,
            cupo_maximo,
            admision_abierta,
            profesor_id,
            temas,
            created_at,
            perfiles:profesor_id (
              id,
              nombre_completo,
              cedula
            )
          ''')
          .order('nombre');

      if (mounted) {
        setState(() {
          _profesores = List<Map<String, dynamic>>.from(profResponse as List);
          _cursos = List<Map<String, dynamic>>.from(cursosResponse as List);
          _applyFilters();
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = ErrorSanitizer.withContext('Error al cargar cursos', e);
          _isLoading = false;
        });
      }
    }
  }

  void _applyFilters() {
    final query = _searchController.text.trim().toLowerCase();
    setState(() {
      _filteredCursos = _cursos.where((c) {
        final matchesStatus = _selectedStatus == null ||
            (c['estado'] != null &&
                c['estado'].toString().toLowerCase() == _selectedStatus!.toLowerCase());

        final nombre = (c['nombre'] ?? '').toString().toLowerCase();
        final descripcion = (c['descripcion'] ?? '').toString().toLowerCase();
        final horario = (c['horario'] ?? '').toString().toLowerCase();
        final profMap = c['perfiles'] as Map<String, dynamic>?;
        final profNombre = (profMap?['nombre_completo'] ?? '').toString().toLowerCase();

        final matchesQuery = query.isEmpty ||
            nombre.contains(query) ||
            descripcion.contains(query) ||
            horario.contains(query) ||
            profNombre.contains(query);

        return matchesStatus && matchesQuery;
      }).toList();
    });
  }

  Future<void> _showAddCursoDialog() async {
    final nombreCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final horarioCtrl = TextEditingController();
    final cupoCtrl = TextEditingController(text: '30');
    String? selectedProfesorId;
    String selectedEstado = 'activo';
    bool admisionAbierta = true;

    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            'Añadir Nuevo Curso',
            style: GoogleFonts.plusJakartaSans(
              color: AppTheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nombreCtrl,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Nombre del Curso *',
                      prefixIcon: Icon(Symbols.menu_book),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Campo requerido' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: descCtrl,
                    maxLines: 2,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Descripción / Propósito',
                      prefixIcon: Icon(Symbols.description),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: horarioCtrl,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: InputDecoration(
                      labelText: 'Días y horario del curso',
                      prefixIcon: const Icon(Symbols.schedule),
                      suffixIcon: IconButton(
                        icon: const Icon(Symbols.calendar_clock, color: AppTheme.primary),
                        tooltip: 'Elegir día, inicio y culminación',
                        onPressed: () => _pickDiaYHora(ctx, horarioCtrl, setDialogState),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => _pickDiaYHora(ctx, horarioCtrl, setDialogState),
                      icon: const Icon(Symbols.calendar_month, size: 16),
                      label: const Text('Elegir día, hora de inicio y culminación', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    initialValue: selectedProfesorId,
                    dropdownColor: AppTheme.surfaceContainer,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Profesor Asignado',
                      prefixIcon: Icon(Symbols.person),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Sin profesor asignado'),
                      ),
                      ..._profesores.map((p) {
                        final n = p['nombre_completo'] as String;
                        final ci = p['cedula'] ?? '';
                        return DropdownMenuItem<String?>(
                          value: p['id'] as String,
                          child: Text('$n ($ci)'),
                        );
                      }),
                    ],
                    onChanged: (val) => setDialogState(() => selectedProfesorId = val),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedEstado,
                    dropdownColor: AppTheme.surfaceContainer,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Estado del Curso',
                      prefixIcon: Icon(Symbols.toggle_on),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'activo', child: Text('Activo')),
                      DropdownMenuItem(value: 'finalizado', child: Text('Finalizado')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedEstado = val);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: cupoCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Cupo Máximo *',
                      hintText: 'Ej. 30',
                      prefixIcon: Icon(Symbols.group),
                    ),
                    validator: (val) {
                      final n = int.tryParse((val ?? '').trim());
                      if (n == null || n < 1 || n > 1000) {
                        return 'Ingresa un número válido entre 1 y 1000';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: AppTheme.successGreen,
                    title: const Text(
                      'Admisión de inscripciones abierta',
                      style: TextStyle(fontSize: 13, color: AppTheme.onSurface),
                    ),
                    value: admisionAbierta,
                    onChanged: (val) => setDialogState(() => admisionAbierta = val),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await _supabase.from('cursos').insert({
                    'nombre': nombreCtrl.text.trim(),
                    'descripcion': descCtrl.text.trim().isNotEmpty ? descCtrl.text.trim() : null,
                    'horario': horarioCtrl.text.trim().isNotEmpty ? horarioCtrl.text.trim() : null,
                    'profesor_id': selectedProfesorId,
                    'estado': selectedEstado,
                    'cupo_maximo': int.tryParse(cupoCtrl.text.trim()) ?? 30,
                    'admision_abierta': admisionAbierta,
                  });

                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Curso añadido con éxito.')),
                    );
                    _loadData();
                  }
                } catch (e) {
                  if (mounted) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(ErrorSanitizer.withContext('Error al añadir', e)),
                        backgroundColor: AppTheme.errorRed,
                      ),
                    );
                  }
                }
              },
              icon: const Icon(Symbols.check),
              label: const Text('Guardar'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showEditCursoDialog(Map<String, dynamic> curso) async {
    final nombreCtrl = TextEditingController(text: curso['nombre'] ?? '');
    final descCtrl = TextEditingController(text: curso['descripcion'] ?? '');
    final horarioCtrl = TextEditingController(text: curso['horario'] ?? '');
    final cupoCtrl = TextEditingController(
      text: ((curso['cupo_maximo'] as num?)?.toInt() ?? 30).toString(),
    );
    String? selectedProfesorId = curso['profesor_id'] as String?;
    String selectedEstado = (curso['estado'] as String?) ?? 'activo';
    bool admisionAbierta = (curso['admision_abierta'] as bool?) ?? true;

    final formKey = GlobalKey<FormState>();

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: AppTheme.surfaceContainerLow,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            'Editar Curso',
            style: GoogleFonts.plusJakartaSans(
              color: AppTheme.onSurface,
              fontWeight: FontWeight.bold,
            ),
          ),
          content: SingleChildScrollView(
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: nombreCtrl,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Nombre del Curso *',
                      prefixIcon: Icon(Symbols.menu_book),
                    ),
                    validator: (v) => (v == null || v.trim().isEmpty) ? 'Campo requerido' : null,
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: descCtrl,
                    maxLines: 2,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Descripción / Propósito',
                      prefixIcon: Icon(Symbols.description),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: horarioCtrl,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: InputDecoration(
                      labelText: 'Días y horario del curso',
                      prefixIcon: const Icon(Symbols.schedule),
                      suffixIcon: IconButton(
                        icon: const Icon(Symbols.calendar_clock, color: AppTheme.primary),
                        tooltip: 'Elegir día, inicio y culminación',
                        onPressed: () => _pickDiaYHora(ctx, horarioCtrl, setDialogState),
                      ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        foregroundColor: AppTheme.primary,
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                        minimumSize: Size.zero,
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: () => _pickDiaYHora(ctx, horarioCtrl, setDialogState),
                      icon: const Icon(Symbols.calendar_month, size: 16),
                      label: const Text('Elegir día, hora de inicio y culminación', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    initialValue: selectedProfesorId,
                    dropdownColor: AppTheme.surfaceContainer,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Profesor Asignado',
                      prefixIcon: Icon(Symbols.person),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Sin profesor asignado'),
                      ),
                      ..._profesores.map((p) {
                        final n = p['nombre_completo'] as String;
                        final ci = p['cedula'] ?? '';
                        return DropdownMenuItem<String?>(
                          value: p['id'] as String,
                          child: Text('$n ($ci)'),
                        );
                      }),
                    ],
                    onChanged: (val) => setDialogState(() => selectedProfesorId = val),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedEstado,
                    dropdownColor: AppTheme.surfaceContainer,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Estado del Curso',
                      prefixIcon: Icon(Symbols.toggle_on),
                    ),
                    items: const [
                      DropdownMenuItem(value: 'activo', child: Text('Activo')),
                      DropdownMenuItem(value: 'finalizado', child: Text('Finalizado')),
                    ],
                    onChanged: (val) {
                      if (val != null) {
                        setDialogState(() => selectedEstado = val);
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: cupoCtrl,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(color: AppTheme.onSurface),
                    decoration: const InputDecoration(
                      labelText: 'Cupo Máximo *',
                      hintText: 'Ej. 30',
                      prefixIcon: Icon(Symbols.group),
                    ),
                    validator: (val) {
                      final n = int.tryParse((val ?? '').trim());
                      if (n == null || n < 1 || n > 1000) {
                        return 'Ingresa un número válido entre 1 y 1000';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    activeTrackColor: AppTheme.successGreen,
                    title: const Text(
                      'Admisión de inscripciones abierta',
                      style: TextStyle(fontSize: 13, color: AppTheme.onSurface),
                    ),
                    value: admisionAbierta,
                    onChanged: (val) => setDialogState(() => admisionAbierta = val),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancelar'),
            ),
            ElevatedButton.icon(
              onPressed: () async {
                if (!formKey.currentState!.validate()) return;
                final messenger = ScaffoldMessenger.of(context);
                try {
                  await _supabase.from('cursos').update({
                    'nombre': nombreCtrl.text.trim(),
                    'descripcion': descCtrl.text.trim().isNotEmpty ? descCtrl.text.trim() : null,
                    'horario': horarioCtrl.text.trim().isNotEmpty ? horarioCtrl.text.trim() : null,
                    'profesor_id': selectedProfesorId,
                    'estado': selectedEstado,
                    'cupo_maximo': int.tryParse(cupoCtrl.text.trim()) ?? 30,
                    'admision_abierta': admisionAbierta,
                    'updated_at': DateTime.now().toIso8601String(),
                  }).eq('id', curso['id']);

                  if (ctx.mounted) Navigator.pop(ctx);
                  if (mounted) {
                    messenger.showSnackBar(
                      const SnackBar(content: Text('Curso actualizado con éxito.')),
                    );
                    _loadData();
                  }
                } catch (e) {
                  if (mounted) {
                    messenger.showSnackBar(
                      SnackBar(
                        content: Text(ErrorSanitizer.withContext('Error al actualizar', e)),
                        backgroundColor: AppTheme.errorRed,
                      ),
                    );
                  }
                }
              },
              icon: const Icon(Symbols.check),
              label: const Text('Guardar Cambios'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickDiaYHora(
    BuildContext context,
    TextEditingController controller,
    StateSetter setDialogState,
  ) async {
    final pickedDate = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now().subtract(const Duration(days: 30)),
      lastDate: DateTime.now().add(const Duration(days: 365)),
      helpText: 'SELECCIONA EL DÍA DE LA CLASE',
      cancelText: 'CANCELAR',
      confirmText: 'SIGUIENTE: INICIO',
    );

    if (pickedDate != null && context.mounted) {
      final startTime = await showTimePicker(
        context: context,
        initialTime: const TimeOfDay(hour: 8, minute: 0),
        helpText: 'SELECCIONA LA HORA DE INICIO',
        cancelText: 'CANCELAR',
        confirmText: 'CONFIRMAR',
      );

      if (startTime == null || !context.mounted) return;

      final endTime = await _pickEndTime(context, startTime);
      if (endTime == null || !context.mounted) return;

      const diasSemana = [
        'Lunes',
        'Martes',
        'Miércoles',
        'Jueves',
        'Viernes',
        'Sábado',
        'Domingo',
      ];
      final diaNombre = diasSemana[pickedDate.weekday - 1];
      final formattedHorario =
          '$diaNombre ${_formatTime(startTime)} - ${_formatTime(endTime)}';

      setDialogState(() {
        controller.text = formattedHorario;
      });
    }
  }

  Future<TimeOfDay?> _pickEndTime(
    BuildContext context,
    TimeOfDay startTime,
  ) async {
    final startMinutes = startTime.hour * 60 + startTime.minute;
    if (startMinutes == 23 * 60 + 59) {
      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Hora de inicio no válida'),
          content: const Text(
            'Selecciona una hora de inicio anterior a las 11:59 PM para '
            'poder indicar la hora de culminación.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Entendido'),
            ),
          ],
        ),
      );
      return null;
    }

    var initialEndTime = TimeOfDay(
      hour: startTime.hour < 23 ? startTime.hour + 1 : startTime.hour,
      minute: startTime.hour < 23 ? startTime.minute : 59,
    );

    while (context.mounted) {
      final endTime = await showTimePicker(
        context: context,
        initialTime: initialEndTime,
        helpText: 'SELECCIONA LA HORA DE CULMINACIÓN',
        cancelText: 'CANCELAR',
        confirmText: 'CONFIRMAR',
      );

      if (endTime == null || !context.mounted) return null;

      final endMinutes = endTime.hour * 60 + endTime.minute;
      if (endMinutes > startMinutes) return endTime;

      await showDialog<void>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Horario no válido'),
          content: const Text(
            'La hora de culminación debe ser posterior a la hora de inicio.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Elegir otra hora'),
            ),
          ],
        ),
      );
      if (!context.mounted) return null;
      initialEndTime = endTime;
    }

    return null;
  }

  String _formatTime(TimeOfDay time) {
    final hour = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final minute = time.minute.toString().padLeft(2, '0');
    final period = time.period == DayPeriod.am ? 'AM' : 'PM';
    return '$hour:$minute $period';
  }

  Future<void> _showGestionTemasDialog(Map<String, dynamic> curso) async {
    final cursoId = curso['id'] as String;
    final cursoNombre = curso['nombre']?.toString() ?? 'Curso';
    final rawTemas = curso['temas'];
    final initialTemas = rawTemas is List
        ? rawTemas.map((e) => e.toString()).toList()
        : <String>[];

    final updated = await showDialog<bool>(
      context: context,
      builder: (_) => _GestionTemasDialog(
        supabase: _supabase,
        cursoId: cursoId,
        cursoNombre: cursoNombre,
        initialTemas: initialTemas,
      ),
    );

    if (updated == true && mounted) {
      _loadData();
    }
  }

  Future<void> _confirmDeleteCurso(Map<String, dynamic> curso) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppTheme.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Confirmar Eliminación', style: TextStyle(color: AppTheme.errorRed, fontWeight: FontWeight.bold)),
        content: Text(
          '¿Estás seguro de que deseas eliminar el curso "${curso['nombre']}"?\n\nEsta acción eliminará las inscripciones, asistencias y encuestas relacionadas a este curso.',
          style: const TextStyle(color: AppTheme.onSurface),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppTheme.errorRed, foregroundColor: Colors.white),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar Curso'),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      try {
        await _supabase.from('cursos').delete().eq('id', curso['id']);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Curso eliminado correctamente.')),
          );
          _loadData();
        }
      } catch (e) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(ErrorSanitizer.withContext('Error al eliminar', e)),
              backgroundColor: AppTheme.errorRed,
            ),
          );
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/superadmin');
        }
      },
      child: Scaffold(
        backgroundColor: AppTheme.dynamicBackground,
        appBar: AppBar(
          backgroundColor: AppTheme.dynamicCard,
          elevation: 0,
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_rounded),
            tooltip: 'Volver a Super Admin',
            onPressed: () {
              if (context.canPop()) {
                context.pop();
              } else {
                context.go('/superadmin');
              }
            },
          ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Gestión de Cursos',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.bold,
                fontSize: 18,
                color: AppTheme.dynamicText,
              ),
            ),
            Text(
              'Super Admin • Control de cursos, horarios, asignaciones y estados',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: AppTheme.dynamicTextMuted,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            onPressed: _loadData,
            tooltip: 'Guardar y Sincronizar Cambios',
            icon: const Icon(Symbols.sync, color: AppTheme.primary),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: Column(
        children: [
          // Barra de controles y filtros superiores
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.dynamicCard,
              border: Border(bottom: BorderSide(color: AppTheme.dynamicBorder)),
            ),
            child: Column(
              children: [
                Row(
                  children: [
                    // Filtro por Estado
                    Expanded(
                      flex: 3,
                      child: DropdownButtonFormField<String?>(
                        initialValue: _selectedStatus,
                        dropdownColor: AppTheme.surfaceContainer,
                        isExpanded: true,
                        style: const TextStyle(color: AppTheme.onSurface),
                        decoration: const InputDecoration(
                          labelText: 'Filtrar por Estado',
                          prefixIcon: Icon(Symbols.filter_list, size: 20),
                          isDense: true,
                        ),
                        items: const [
                          DropdownMenuItem<String?>(
                            value: null,
                            child: Text('Todos los Estados', overflow: TextOverflow.ellipsis),
                          ),
                          DropdownMenuItem<String?>(
                            value: 'activo',
                            child: Text('Cursos Activos', overflow: TextOverflow.ellipsis),
                          ),
                          DropdownMenuItem<String?>(
                            value: 'finalizado',
                            child: Text('Cursos Finalizados', overflow: TextOverflow.ellipsis),
                          ),
                        ],
                        onChanged: (val) {
                          _selectedStatus = val;
                          _applyFilters();
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    // Botón Añadir Curso adaptado
                    Flexible(
                      flex: 2,
                      child: ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: AppTheme.onPrimary,
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        onPressed: _showAddCursoDialog,
                        icon: const Icon(Symbols.add_circle, size: 18),
                        label: const FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('Añadir Curso', maxLines: 1),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                // Barra de Búsqueda
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _searchController,
                        style: const TextStyle(color: AppTheme.onSurface),
                        decoration: InputDecoration(
                          hintText: 'Buscar curso por nombre, horario o profesor...',
                          prefixIcon: const Icon(Symbols.search, size: 20),
                          isDense: true,
                          suffixIcon: _searchController.text.isNotEmpty
                              ? IconButton(
                                  icon: const Icon(Symbols.close, size: 18),
                                  onPressed: () => _searchController.clear(),
                                )
                              : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Chip(
                      backgroundColor: AppTheme.surfaceContainer,
                      label: Text(
                        'Total: ${_filteredCursos.length}',
                        style: const TextStyle(fontWeight: FontWeight.bold, color: AppTheme.onSurface),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Lista de Cursos
          Expanded(
            child: _isLoading
                ? const CoursesSkeleton()
                : _errorMessage != null
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Symbols.error, color: AppTheme.errorRed, size: 48),
                            const SizedBox(height: 12),
                            Text(_errorMessage!, style: const TextStyle(color: AppTheme.errorRed)),
                            const SizedBox(height: 12),
                            ElevatedButton(onPressed: _loadData, child: const Text('Reintentar')),
                          ],
                        ),
                      )
                    : _filteredCursos.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(Symbols.menu_book, size: 64, color: AppTheme.outline),
                                const SizedBox(height: 12),
                                Text(
                                  'No se encontraron cursos con estos filtros.',
                                  style: GoogleFonts.plusJakartaSans(
                                    color: AppTheme.onSurfaceVariant,
                                    fontSize: 15,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.only(left: 16, right: 16, top: 16, bottom: 88),
                            itemCount: _filteredCursos.length,
                            separatorBuilder: (_, _) => const SizedBox(height: 10),
                            itemBuilder: (context, index) {
                              final c = _filteredCursos[index];
                              final nombre = c['nombre'] ?? 'Sin Nombre';
                              final descripcion = c['descripcion'] ?? 'Sin descripción disponible';
                              final horario = c['horario'] ?? 'Horario por coordinar';
                              final estado = (c['estado'] as String?) ?? 'activo';
                              final profMap = c['perfiles'] as Map<String, dynamic>?;
                              final profNombre = profMap?['nombre_completo'] ?? 'Sin Profesor Asignado';
                              final temasCount = (c['temas'] is List) ? (c['temas'] as List).length : 0;

                              final isActivo = estado.toLowerCase() == 'activo';

                              return Card(
                                elevation: 0,
                                color: AppTheme.surfaceContainerLow,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                  side: const BorderSide(color: AppTheme.outlineVariant),
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.all(16),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // Cabecera: Avatar, Nombre del Curso y Estado
                                      Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          CircleAvatar(
                                            backgroundColor: isActivo
                                                ? AppTheme.primaryContainer.withAlpha(40)
                                                : AppTheme.outlineVariant.withAlpha(40),
                                            foregroundColor: isActivo ? AppTheme.primary : AppTheme.outline,
                                            radius: 20,
                                            child: Icon(
                                              isActivo ? Symbols.menu_book : Symbols.archive,
                                              size: 20,
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: Row(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    nombre,
                                                    maxLines: 2,
                                                    overflow: TextOverflow.ellipsis,
                                                    softWrap: true,
                                                    style: GoogleFonts.plusJakartaSans(
                                                      fontWeight: FontWeight.w700,
                                                      fontSize: 16,
                                                      color: AppTheme.onSurface,
                                                      height: 1.25,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                                                  decoration: BoxDecoration(
                                                    color: isActivo
                                                        ? AppTheme.successGreen.withAlpha(30)
                                                        : AppTheme.outline.withAlpha(30),
                                                    borderRadius: BorderRadius.circular(8),
                                                  ),
                                                  child: Text(
                                                    estado.toUpperCase(),
                                                    maxLines: 1,
                                                    style: TextStyle(
                                                      fontSize: 11,
                                                      fontWeight: FontWeight.bold,
                                                      color: isActivo ? AppTheme.successGreen : AppTheme.outline,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 8),
                                      // Descripción
                                      Text(
                                        descripcion,
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          color: AppTheme.onSurfaceVariant,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      // Metadatos (Profesor, Horario, Temas)
                                      Wrap(
                                        spacing: 12,
                                        runSpacing: 6,
                                        crossAxisAlignment: WrapCrossAlignment.center,
                                        children: [
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Symbols.person, size: 14, color: AppTheme.primary),
                                              const SizedBox(width: 4),
                                              ConstrainedBox(
                                                constraints: const BoxConstraints(maxWidth: 180),
                                                child: Text(
                                                  profNombre,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  softWrap: true,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                    color: AppTheme.primary,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const Icon(Symbols.schedule, size: 14, color: AppTheme.onSurfaceVariant),
                                              const SizedBox(width: 4),
                                              ConstrainedBox(
                                                constraints: const BoxConstraints(maxWidth: 180),
                                                child: Text(
                                                  horario,
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  softWrap: true,
                                                  style: const TextStyle(fontSize: 12, color: AppTheme.onSurfaceVariant),
                                                ),
                                              ),
                                            ],
                                          ),
                                           if (temasCount > 0)
                                            Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(Symbols.topic, size: 14, color: AppTheme.tertiary),
                                                const SizedBox(width: 4),
                                                Text('$temasCount temas', style: const TextStyle(fontSize: 12, color: AppTheme.tertiary)),
                                              ],
                                            ),
                                          Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              Icon(
                                                Symbols.group,
                                                size: 14,
                                                color: (c['admision_abierta'] as bool? ?? true)
                                                    ? AppTheme.successGreen
                                                    : AppTheme.warningOrange,
                                              ),
                                              const SizedBox(width: 4),
                                              Text(
                                                'Cupo máx: ${(c['cupo_maximo'] as num?)?.toInt() ?? 30}'
                                                '${(c['admision_abierta'] as bool? ?? true) ? '' : ' (Adm. cerrada)'}',
                                                style: TextStyle(
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                  color: (c['admision_abierta'] as bool? ?? true)
                                                      ? AppTheme.successGreen
                                                      : AppTheme.warningOrange,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      const Divider(height: 14, thickness: 0.5, color: AppTheme.outlineVariant),
                                      // Botones de acción: Gestionar Temas, Editar y Eliminar
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.end,
                                        children: [
                                          IconButton(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.all(8),
                                            constraints: const BoxConstraints(),
                                            icon: const Icon(Symbols.topic, color: AppTheme.tertiary, size: 20),
                                            tooltip: 'Gestionar Temas',
                                            onPressed: () => _showGestionTemasDialog(c),
                                          ),
                                          const SizedBox(width: 8),
                                          IconButton(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.all(8),
                                            constraints: const BoxConstraints(),
                                            icon: const Icon(Symbols.edit, color: AppTheme.primary, size: 20),
                                            tooltip: 'Editar Curso',
                                            onPressed: () => _showEditCursoDialog(c),
                                          ),
                                          const SizedBox(width: 8),
                                          IconButton(
                                            visualDensity: VisualDensity.compact,
                                            padding: const EdgeInsets.all(8),
                                            constraints: const BoxConstraints(),
                                            icon: const Icon(Symbols.delete, color: AppTheme.errorRed, size: 20),
                                            tooltip: 'Eliminar Curso',
                                            onPressed: () => _confirmDeleteCurso(c),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
    ),
  );
}
}

class _GestionTemasDialog extends StatefulWidget {
  final SupabaseClient supabase;
  final String cursoId;
  final String cursoNombre;
  final List<String> initialTemas;

  const _GestionTemasDialog({
    required this.supabase,
    required this.cursoId,
    required this.cursoNombre,
    required this.initialTemas,
  });

  @override
  State<_GestionTemasDialog> createState() => _GestionTemasDialogState();
}

class _GestionTemasDialogState extends State<_GestionTemasDialog> {
  final TextEditingController _newTemaCtrl = TextEditingController();
  late final List<String> _temasList;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _temasList = List<String>.from(widget.initialTemas);
  }

  @override
  void dispose() {
    _newTemaCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveTemas() async {
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _isSaving = true);
    try {
      await widget.supabase.from('cursos').update({
        'temas': _temasList,
        'updated_at': DateTime.now().toIso8601String(),
      }).eq('id', widget.cursoId);

      // Mantener sincronizada la tabla relacional temas_curso usada en reportes
      try {
        await widget.supabase
            .from('temas_curso')
            .delete()
            .eq('curso_id', widget.cursoId);
        if (_temasList.isNotEmpty) {
          await widget.supabase.from('temas_curso').insert([
            for (var i = 0; i < _temasList.length; i++)
              {
                'curso_id': widget.cursoId,
                'titulo': _temasList[i],
                'orden': i + 1,
              },
          ]);
        }
      } catch (_) {
        // No bloquear el guardado principal si temas_curso no está disponible por política previa
      }

      if (!mounted) return;
      Navigator.pop(context, true);
      messenger.showSnackBar(
        const SnackBar(content: Text('Temas del curso actualizados con éxito.')),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      messenger.showSnackBar(
        SnackBar(
          content: Text(ErrorSanitizer.withContext('Error al guardar temas', e)),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: AppTheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: AppTheme.tertiary.withAlpha(30),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Icon(Symbols.topic, color: AppTheme.tertiary, size: 22),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Temas del Curso',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                    color: AppTheme.onSurface,
                  ),
                ),
                Text(
                  widget.cursoNombre,
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppTheme.onSurfaceVariant,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _newTemaCtrl,
                      enabled: !_isSaving,
                      style: const TextStyle(color: AppTheme.onSurface),
                      decoration: const InputDecoration(
                        labelText: 'Nuevo Tema / Práctica',
                        hintText: 'Ej. Torta Selva Negra',
                        prefixIcon: Icon(Symbols.add_task),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.tertiary,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    onPressed: _isSaving
                        ? null
                        : () {
                            final text = _newTemaCtrl.text.trim();
                            if (text.isNotEmpty) {
                              setState(() {
                                _temasList.add(text);
                                _newTemaCtrl.clear();
                              });
                            }
                          },
                    child: const Icon(Symbols.add, size: 20),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Temario registrado (${_temasList.length} temas):',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                  color: AppTheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              if (_temasList.isEmpty)
                Container(
                  padding: const EdgeInsets.all(20),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppTheme.outlineVariant),
                  ),
                  child: const Text(
                    'No hay temas registrados aún. Escribe el primer tema arriba.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppTheme.outline, fontSize: 13),
                  ),
                )
              else
                ReorderableListView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: _temasList.length,
                  // ignore: deprecated_member_use
                  onReorder: (oldIndex, newIndex) {
                    if (_isSaving) return;
                    setState(() {
                      if (newIndex > oldIndex) newIndex -= 1;
                      final item = _temasList.removeAt(oldIndex);
                      _temasList.insert(newIndex, item);
                    });
                  },
                  itemBuilder: (context, idx) {
                    final tema = _temasList[idx];
                    return Container(
                      key: ValueKey('$tema-$idx'),
                      margin: const EdgeInsets.only(bottom: 6),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(
                        color: AppTheme.surfaceContainer,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppTheme.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          Text(
                            '${idx + 1}.',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              color: AppTheme.tertiary,
                              fontSize: 12,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              tema,
                              maxLines: 3,
                              overflow: TextOverflow.ellipsis,
                              softWrap: true,
                              style: const TextStyle(
                                color: AppTheme.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Symbols.edit, size: 18, color: AppTheme.primary),
                            tooltip: 'Editar Tema',
                            onPressed: _isSaving
                                ? null
                                : () async {
                                    final edited = await showDialog<String>(
                                      context: context,
                                      builder: (_) => _EditTemaPromptDialog(initialTema: tema),
                                    );
                                    if (!mounted) return;
                                    if (edited != null && edited.isNotEmpty) {
                                      setState(() {
                                        _temasList[idx] = edited;
                                      });
                                    }
                                  },
                          ),
                          IconButton(
                            icon: const Icon(Symbols.delete, size: 18, color: AppTheme.errorRed),
                            tooltip: 'Eliminar Tema',
                            onPressed: _isSaving
                                ? null
                                : () {
                                    setState(() {
                                      _temasList.removeAt(idx);
                                    });
                                  },
                          ),
                        ],
                      ),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        ElevatedButton.icon(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppTheme.primary,
            foregroundColor: AppTheme.onPrimary,
          ),
          onPressed: _isSaving ? null : _saveTemas,
          icon: const Icon(Symbols.check),
          label: Text(_isSaving ? 'Guardando...' : 'Guardar Temas'),
        ),
      ],
    );
  }
}

class _EditTemaPromptDialog extends StatefulWidget {
  final String initialTema;

  const _EditTemaPromptDialog({required this.initialTema});

  @override
  State<_EditTemaPromptDialog> createState() => _EditTemaPromptDialogState();
}

class _EditTemaPromptDialogState extends State<_EditTemaPromptDialog> {
  late final TextEditingController _editCtrl;

  @override
  void initState() {
    super.initState();
    _editCtrl = TextEditingController(text: widget.initialTema);
  }

  @override
  void dispose() {
    _editCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Editar Tema'),
      content: TextField(
        controller: _editCtrl,
        autofocus: true,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancelar'),
        ),
        ElevatedButton(
          onPressed: () => Navigator.pop(context, _editCtrl.text.trim()),
          child: const Text('Aceptar'),
        ),
      ],
    );
  }
}