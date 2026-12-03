import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:hive_flutter/hive_flutter.dart';

import 'core/router/app_router.dart';
import 'core/services/error_tracking_service.dart';
import 'features/teacher/data/attendance_offline_service.dart';
import 'src/core/config/supabase_config.dart';
import 'src/core/services/online_user_presence_service.dart';
import 'src/core/services/push_notification_service.dart';
import 'src/core/services/web_update_service.dart';
import 'src/core/theme/app_theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Inicializa Hive y el servicio de persistencia y sincronización offline de asistencias.
  await Hive.initFlutter();
  await AttendanceOfflineService.instance.initialize();

  // Inicializa Firebase y el servicio de notificaciones push (FCM y barra de estado)
  try {
    if (!kIsWeb) {
      await Firebase.initializeApp();
    }
  } catch (e) {
    debugPrint('[main] Firebase inicializado en modo fallback local: $e');
  }
  await PushNotificationService.instance.initialize();

  // Inicializa Supabase con valores de compilación recibidos mediante --dart-define.
  await SupabaseConfig.initialize();
  await OnlineUserPresenceService.instance.initialize(SupabaseConfig.client);

  // Inicializa y recupera la preferencia de tema guardada (claro/oscuro).
  await ThemeController.initialize();

  // Configura observadores globales para registrar errores en telemetría Supabase y memoria.
  ErrorTrackingService.currentRouteProvider = () {
    try {
      final uri = appRouter.routerDelegate.currentConfiguration.uri.toString();
      return uri.isNotEmpty ? uri : '/';
    } catch (_) {
      return '/';
    }
  };

  FlutterError.onError = (details) {
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
    ErrorTrackingService.instance.captureWidgetError(details);
  };

  PlatformDispatcher.instance.onError = (error, stack) {
    return ErrorTrackingService.instance.captureAsyncError(error, stack);
  };

  runApp(const UmbralApp());
}

class UmbralApp extends StatefulWidget {
  const UmbralApp({super.key});

  @override
  State<UmbralApp> createState() => _UmbralAppState();
}

class _UmbralAppState extends State<UmbralApp> {
  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(
            WebUpdateService.instance.initialize(
              navigatorKey: rootNavigatorKey,
            ),
          );
        }
      });
    }
  }

  @override
  void dispose() {
    if (kIsWeb) {
      WebUpdateService.instance.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.themeMode,
      builder: (context, _) {
        return MaterialApp.router(
          title: 'UMBRAL - IMMUJER',
          debugShowCheckedModeBanner: false,
          theme: AppTheme.lightTheme,
          darkTheme: AppTheme.darkTheme,
          themeMode: ThemeController.themeMode.value,
          routerConfig: appRouter,
        );
      },
    );
  }
}
