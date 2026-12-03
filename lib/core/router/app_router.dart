import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:umbral_immujer/features/admin/presentation/screens/error_console_screen.dart';
import 'package:umbral_immujer/features/assistant/presentation/screens/mia_chat_screen.dart';
import 'package:umbral_immujer/features/coordinator/presentation/coordinator_dashboard_page.dart';
import 'package:umbral_immujer/features/landing/presentation/pages/landing_page.dart';
import 'package:umbral_immujer/features/legal/presentation/pages/account_deletion_info_page.dart';
import 'package:umbral_immujer/features/legal/presentation/pages/privacy_policy_page.dart';
import 'package:umbral_immujer/features/legal/presentation/widgets/privacy_consent_gate_dialog.dart';
import 'package:umbral_immujer/features/reports/presentation/reports_screen.dart';
import 'package:umbral_immujer/features/student/presentation/student_dashboard_page.dart';
import 'package:umbral_immujer/features/superadmin/presentation/configuracion_general_screen.dart';
import 'package:umbral_immujer/features/superadmin/presentation/gestion_alumnos_page.dart';
import 'package:umbral_immujer/features/superadmin/presentation/gestion_cursos_page.dart';
import 'package:umbral_immujer/features/superadmin/presentation/gestion_profesores_page.dart';
import 'package:umbral_immujer/features/inscripciones/presentation/pages/inscripciones_page.dart';
import 'package:umbral_immujer/features/superadmin/presentation/gestion_usuarios_page.dart';
import 'package:umbral_immujer/features/superadmin/presentation/super_admin_dashboard.dart';
import 'package:umbral_immujer/features/teacher/presentation/teacher_dashboard_page.dart';
import 'package:umbral_immujer/src/core/config/supabase_config.dart';
import 'package:umbral_immujer/src/core/theme/app_theme.dart';
import 'package:umbral_immujer/src/core/utils/app_logger.dart';
import 'package:umbral_immujer/src/core/utils/error_sanitizer.dart';
import 'package:umbral_immujer/src/core/widgets/skeleton_loader.dart';
import 'package:umbral_immujer/src/features/auth/data/auth_repository.dart';
import 'package:umbral_immujer/src/features/auth/data/password_recovery_coordinator.dart';
import 'package:umbral_immujer/src/features/auth/domain/user_profile.dart';
import 'package:umbral_immujer/src/features/auth/presentation/login_screen.dart';
import 'package:umbral_immujer/src/features/auth/presentation/register_screen.dart';
import 'package:umbral_immujer/src/features/auth/presentation/reset_password_screen.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>();

final GoRouter appRouter = GoRouter(
  navigatorKey: rootNavigatorKey,
  initialLocation: '/',
  refreshListenable: _AuthStateNotifier(),
  redirect: (context, state) {
    final path = state.matchedLocation;

    // Permitir acceso irrestricto al flujo de restablecimiento de contraseña
    if (path == '/reset-password') {
      return null;
    }

    final recovery = PasswordRecoveryCoordinator.instance;
    if (recovery.shouldRedirectToReset(state.uri)) {
      recovery.primeFromPlatformUri(state.uri);
      return '/reset-password';
    }

    final session = SupabaseConfig.client.auth.currentSession;
    final isAuthenticated = session != null;
    final isProtected =
        _matchesPrefix(path, '/student') ||
        _matchesPrefix(path, '/alumnos') ||
        _matchesPrefix(path, '/teacher') ||
        _matchesPrefix(path, '/profesor') ||
        _matchesPrefix(path, '/coordinator') ||
        _matchesPrefix(path, '/coordinador') ||
        _matchesPrefix(path, '/reports') ||
        _matchesPrefix(path, '/reportes') ||
        _matchesPrefix(path, '/assistant') ||
        _matchesPrefix(path, '/asistente') ||
        _matchesPrefix(path, '/mia') ||
        _matchesPrefix(path, '/inscripciones') ||
        _matchesPrefix(path, '/superadmin') ||
        _matchesPrefix(path, '/admin') ||
        _matchesPrefix(path, '/configuracion-general') ||
        _matchesPrefix(path, '/gestion-');

    if (!isAuthenticated && isProtected) {
      return '/login';
    }

    if (isAuthenticated && path == '/login') {
      return _routeForCurrentRole();
    }

    if (isAuthenticated) {
      if (_matchesPrefix(path, '/alumnos')) return '/student';
      if (_matchesPrefix(path, '/profesor')) return '/teacher';
      if (_matchesPrefix(path, '/coordinador')) return '/coordinator';

      final currentRole = _currentUserRole();

      // Control de acceso estricto basado en roles para rutas de Super Admin y Admin
      if ((_matchesPrefix(path, '/superadmin') || _matchesPrefix(path, '/admin')) &&
          currentRole != UserRole.superAdmin) {
        AppLogger.warning(
          'Acceso denegado a ruta Super Admin: $path por usuario con rol $currentRole',
          tag: 'SECURITY_ROUTER',
        );
        return _routeForRole(currentRole);
      }

      // Control de acceso para rutas de Coordinación
      if (_matchesPrefix(path, '/coordinator') &&
          currentRole != UserRole.coordinador &&
          currentRole != UserRole.superAdmin) {
        AppLogger.warning(
          'Acceso denegado a ruta Coordinador: $path por usuario con rol $currentRole',
          tag: 'SECURITY_ROUTER',
        );
        return _routeForRole(currentRole);
      }
    }

    return null;
  },
  routes: [
    GoRoute(path: '/', builder: (context, state) => const LandingPage()),
    GoRoute(path: '/privacy', builder: (context, state) => const PrivacyPolicyPage()),
    GoRoute(path: '/privacidad', redirect: (context, state) => '/privacy'),
    GoRoute(path: '/terms', redirect: (context, state) => '/privacy'),
    GoRoute(path: '/terminos', redirect: (context, state) => '/privacy'),
    GoRoute(
      path: '/account-deletion',
      builder: (context, state) => const AccountDeletionInfoPage(),
    ),
    GoRoute(path: '/eliminar-cuenta', redirect: (context, state) => '/account-deletion'),
    GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),
    GoRoute(path: '/reset-password', builder: (context, state) => const ResetPasswordScreen()),
    GoRoute(
      path: '/register',
      builder: (context, state) {
        final roleParam = state.uri.queryParameters['role'];
        final initialRole = roleParam != null
            ? UserRole.fromString(roleParam)
            : null;
        return RegisterScreen(initialRole: initialRole);
      },
    ),
    GoRoute(
      path: '/student',
      pageBuilder: (context, state) {
        final tab = state.uri.queryParameters['tab'];
        final legacyTabIndex = int.tryParse(tab ?? '');
        final tabIndex = switch (tab) {
          'courses' => 1,
          'attendance' => 2,
          'surveys' => 3,
          _ => legacyTabIndex == null ? 0 : legacyTabIndex.clamp(0, 2) + 1,
        };
        return CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 400),
          reverseTransitionDuration: const Duration(milliseconds: 400),
          child: _AuthenticatedDashboardPage(
            allowedRoles: const [UserRole.alumno, UserRole.superAdmin],
            builder: (profile) =>
                StudentDashboardPage(profile: profile, initialIndex: tabIndex),
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final slide = Tween<Offset>(
              begin: const Offset(0.04, 0),
              end: Offset.zero,
            ).animate(animation);
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(position: slide, child: child),
            );
          },
        );
      },
    ),
    GoRoute(path: '/alumnos', redirect: (context, state) => '/student'),
    GoRoute(
      path: '/teacher',
      pageBuilder: (context, state) {
        final tab = state.uri.queryParameters['tab'];
        final legacyTabIndex = int.tryParse(tab ?? '');
        final tabIndex = switch (tab) {
          'attendance' || 'asistencia' => 1,
          'surveys' || 'encuestas' => 2,
          'revenue' || 'recaudacion' => 3,
          'students' || 'alumnos' => 4,
          _ => legacyTabIndex == null ? 0 : legacyTabIndex.clamp(0, 4),
        };
        return CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 300),
          reverseTransitionDuration: const Duration(milliseconds: 300),
          child: _AuthenticatedDashboardPage(
            allowedRoles: const [UserRole.profesor, UserRole.coordinador, UserRole.superAdmin],
            builder: (profile) =>
                TeacherDashboardPage(profile: profile, initialIndex: tabIndex),
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            final slide = Tween<Offset>(
              begin: const Offset(0.04, 0),
              end: Offset.zero,
            ).animate(animation);
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(position: slide, child: child),
            );
          },
        );
      },
    ),
    GoRoute(path: '/profesor', redirect: (context, state) => '/teacher'),
    GoRoute(
      path: '/coordinator',
      builder: (context, state) => _AuthenticatedDashboardPage(
        allowedRoles: const [UserRole.coordinador, UserRole.superAdmin],
        builder: (profile) => CoordinatorDashboardPage(profile: profile),
      ),
    ),
    GoRoute(
      path: '/superadmin',
      builder: (context, state) => _AuthenticatedDashboardPage(
        allowedRoles: const [UserRole.superAdmin],
        builder: (profile) => SuperAdminDashboardPage(profile: profile),
      ),
    ),
    GoRoute(
      path: '/superadmin/profesores',
      builder: (context, state) => _AuthenticatedDashboardPage(
        allowedRoles: const [UserRole.superAdmin],
        builder: (profile) => const GestionProfesoresPage(),
      ),
    ),
    GoRoute(
      path: '/superadmin/cursos',
      builder: (context, state) => _AuthenticatedDashboardPage(
        allowedRoles: const [UserRole.superAdmin],
        builder: (profile) => const GestionCursosPage(),
      ),
    ),
    GoRoute(
      path: '/superadmin/alumnos',
      builder: (context, state) => _AuthenticatedDashboardPage(
        allowedRoles: const [UserRole.superAdmin],
        builder: (profile) => const GestionAlumnosPage(),
      ),
    ),
    GoRoute(
      path: '/superadmin/usuarios',
      builder: (context, state) => _AuthenticatedDashboardPage(
        allowedRoles: const [UserRole.superAdmin],
        builder: (profile) => const GestionUsuariosPage(),
      ),
    ),
    GoRoute(
      path: '/superadmin/configuracion',
      builder: (context, state) => _AuthenticatedDashboardPage(
        allowedRoles: const [UserRole.superAdmin],
        builder: (profile) => const ConfiguracionGeneralScreen(),
      ),
    ),
    GoRoute(
      path: '/admin/error-console',
      builder: (context, state) => _AuthenticatedDashboardPage(
        allowedRoles: const [UserRole.superAdmin],
        builder: (profile) => const ErrorConsoleScreen(),
      ),
    ),
    GoRoute(
      path: '/superadmin/error-console',
      redirect: (context, state) => '/admin/error-console',
    ),
    GoRoute(
      path: '/configuracion-general',
      redirect: (context, state) => '/superadmin/configuracion',
    ),
    GoRoute(
      path: '/gestion-profesores',
      redirect: (context, state) => '/superadmin/profesores',
    ),
    GoRoute(
      path: '/gestion-cursos',
      redirect: (context, state) => '/superadmin/cursos',
    ),
    GoRoute(
      path: '/gestion-alumnos',
      redirect: (context, state) => '/superadmin/alumnos',
    ),
    GoRoute(
      path: '/gestion-usuarios',
      redirect: (context, state) => '/superadmin/usuarios',
    ),
    GoRoute(
      path: '/reports',
      builder: (context, state) {
        final cursoId = state.uri.queryParameters['cursoId'];
        return _AuthenticatedDashboardPage(
          allowedRoles: const [UserRole.coordinador, UserRole.superAdmin, UserRole.profesor],
          builder: (profile) => ReportsScreen(initialCursoId: cursoId),
        );
      },
    ),
    GoRoute(
      path: '/inscripciones',
      builder: (context, state) {
        return _AuthenticatedDashboardPage(
          allowedRoles: const [
            UserRole.superAdmin,
            UserRole.coordinador,
            UserRole.profesor,
            UserRole.operadorInscripcion,
          ],
          builder: (profile) => InscripcionesPage(profile: profile),
        );
      },
    ),
    GoRoute(path: '/reportes', redirect: (context, state) => '/reports'),
    GoRoute(path: '/coordinador', redirect: (context, state) => '/coordinator'),
    GoRoute(
      path: '/assistant',
      pageBuilder: (context, state) {
        final module = state.uri.queryParameters['module'] ?? 'general';
        final initialMsg = state.uri.queryParameters['message'];
        return CustomTransitionPage<void>(
          key: state.pageKey,
          transitionDuration: const Duration(milliseconds: 300),
          child: _AuthenticatedDashboardPage(
            builder: (profile) => MiaChatScreen(
              profile: profile,
              currentModule: module,
              initialMessage: initialMsg,
            ),
          ),
          transitionsBuilder: (context, animation, secondaryAnimation, child) {
            return FadeTransition(opacity: animation, child: child);
          },
        );
      },
    ),
    GoRoute(path: '/asistente', redirect: (context, state) => '/assistant'),
    GoRoute(path: '/mia', redirect: (context, state) => '/assistant'),
  ],
);

bool _matchesPrefix(String path, String prefix) =>
    path == prefix || path.startsWith('$prefix/');

UserRole _currentUserRole() {
  final role = SupabaseConfig.client.auth.currentUser?.userMetadata?['rol'];
  return UserRole.fromString(role is String ? role : null);
}

String _routeForRole(UserRole role) {
  return switch (role) {
    UserRole.superAdmin => '/superadmin',
    UserRole.coordinador => '/coordinator',
    UserRole.profesor => '/teacher',
    UserRole.alumno => '/student',
    UserRole.operadorInscripcion => '/inscripciones',
  };
}

String _routeForCurrentRole() => _routeForRole(_currentUserRole());

class _AuthStateNotifier extends ChangeNotifier {
  _AuthStateNotifier() {
    _subscription = SupabaseConfig.client.auth.onAuthStateChange.listen(
      (data) {
        notifyListeners();
      },
      onError: (_, _) {
        notifyListeners();
      },
    );
    PasswordRecoveryCoordinator.instance.addListener(_onRecoveryStateChanged);
  }

  late final StreamSubscription<AuthState> _subscription;

  void _onRecoveryStateChanged() {
    notifyListeners();
  }

  @override
  void dispose() {
    PasswordRecoveryCoordinator.instance.removeListener(
      _onRecoveryStateChanged,
    );
    unawaited(_subscription.cancel());
    super.dispose();
  }
}

class _AuthenticatedDashboardPage extends StatefulWidget {
  const _AuthenticatedDashboardPage({
    required this.builder,
    this.allowedRoles,
  });

  final Widget Function(UserProfile profile) builder;
  final List<UserRole>? allowedRoles;

  @override
  State<_AuthenticatedDashboardPage> createState() =>
      _AuthenticatedDashboardPageState();
}

class _ResolvedAuthResult {
  final UserProfile? profile;
  final String? temporalRestrictionReason;

  const _ResolvedAuthResult({
    this.profile,
    this.temporalRestrictionReason,
  });
}

class _AuthenticatedDashboardPageState
    extends State<_AuthenticatedDashboardPage> {
  late final Future<_ResolvedAuthResult> _authFuture;
  bool _consentGateTriggered = false;

  @override
  void initState() {
    super.initState();
    _authFuture = _resolveAuth();
  }

  Future<_ResolvedAuthResult> _resolveAuth() async {
    final repo = AuthRepository(SupabaseConfig.client);
    final profile = await repo.getCurrentProfile();
    if (profile == null) {
      return const _ResolvedAuthResult();
    }
    if (profile.rol == UserRole.operadorInscripcion) {
      final restriction = await repo.getOperadorAccessRestrictionReason(profile);
      if (restriction != null) {
        return _ResolvedAuthResult(
          profile: profile,
          temporalRestrictionReason: restriction,
        );
      }
    }
    return _ResolvedAuthResult(profile: profile);
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<_ResolvedAuthResult>(
      future: _authFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: SafeArea(child: DashboardSkeleton()),
          );
        }

        final resolved = snapshot.data;
        if (snapshot.hasError || resolved?.profile == null) {
          final errorMsg = snapshot.hasError
              ? ErrorSanitizer.withContext(
                  'No se pudo cargar tu perfil',
                  snapshot.error,
                  fallbackDetail: 'Verifica tu conexión e intenta iniciar sesión nuevamente.',
                )
              : 'No se encontró el perfil de usuario.';
          AppLogger.error('Error cargando perfil en _AuthenticatedDashboardPage', tag: 'AUTH_PAGE', error: snapshot.error);

          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 48, color: AppTheme.errorRed),
                    const SizedBox(height: 16),
                    Text(
                      errorMsg,
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 14),
                    ),
                    const SizedBox(height: 20),
                    ElevatedButton.icon(
                      icon: const Icon(Icons.login_rounded),
                      onPressed: () async {
                        await SupabaseConfig.client.auth.signOut();
                        if (context.mounted) context.go('/login');
                      },
                      label: const Text('Volver al inicio de sesión'),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        if (resolved!.temporalRestrictionReason != null) {
          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 460),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AppTheme.warningOrange.withAlpha(28),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.lock_clock_rounded,
                          size: 52,
                          color: AppTheme.warningOrange,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Acceso Temporal Deshabilitado',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        resolved.temporalRestrictionReason!,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 14,
                          color: AppTheme.mutedGray,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 24),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: AppTheme.onPrimary,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.logout_rounded),
                        label: const Text('Cerrar sesión'),
                        onPressed: () async {
                          await SupabaseConfig.client.auth.signOut();
                          if (context.mounted) context.go('/login');
                        },
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        final profile = resolved.profile!;

        // Verificación estricta de roles autorizados
        if (widget.allowedRoles != null && !widget.allowedRoles!.contains(profile.rol)) {
          AppLogger.warning(
            'Acceso denegado: Usuario ${profile.id} con rol ${profile.rol} intentó acceder a vista restringida',
            tag: 'SECURITY_ACCESS_DENIED',
          );

          return Scaffold(
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: AppTheme.errorRed.withAlpha(25),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.security_rounded,
                          size: 56,
                          color: AppTheme.errorRed,
                        ),
                      ),
                      const SizedBox(height: 24),
                      const Text(
                        'Acceso Restringido (403)',
                        style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Tu cuenta con rol "${profile.rol.displayName}" no cuenta con los permisos necesarios para acceder a este módulo del sistema.',
                        textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 14, color: AppTheme.mutedGray, height: 1.4),
                      ),
                      const SizedBox(height: 28),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: AppTheme.primary,
                          foregroundColor: AppTheme.onPrimary,
                          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        icon: const Icon(Icons.arrow_forward_rounded),
                        label: const Text('Ir a mi panel autorizado', style: TextStyle(fontWeight: FontWeight.bold)),
                        onPressed: () => context.go(_routeForRole(profile.rol)),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        }

        if (!_consentGateTriggered &&
            PrivacyConsentGateDialog.needsConsent(profile)) {
          _consentGateTriggered = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) {
              unawaited(
                PrivacyConsentGateDialog.showIfNeeded(
                  context,
                  profile: profile,
                ),
              );
            }
          });
        }

        return widget.builder(profile);
      },
    );
  }
}
