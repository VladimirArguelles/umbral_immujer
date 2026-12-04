# Auditoría integral pre-presentación — actualización 2026-12-04

**Dictamen actual:** 🔴 **REQUIERE CONFIRMACIÓN/CORRECCIÓN ANTES DE CERTIFICAR PRODUCCIÓN**  
**Modo:** Solo lectura y compilación local. No se modificó código de la aplicación ni la base de datos. No hubo commits ni despliegues.

> Esta actualización precede al informe histórico del 2026-12-03, conservado íntegro más abajo. Algunas observaciones de código de ese informe ya no corresponden al estado actual del checkout. Los hallazgos de producción del histórico no pudieron revalidarse en esta sesión y deben tratarse como pendientes hasta consultar el proyecto Supabase vigente.

## 1. Semáforo actual

| Área | Estado | Evidencia y alcance |
| :--- | :---: | :--- |
| Flutter: análisis, pruebas y compilaciones | 🟢 | `flutter analyze` limpio; 67 pruebas pasan; compilaciones release de Android y Web exitosas. |
| Secretos del cliente | 🟢 | No se encontraron patrones de `SERVICE_ROLE_KEY`, `service_role`, `sb_secret_` ni JWT en `lib/`, `web/` o el código fuente Android. `.env` solo declara `SUPABASE_URL` y `SUPABASE_ANON_KEY` y está ignorado por Git. |
| Supabase producción (RLS, Storage, Auth/CORS) | 🔴 | No hay CLI de Supabase ni herramienta de introspección disponible en esta sesión; tampoco se revalidó aquí el conjunto actual de migraciones. El informe histórico registra fallos críticos, que no se pueden dar por corregidos sin una consulta actual de solo lectura. |
| Estabilidad funcional / mantenibilidad | 🟡 | Se detectaron riesgos acotados de validación, manejo silencioso de errores, datos en logs y ciclo de vida de controladores. |
| Estado del checkout | 🟡 | Había cambios locales ajenos a esta auditoría, incluido un archivo de migración sin seguimiento. No se asumió que estén desplegados ni se incluyeron en commits. |

## 2. Resultados de verificación

| Comprobación | Resultado | Observaciones |
| :--- | :---: | :--- |
| `flutter pub get` | 🟢 PASS | Dependencias resueltas sin error. |
| `flutter analyze` | 🟢 PASS | `No issues found!`. No informa errores de análisis estático ni código muerto detectable por sus reglas. |
| `flutter test` | 🟢 PASS | 67 pruebas pasan. Se observaron avisos informativos de fuentes PDF sin soporte Unicode y un log esperado de fallo de red en una prueba negativa. |
| `flutter pub outdated` | 🟡 WARN | 28 dependencias bloqueadas en versiones anteriores actualizables y 8 dependencias limitadas por constraints a versiones anteriores a las resolubles. No se actualizaron para evitar cambios de alcance. |
| APK release | 🟢 PASS | Compiló con `.env`; `build/app/outputs/flutter-apk/app-release.apk`, 73.710.072 bytes (70,3 MiB). Gradle advirtió que `firebase_core` usa Kotlin Gradle Plugin, con incompatibilidad futura anunciada por Flutter. La firma no se validó independientemente con `apksigner`. |
| Web release | 🟢 PASS | `build/web` generado; `main.dart.js` de 5.564.754 bytes. `_redirects` se copió correctamente. El dry-run de Wasm reportó incompatibilidades en `image 4.3.0`; el build JS normal terminó bien. |
| Secretos / carpeta prohibida | 🟢 | No se imprimieron valores de `.env`; los archivos de entorno y firma no están rastreados. `docs/` no existe y no fue generada. |

Las compilaciones corresponden al **checkout local actual**, que contiene modificaciones pendientes; no equivalen a una versión ya aprobada o desplegada. Los artefactos generados permanecen bajo `build/`, ignorados por Git.

## 3. Hallazgos actuales y acciones recomendadas

| ID | Área / evidencia | Severidad | Hallazgo y corrección recomendada |
| :---: | :--- | :---: | :--- |
| A-01 | Supabase producción; informe histórico del 2026-12-03 | 🔴 Crítico pendiente de confirmar | El informe previo registró políticas ausentes en buckets privados y permisos RLS demasiado amplios. No fue posible consultar el estado actual. Antes de presentar, obtener una revisión de solo lectura del esquema, políticas, Storage, funciones/grants y allowlist de Auth/CORS. Las propuestas SQL A–C del apéndice histórico son candidatas, no deben ejecutarse hasta cotejarlas con el estado actual y recibir aprobación. |
| A-02 | Checkout local; `git status --short` | 🟡 Advertencia | Existen modificaciones en repositorios/widgets de coordinación, alumnado, administración, autenticación y `web/manifest.json`, además de una migración y pruebas sin seguimiento. Esos cambios no están demostrados como desplegados. Revisarlos y aprobarlos en un flujo posterior; no se hizo commit ni push. |
| A-03 | `lib/features/superadmin/presentation/gestion_cursos_page.dart` | 🟡 Advertencia | Los diálogos de agregar/editar curso crean cuatro `TextEditingController` locales cada uno y no los liberan al cerrar el diálogo. Envolver `await showDialog(...)` en `try/finally` y llamar `dispose()` a los cuatro controladores. |
| A-04 | `lib/features/coordinator/presentation/widgets/coordinator_roster_dialogs.dart`; `coordinator_repository.dart` | 🟡 Advertencia | El formulario solo comprueba que la cédula original no esté vacía; luego el repositorio elimina todo salvo caracteres alfanuméricos. Una entrada formada solo por signos pasa la validación y se transforma en cadena vacía. Validar el valor normalizado y rechazarlo antes de invocar Supabase. |
| A-05 | `lib/features/superadmin/presentation/gestion_usuarios_page.dart`; `lib/features/inscripciones/data/inscripciones_repository.dart` | 🟡 Advertencia | Al fallar la función Edge y el RPC de eliminación, existe fallback que borra solo `perfiles`; eso puede dejar una cuenta activa en `auth.users` sin perfil correspondiente. No hacer borrado parcial: propagar el error y exigir que la eliminación autorizada gestione ambos registros de forma atómica. |
| A-06 | `lib/features/profile/data/profile_repository.dart` | 🟡 Advertencia | `uploadAvatar` captura cualquier excepción y devuelve `null` sin log ni señal diferenciada; la UI puede confundir fallo de red/permisos con ausencia de avatar. Registrar el error y propagarlo o devolver un resultado explícito de éxito/error. |
| A-07 | `lib/src/features/auth/data/auth_repository.dart`; `lib/src/core/services/push_notification_service.dart` | 🟡 Advertencia | Los logs incluyen el correo completo de recuperación y el token FCM. Eliminar o redactar esos valores antes de escribir en logs. El token solo se obtiene si Firebase está configurado. |
| A-08 | `android/app/build.gradle.kts`; `android/app/google-services.json` | 🟡 Advertencia | `targetSdk = 34`; el identificador de aplicación sigue siendo `com.example.umbral_immujer`. Confirmar que ambos son los valores deseados para el canal de distribución, sin cambiar el application ID si ya hay instalaciones que deban actualizarse. No existe `google-services.json`; FCM nativo no queda configurado y `main.dart` continúa en fallback. |
| A-09 | `pubspec.yaml`; build Android/Web | 🟡 Advertencia | Hay actualizaciones disponibles y el build advierte compatibilidad futura del plugin Kotlin de `firebase_core`; el dry-run Wasm señala `image 4.3.0`. Planificar actualizaciones compatibles después de validar regresiones, no aplicar upgrades masivos antes de la presentación. |
| A-10 | `lib/` | 🟡 Advertencia | 86 de 160 archivos Dart superan 250 líneas. No bloquea los builds, pero aumenta el costo de revisión y mantenimiento; dividir gradualmente archivos grandes después de estabilizar la presentación. |
| A-11 | `lib/core/router/app_router.dart` | 🟡 Advertencia | El redireccionamiento inicial usa `userMetadata['rol']`; las páginas protegidas vuelven a cargar el perfil y validan `allowedRoles`, por lo que la UI no sustituye RLS. Mantener metadata sincronizada para evitar redirecciones obsoletas y confirmar que la autorización efectiva esté en políticas/RPC del servidor. |
| A-12 | Supabase Auth/CORS | 🟡 No verificable | El host configurado en `.env` coincide con el host Supabase permitido por el CSP web. La allowlist de redirect URLs y las reglas CORS reales de Supabase no son verificables desde el checkout; confirmarlas en el proyecto antes de probar recuperación de contraseña en producción. |

## 4. Correcciones exactas pendientes de aprobación

1. **Base de datos:** consultar primero el esquema y las políticas actuales. Si siguen vigentes los hallazgos históricos, aplicar una migración revisada que limite Storage privado al propietario y al personal asignado, restrinja políticas a roles autenticados, impida borrados de pagos por alumnado, y use `alumnos.correo` con guardia de rol en `aprobar_solicitud()`. El SQL detallado del apéndice es histórico y requiere cotejo antes de ejecutarse.
2. **Cédula:** tras normalizar, rechazar explícitamente la cadena vacía antes de llamar al repositorio/Supabase; usar el validador de dominio existente si define el formato aceptado.
3. **Controladores:** liberar todos los controladores de ambos diálogos de cursos en `finally`, incluso si la presentación del diálogo falla.
4. **Eliminación de cuentas:** retirar el fallback de borrado directo de `perfiles`; devolver el fallo al usuario y usar una operación administrativa autorizada que elimine la cuenta y su perfil coherentemente.
5. **Logs:** no registrar correo ni token FCM sin redactar.
6. **Distribución Android:** decidir si FCM forma parte de la presentación y configurar Firebase solo si aplica; confirmar target SDK y conservar el application ID usado por instalaciones existentes.

**Cambios no aplicados:** ninguno en código de aplicación, SQL de producción, commits ni despliegues. Las compilaciones generaron artefactos ignorados bajo `build/`; el único archivo fuera de `build/` actualizado por esta auditoría es este informe solicitado.

---

# Registro histórico de auditoría — UMBRAL IMMUJER (2026-12-03)

**Fecha de auditoría:** 2026-12-03  
**Modo de ejecución:** Solo lectura / auditoría (sin commits, sin despliegues y sin modificaciones en producción ni en el código fuente)  
**Alcance:** Aplicación Flutter (Android y Web) + Backend Supabase (`kkgacvhbcxgoxjpnkxmw`: PostgreSQL, RLS, RPCs, Triggers, Storage, Auth y Edge Functions)

---

## 1. Semáforo de Estado General

| Dimensión Auditada | Estado | Resumen Ejecutivo |
| :--- | :---: | :--- |
| **Estado General Pre-Presentación** | 🔴 **CRÍTICO** | **Bloquea flujos clave de presentación** si no se aplican antes 3 correcciones puntuales (políticas Storage privadas, columna `correo` vs `email` en `alumnos` y endurecimiento RLS). |
| **Compilación y Estabilidad Base (Flutter)** | 🟢 **OK** | `flutter analyze` sin incidencias (`0 issues`), `65/65` tests en verde y compilaciones `--release` exitosas en **Android APK** (`70.3 MB`) y **Web**. |
| **Seguridad de Cliente y Secretos** | 🟢 **OK** | Cero claves `SERVICE_ROLE_KEY` o secretos hardcodeados en `lib/`, `web/` o `android/`. Variables inyectadas vía `--dart-define-from-file=.env`. |
| **Storage Buckets (`comprobantes` / `justificativos`)** | 🔴 **CRÍTICO** | **0 políticas RLS** en `storage.objects` para los buckets privados `comprobantes` y `justificativos` tras eliminación manual en Dashboard (`2026-12-03 01:08:53Z`). |
| **Integridad Esquema SQL vs Modelo Dart** | 🔴 **CRÍTICO** | `aprobar_solicitud()` y `CoordinatorRepository.coordinatorAddStudent()` referencian la columna inexistente `alumnos.email` (la columna real es `correo`). |
| **Row Level Security (RLS) PostgreSQL** | 🔴 **CRÍTICO** | Las 22 tablas de `public` tienen RLS activo (`true`), pero existen políticas permisivas que permiten a cualquier `profesor` leer/editar/borrar entre cursos y a `alumno` borrar su propio pago en `respuestas_encuesta`. |
| **Flujos de Auth, Roles y UX Crítica** | 🟡 **ADVERTENCIA** | Login y recuperación por correo funcionan en Web y Android, pero el registro público docente y la recuperación por cédula están bloqueados por RLS `anon`; diálogos de Coordinación cierran antes del `await`. |
| **Multiplataforma (Android / Web / Edge)** | 🟡 **ADVERTENCIA** | Ambos builds compilan, pero hay `import 'dart:io'` en código compartido, plantilla por defecto en `web/manifest.json`, `google-services.json` ausente y Edge Function huérfana `login-guard` con CORS desactualizado. |

---

## 2. Resultado de Compilaciones, Análisis Estático y Tests

Todas las comprobaciones se ejecutaron en limpio contra el estado actual del repositorio usando `--dart-define-from-file=.env`:

| Verificación | Comando Ejecutado | Resultado | Detalles Observados |
| :--- | :--- | :---: | :--- |
| **Análisis estático** | `flutter analyze` | 🟢 **PASS** | `No issues found! (ran in 21.4s)` (`exit code 0`). |
| **Suite de pruebas** | `flutter test` | 🟢 **PASS** | `00:14 +65: All tests passed!` across 13 archivos en `test/` (`exit code 0`). Solo warnings informativos de fuentes Unicode en tests PDF y log esperado del test negativo de red en `web_update_service_test.dart`. |
| **Dependencias** | `flutter pub get` | 🟡 **WARN** | `Got dependencies!` `44 packages have newer versions incompatible with dependency constraints.` (`! xml 7.0.1` en override). |
| **Build Android (APK)** | `flutter build apk --release --dart-define-from-file=.env` | 🟢 **PASS** | `Running Gradle task 'assembleRelease'... 265,9s` → `build\app\outputs\flutter-apk\app-release.apk` (`73,693,688 bytes` / `70.3 MB`, firmado con `android/key.properties`, `exit code 0`). Warning de Gradle por Kotlin Gradle Plugin (`firebase_core`). |
| **Build Web (Bundle)** | `flutter build web --release --base-href "/" --dart-define-from-file=.env` | 🟢 **PASS** | `Compiling lib\main.dart for the Web... 320,2s` → `build\web` (`main.dart.js` `5,561,920 bytes`, `flutter_bootstrap.js`, `index.html`, `exit code 0`). Wasm dry-run reportó incompatibilidad en dependencia transitiva `image-4.3.0`. |

---

## 3. Tabla Maestra de Hallazgos

| ID | Archivo / Tabla / Objeto | Severidad | Descripción del Problema | Solución Recomendada |
| :---: | :--- | :---: | :--- | :--- |
| **H-01** | `storage.objects` (buckets `comprobantes`, `justificativos`, `updates`) | 🔴 **Crítico** | Al `2026-12-03T01:08:53.072Z` (`source: dashboard`) se ejecutó `DROP POLICY IF EXISTS` y quedaron **0 políticas** para `comprobantes` (`public=false`) y `justificativos` (`public=false`). Alumna, docente y coordinación fallan al subir comprobantes/justificativos o generar URLs firmadas (`createSignedUrl`). | Restaurar políticas `SELECT`, `INSERT`, `UPDATE`, `DELETE` para `authenticated` en `storage.objects` acotadas a propietario (`alumnos.id` en el nombre del objeto), profesor del curso y `coordinador`/`super_admin`. |
| **H-02** | `public.aprobar_solicitud()` / `public.alumnos` / `coordinator_repository.dart:434` / `auth_repository.dart:814` | 🔴 **Crítico** | `public.alumnos` solo posee la columna `correo` (no `email`). Tres puntos leen o escriben `email` y fallan en PostgreSQL: (1) `aprobar_solicitud` (`crear_alumno` y `editar_alumno`), (2) `coordinatorAddStudent()` en `coordinator_repository.dart:434`, y (3) `sendPasswordResetEmail()` en `auth_repository.dart:814`. Además `aprobar_solicitud` carece de validación interna de rol `is_coordinador() OR is_super_admin()`. | Actualizar `aprobar_solicitud` (usar `correo` + agregar guardia de rol), cambiar `'email'` por `'correo'` en `coordinator_repository.dart:434` y remover la consulta `SELECT` directa a `alumnos` desde `anon` en `auth_repository.dart`. |
| **H-03** | `public.respuestas_encuesta`, `public.encuestas_participacion`, `public.temas_curso`, `public.cursos` | 🔴 **Crítico** | (1) `respuestas_delete_policy` (`roles={public}`) permite al `alumno` eliminar su propia respuesta/pago y a cualquier `profesor` eliminar respuestas de otros cursos. (2) `respuestas_select_all`, `respuestas_insert_scoped`, `respuestas_update_scoped` y `encuestas_select_scoped`/`encuestas_delete_policy` usan `is_profesor()` o `perfiles.rol='profesor'` sin validar `curso_id`. (3) `temas_curso_insert_admin` / `temas_curso_update_admin` permiten editar temas de cualquier curso. (4) `cursos_update_admin_prof` (`roles={public}`) tiene `with_check = null`. | Recrear políticas `TO authenticated` restringiendo `profesor` únicamente a cursos asignados (`c.profesor_id = auth.uid()` o vía `profesores`), prohibir `DELETE` al rol `alumno` en `respuestas_encuesta` y añadir `WITH CHECK` en `cursos_update_admin_prof`. |
| **H-04** | `auth_repository.dart:241-392, 529-558, 785-835`, `register_screen.dart:50-53`, `app_router.dart:341-344` | 🟡 **Advertencia** | (1) `sendPasswordResetEmail` consulta `perfiles` y `alumnos` como `anon` cuando se ingresa una cédula, fallando por RLS. (2) `checkProfesorPreRegistered` falla como `anon`, `handle_new_user()` fuerza `v_rol = 'alumno'` en registros públicos y `tr_prevent_unauthorized_role_change` impide auto-promoción, pero `register_screen.dart` aún muestra opciones de profesor/coordinador. (3) `_currentUserRole()` lee `userMetadata?['rol']` antes de consultar `perfiles`. | Exponer RPC segura (`SECURITY DEFINER`) mínima para recuperación o exigir correo electrónico en `ForgotPasswordDialog`; dejar el autoregistro público solo para alumnas pre-registradas (alta docente vía Super Admin/Edge Function) y sincronizar el rol desde `perfiles`. |
| **H-05** | `gestion_cursos_page.dart:879-882` / `public.cursos` vs `public.temas_curso` | 🟡 **Advertencia** | `tr_sync_temas_curso_to_cursos` propaga cambios de `temas_curso -> cursos.temas`, pero `GestionCursosPage` actualiza solo `cursos.temas` JSONB sin sincronizar `temas_curso`, desactualizando `view_reporte_temas_curso` en Reportes. Además existe un curso duplicado `"Reposteria Basica"` (`0` temas, `profesor_id = null`, `1` inscripción) junto a `"Repostería Básica"` (`12` temas, `44` inscripciones). | Sincronizar `temas_curso` desde la pantalla de cursos o crear trigger inverso controlado; fusionar/archivar la fila duplicada `"Reposteria Basica"` (`3fe665e7-421e-45b7-be2d-d0bb8d60de38`) en `"Repostería Básica"` (`7650b3f7-0985-4be6-8a14-652b39875766`). |
| **H-06** | `coordinator_roster_dialogs.dart:56-74, 107-118`, `gestion_usuarios_page.dart:325`, `inscripciones_repository.dart:590`, `gestion_cursos_page.dart:660,826` | 🟡 **Advertencia** | (1) Los diálogos de Coordinación hacen `Navigator.of(dCtx).pop()` antes del `await` y no tienen `try-catch`, ocultando errores de red o SQL. (2) Al eliminar usuarios/inscripciones, si falla la RPC/Edge Function hacen fallback borrando solo `perfiles`, dejando cuentas huérfanas en `auth.users`. (3) Dos `TextEditingController` locales en `gestion_cursos_page.dart` no invocan `dispose()`. | Mostrar estado `loading` dentro del diálogo y cerrar solo tras completar sin error dentro de `try-catch`; eliminar el fallback parcial sobre `perfiles`; liberar los controladores de diálogo al cerrarlos. |
| **H-07** | `storage.objects` (bucket `avatars`) | 🟡 **Advertencia** | Las políticas `Authenticated users can upload avatars` y `Authenticated users can update avatars` verifican únicamente `bucket_id = 'avatars' AND auth.role() = 'authenticated'`, permitiendo que un usuario autenticado sobrescriba avatares de otros usuarios (`profiles/<otro_uid>_...`). | Acotar `INSERT`/`UPDATE` de `avatars` a `(name LIKE 'profiles/' || (SELECT auth.uid()::text) || '_%') OR public.is_super_admin()`. |
| **H-08** | Supabase Auth & Database Advisors (`get_issues`) + `profesores`/`perfiles` | 🟡 **Advertencia** | (1) `auth_leaked_password_protection` deshabilitado. (2) `verificar_pre_registro_alumno` ejecutable por `anon` devuelve `nombre_completo`, `curso` y hints enmascarados (riesgo de enumeración por cédula). (3) `49` avisos `auth_rls_initplan`, `4` `multiple_permissive_policies` y `6` llaves foráneas sin índice. (4) `10/11` filas en `profesores` tienen `perfil_id IS NULL` y `11/13` en `perfiles` tienen `user_id IS NULL`. | Activar protección contra contraseñas filtradas en Supabase Auth; agregar rate-limit o exigir cédula + correo en `verificar_pre_registro_alumno`; crear índices para las 6 FKs faltantes; envolver `auth.uid()` con `(select auth.uid())` y ejecutar backfill de `perfil_id`/`user_id`. |
| **H-09** | `student_repository.dart:2`, `bcv_rate_service.dart:3`, `error_sanitizer.dart:2`, `web/manifest.json`, `web/_headers` | 🟡 **Advertencia** | `student_repository.dart:2` mantiene `import 'dart:io';` sin uso; `bcv_rate_service.dart` y `error_sanitizer.dart` importan `dart:io` directamente (`SocketException`/`HttpException`) en código compartido con Web. `web/manifest.json` conserva colores por defecto (`#0175C2`) y `web/_headers` bloquea `camera=()`. | Eliminar `import 'dart:io';` en `student_repository.dart`; abstraer excepciones de red sin `dart:io` directo (import condicional) y actualizar colores de `web/manifest.json` a la identidad UMBRAL (`#0D0714`/`#8B5CF6`). |
| **H-10** | `AndroidManifest.xml`, `build.gradle.kts`, `android/app/google-services.json`, Edge Functions `login-guard` y `run-migration` | 🟡 **Advertencia** | (1) `AndroidManifest.xml` usa doble esquema (`com.example.umbral_immujer` y `com.example.umbralimmujer`) con `autoVerify="true"` en esquema personalizado; `targetSdk = 34`; falta `google-services.json` (FCM nativo inactivo). (2) `firebase_core` emite warning KGP en Gradle. (3) En producción existen `login-guard` (con CORS sin `https://umbral-immujer.pages.dev`) y `run-migration` (stub `403`), ausentes en `supabase/functions/` local. | Dejar `autoVerify` solo para URLs `https://` si se usan App Links; planificar actualización a `targetSdk 35`; incorporar `google-services.json` si se requiere FCM; eliminar o alinear `login-guard` y `run-migration` en Supabase. |

---

## 4. Detalle Técnico por Fase

### Fase 1: Auditoría de Archivos Flutter
- **Análisis estático y pruebas:** `flutter analyze` finalizó limpio (`No issues found!`) y los 65 tests unitarios y de widgets en 13 archivos de `test/` pasaron sin errores.
- **Dependencias (`pubspec.yaml`):** 44 paquetes tienen actualizaciones bloqueadas por constraints (`crypto 3.0.7`, `go_router 17.5.0`, `google_fonts 6.3.3`, `intl 0.19.0`, `flutter_local_notifications 18.0.1`, `firebase_core 5.1.0`, `firebase_messaging 17.0.1`, `web 1.1.1`) y override activo en `xml 7.0.1`. No se detectan conflictos bloqueantes de resolución, pero conviene evitar cambios mayores de versión antes de la presentación para preservar estabilidad.
- **Assets:** `pubspec.yaml:52-53` declara únicamente `assets/images/` y todas las imágenes referenciadas existen en disco. `assets/.env` existe localmente pero está ignorado en `.gitignore:54`, no es rastreado por Git y contiene solo `SUPABASE_URL` y `SUPABASE_ANON_KEY`.
- **Ciclo de vida y errores:** Los controladores de clase y `StreamSubscription` de las vistas principales tienen su correspondiente `dispose()` / `cancel()`. Los puntos frágiles están en `coordinator_roster_dialogs.dart` (cierre de diálogo previo al `await` sin `try-catch`) y en fallbacks silenciosos al eliminar usuarios/inscripciones (`gestion_usuarios_page.dart:325`, `inscripciones_repository.dart:590`).
- **Seguridad en cliente:** Búsqueda exhaustiva en `lib/`, `web/` y `android/` confirmó **0 coincidencias** de `SERVICE_ROLE_KEY`, tokens JWT o claves privadas.

### Fase 2: Auditoría de Base de Datos Supabase (`kkgacvhbcxgoxjpnkxmw`)
- **RLS habilitado:** Todas las `22` tablas de `public` tienen `relrowsecurity = true`. Sin embargo `public.auditar_exposicion_seguridad()` reporta `findings_count = 0` porque no audita políticas `OR is_profesor()` transversales entre cursos ni la ausencia total de políticas en buckets privados.
- **Storage Buckets:**
  - `comprobantes` (`public = false`, max 10 MB) → **0 políticas** en `storage.objects` (bloqueado).
  - `justificativos` (`public = false`, max 10 MB) → **0 políticas** en `storage.objects` (bloqueado).
  - `updates` (`public = false`, max 100 MB) → **0 políticas** en `storage.objects` (heredado).
  - `avatars` (`public = true`, max 5 MB) → `SELECT` público y `INSERT`/`UPDATE` a cualquier usuario autenticado sin validar `auth.uid()` en la ruta.
  - `app-updates` (`public = true`, max 100 MB) → `SELECT` público y escritura exclusiva `super_admin` (correcto).
- **Índices y FKs faltantes:** 6 llaves foráneas carecen de índice de cobertura (`asistencia.recorded_by`, `assistant_logs.ticket_id`, `configuraciones_impresora.user_id`, `justificativos_asistencia.reviewed_by`, `respuestas_encuesta.alumno_id`, `solicitudes_aprobacion.revisado_por`) y 49 políticas RLS re-evalúan `auth.uid()` por fila (`auth_rls_initplan`).
- **Drift de migraciones:** Varias migraciones locales (`supabase/migrations/`) tienen timestamps distintos o ausentes frente a `supabase_migrations.schema_migrations` por despliegues manuales/MCP previos.

### Fase 3: Operaciones Críticas y Flujos
- **Autenticación y Redirección:** El inicio de sesión por correo/contraseña y los enlaces de recuperación (`/recover` y `/verify`) operan correctamente (verificado en `auth_logs` con HTTP `200`/`303` tanto para `https://umbral-immujer.pages.dev/#/reset-password` como para `com.example.umbralimmujer://reset-password`). En contraste, el restablecimiento ingresando **cédula** y el registro público de **profesores/coordinadores** fallan ante RLS `anon`.
- **CRUD de Estudiantes / Solicitudes / Pagos:**
  - Crear/editar alumno desde **Coordinación** (`coordinatorAddStudent`) o aprobar solicitud docente (`aprobar_solicitud`) falla con error PostgreSQL por escribir en `alumnos.email`.
  - Subir comprobante de pago o justificativo falla por ausencia de políticas Storage en `comprobantes` y `justificativos`.
  - Borrado en `respuestas_encuesta` permite hoy a un alumno eliminar su propio registro de pago.

### Fase 4: Comprobación Multiplataforma (Android y Web)
- **Android:** `build/app/outputs/flutter-apk/app-release.apk` (`70.3 MB`) compiló y firmó sin errores. Sin `android/app/google-services.json`, las notificaciones push FCM nativas quedan deshabilitadas de forma segura (el guardado de notificaciones locales sigue activo). `targetSdk` está en `34`.
- **Web:** `build/web` compiló limpiamente con `GoRouter` hash-based (`/#/`) compatible con Cloudflare Pages (recargas de ruta no producen 404). Edge Functions activas (`sync-version`, `delete-my-account`, `manage-operadores`, `sync-bcv-rate`, `umby-assistant`) ya permiten CORS desde `https://umbral-immujer.pages.dev`, excepto la función no utilizada `login-guard`.

---

## 5. Correcciones Exactas Propuestas (Pendientes de Aprobación)

> **Importante:** Ninguna de estas correcciones se ha aplicado aún. Ejecútelas solo tras su aprobación.

### A. SQL — Restaurar políticas RLS de `storage.objects` (`comprobantes`, `justificativos` y acotar `avatars`)

```sql
-- ============================================================================
-- 1. Bucket privado: comprobantes (rutas: comprobantes/<encuesta>_<alumnoId>_<ts>.<ext>)
-- ============================================================================
DROP POLICY IF EXISTS "comprobantes_select_scoped" ON storage.objects;
DROP POLICY IF EXISTS "comprobantes_insert_scoped" ON storage.objects;
DROP POLICY IF EXISTS "comprobantes_update_scoped" ON storage.objects;
DROP POLICY IF EXISTS "comprobantes_delete_scoped" ON storage.objects;

CREATE POLICY "comprobantes_select_scoped" ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'comprobantes' AND (
    public.is_super_admin()
    OR public.is_coordinador()
    OR EXISTS (
      SELECT 1
      FROM public.alumnos a
      WHERE a.user_id = (SELECT auth.uid())
        AND storage.objects.name LIKE 'comprobantes/%_' || a.id::text || '_%'
    )
    OR EXISTS (
      SELECT 1
      FROM public.respuestas_encuesta re
      JOIN public.encuestas_participacion ep ON ep.id = re.encuesta_id
      JOIN public.cursos c ON c.id = ep.curso_id
      LEFT JOIN public.profesores p ON c.profesor_id = p.id
      WHERE re.comprobante_url = storage.objects.name
        AND (
          c.profesor_id = (SELECT auth.uid())
          OR p.user_id = (SELECT auth.uid())
          OR p.perfil_id = (SELECT auth.uid())
        )
    )
  )
);

CREATE POLICY "comprobantes_insert_scoped" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'comprobantes' AND (
    public.is_super_admin()
    OR public.is_coordinador()
    OR EXISTS (
      SELECT 1
      FROM public.alumnos a
      WHERE a.user_id = (SELECT auth.uid())
        AND storage.objects.name LIKE 'comprobantes/%_' || a.id::text || '_%'
    )
  )
);

CREATE POLICY "comprobantes_update_scoped" ON storage.objects
FOR UPDATE TO authenticated
USING (
  bucket_id = 'comprobantes' AND (
    public.is_super_admin()
    OR public.is_coordinador()
    OR EXISTS (
      SELECT 1
      FROM public.alumnos a
      WHERE a.user_id = (SELECT auth.uid())
        AND storage.objects.name LIKE 'comprobantes/%_' || a.id::text || '_%'
    )
  )
)
WITH CHECK (
  bucket_id = 'comprobantes' AND (
    public.is_super_admin()
    OR public.is_coordinador()
    OR EXISTS (
      SELECT 1
      FROM public.alumnos a
      WHERE a.user_id = (SELECT auth.uid())
        AND storage.objects.name LIKE 'comprobantes/%_' || a.id::text || '_%'
    )
  )
);

CREATE POLICY "comprobantes_delete_scoped" ON storage.objects
FOR DELETE TO authenticated
USING (
  bucket_id = 'comprobantes' AND (
    public.is_super_admin()
    OR public.is_coordinador()
  )
);

-- ============================================================================
-- 2. Bucket privado: justificativos (rutas contienen <alumnoId>)
-- ============================================================================
DROP POLICY IF EXISTS "justificativos_select_scoped" ON storage.objects;
DROP POLICY IF EXISTS "justificativos_insert_scoped" ON storage.objects;
DROP POLICY IF EXISTS "justificativos_update_scoped" ON storage.objects;
DROP POLICY IF EXISTS "justificativos_delete_scoped" ON storage.objects;

CREATE POLICY "justificativos_select_scoped" ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'justificativos' AND (
    public.is_super_admin()
    OR public.is_coordinador()
    OR EXISTS (
      SELECT 1
      FROM public.alumnos a
      WHERE a.user_id = (SELECT auth.uid())
        AND storage.objects.name LIKE '%' || a.id::text || '%'
    )
    OR EXISTS (
      SELECT 1
      FROM public.justificativos_asistencia ja
      JOIN public.cursos c ON c.id = ja.curso_id
      LEFT JOIN public.profesores p ON c.profesor_id = p.id
      WHERE ja.comprobante_url = storage.objects.name
        AND (
          c.profesor_id = (SELECT auth.uid())
          OR p.user_id = (SELECT auth.uid())
          OR p.perfil_id = (SELECT auth.uid())
        )
    )
  )
);

CREATE POLICY "justificativos_insert_scoped" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'justificativos' AND (
    public.is_super_admin()
    OR public.is_coordinador()
    OR EXISTS (
      SELECT 1
      FROM public.alumnos a
      WHERE a.user_id = (SELECT auth.uid())
        AND storage.objects.name LIKE '%' || a.id::text || '%'
    )
  )
);

CREATE POLICY "justificativos_update_scoped" ON storage.objects
FOR UPDATE TO authenticated
USING (
  bucket_id = 'justificativos' AND (
    public.is_super_admin()
    OR public.is_coordinador()
    OR EXISTS (
      SELECT 1
      FROM public.alumnos a
      WHERE a.user_id = (SELECT auth.uid())
        AND storage.objects.name LIKE '%' || a.id::text || '%'
    )
  )
);

CREATE POLICY "justificativos_delete_scoped" ON storage.objects
FOR DELETE TO authenticated
USING (
  bucket_id = 'justificativos' AND (
    public.is_super_admin()
    OR public.is_coordinador()
  )
);

-- ============================================================================
-- 3. Endurecimiento de avatars (evitar sobrescritura cruzada entre usuarios)
-- ============================================================================
DROP POLICY IF EXISTS "Authenticated users can upload avatars" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can update avatars" ON storage.objects;

CREATE POLICY "avatars_insert_own" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (
  bucket_id = 'avatars' AND (
    name LIKE 'profiles/' || (SELECT auth.uid()::text) || '_%'
    OR public.is_super_admin()
  )
);

CREATE POLICY "avatars_update_own" ON storage.objects
FOR UPDATE TO authenticated
USING (
  bucket_id = 'avatars' AND (
    name LIKE 'profiles/' || (SELECT auth.uid()::text) || '_%'
    OR public.is_super_admin()
  )
)
WITH CHECK (
  bucket_id = 'avatars' AND (
    name LIKE 'profiles/' || (SELECT auth.uid()::text) || '_%'
    OR public.is_super_admin()
  )
);
```

### B. SQL — Corregir `public.aprobar_solicitud()` (`alumnos.email` -> `alumnos.correo` + guardia de rol)

```sql
CREATE OR REPLACE FUNCTION public.aprobar_solicitud(
    p_solicitud_id uuid,
    p_revisor_id uuid,
    p_observacion text DEFAULT NULL::text
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_solicitud RECORD;
    v_alumno_id UUID;
    v_nombre TEXT;
    v_cedula TEXT;
    v_telefono TEXT;
    v_correo TEXT;
    v_tema TEXT;
    v_tema_viejo TEXT;
    v_curso_id UUID;
    v_temas_arr JSONB;
BEGIN
    IF current_user NOT IN ('postgres', 'service_role')
       AND (auth.uid() IS NULL OR (NOT public.is_coordinador() AND NOT public.is_super_admin())) THEN
        PERFORM public.registrar_alerta_seguridad(
            'RPC aprobar_solicitud()',
            'Intento no autorizado de aprobar solicitud académica.',
            jsonb_build_object('solicitud_id', p_solicitud_id, 'accion', 'BLOQUEADO'),
            auth.uid()
        );
        RAISE EXCEPTION 'Acceso denegado: solo Coordinación o Super Admin puede aprobar solicitudes.';
    END IF;

    SELECT * INTO v_solicitud
    FROM public.solicitudes_aprobacion
    WHERE id = p_solicitud_id
    FOR UPDATE;

    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'message', 'Solicitud no encontrada');
    END IF;

    IF v_solicitud.estado <> 'pendiente' THEN
        RETURN jsonb_build_object('success', false, 'message', 'La solicitud ya fue procesada anteriormente');
    END IF;

    v_curso_id := v_solicitud.curso_id;

    CASE v_solicitud.tipo_solicitud
        WHEN 'crear_alumno' THEN
            v_nombre := v_solicitud.datos_nuevos->>'nombre_completo';
            v_cedula := v_solicitud.datos_nuevos->>'cedula';
            v_telefono := v_solicitud.datos_nuevos->>'telefono';
            v_correo := NULLIF(trim(COALESCE(v_solicitud.datos_nuevos->>'correo', v_solicitud.datos_nuevos->>'email', '')), '');

            INSERT INTO public.alumnos (nombre_completo, cedula, telefono, correo, curso)
            VALUES (v_nombre, v_cedula, v_telefono, v_correo, v_solicitud.curso_nombre)
            ON CONFLICT (cedula) DO UPDATE
            SET nombre_completo = EXCLUDED.nombre_completo,
                telefono = COALESCE(EXCLUDED.telefono, public.alumnos.telefono),
                correo = COALESCE(EXCLUDED.correo, public.alumnos.correo),
                curso = COALESCE(EXCLUDED.curso, public.alumnos.curso),
                updated_at = now()
            RETURNING id INTO v_alumno_id;

            INSERT INTO public.inscripciones (curso_id, alumno_id, estado, deleted_at)
            VALUES (v_curso_id, v_alumno_id, 'activo', NULL)
            ON CONFLICT (curso_id, alumno_id) DO UPDATE
            SET estado = 'activo', deleted_at = NULL, updated_at = now();

        WHEN 'editar_alumno' THEN
            v_alumno_id := (v_solicitud.datos_nuevos->>'alumno_id')::UUID;
            v_nombre := v_solicitud.datos_nuevos->>'nombre_completo';
            v_cedula := v_solicitud.datos_nuevos->>'cedula';
            v_telefono := v_solicitud.datos_nuevos->>'telefono';
            v_correo := NULLIF(trim(COALESCE(v_solicitud.datos_nuevos->>'correo', v_solicitud.datos_nuevos->>'email', '')), '');

            UPDATE public.alumnos
            SET nombre_completo = COALESCE(v_nombre, nombre_completo),
                cedula = COALESCE(v_cedula, cedula),
                telefono = COALESCE(v_telefono, telefono),
                correo = COALESCE(v_correo, correo),
                updated_at = now()
            WHERE id = v_alumno_id;

        WHEN 'eliminar_alumno' THEN
            v_alumno_id := (v_solicitud.datos_nuevos->>'alumno_id')::UUID;

            UPDATE public.inscripciones
            SET estado = 'retirado',
                deleted_at = now()
            WHERE curso_id = v_curso_id
              AND alumno_id = v_alumno_id;

        WHEN 'crear_tema' THEN
            v_tema := v_solicitud.datos_nuevos->>'tema';
            IF v_tema IS NOT NULL AND trim(v_tema) <> '' THEN
                SELECT COALESCE(temas, '[]'::jsonb) INTO v_temas_arr
                FROM public.cursos
                WHERE id = v_curso_id;

                v_temas_arr := v_temas_arr || jsonb_build_array(v_tema);

                UPDATE public.cursos
                SET temas = v_temas_arr,
                    updated_at = now()
                WHERE id = v_curso_id;

                INSERT INTO public.temas_curso (curso_id, titulo, orden)
                VALUES (v_curso_id, v_tema, COALESCE(jsonb_array_length(v_temas_arr), 1));
            END IF;

        WHEN 'editar_tema' THEN
            v_tema_viejo := v_solicitud.datos_anteriores->>'tema';
            v_tema := v_solicitud.datos_nuevos->>'tema';

            SELECT COALESCE(temas, '[]'::jsonb) INTO v_temas_arr
            FROM public.cursos
            WHERE id = v_curso_id;

            SELECT COALESCE(jsonb_agg(
                CASE WHEN elem #>> '{}' = v_tema_viejo THEN to_jsonb(v_tema)
                     ELSE elem END
            ), '[]'::jsonb)
            INTO v_temas_arr
            FROM jsonb_array_elements(v_temas_arr) elem;

            UPDATE public.cursos
            SET temas = v_temas_arr,
                updated_at = now()
            WHERE id = v_curso_id;

            UPDATE public.temas_curso
            SET titulo = v_tema,
                updated_at = now()
            WHERE curso_id = v_curso_id
              AND titulo = v_tema_viejo;

        WHEN 'eliminar_tema' THEN
            v_tema := v_solicitud.datos_nuevos->>'tema';

            SELECT COALESCE(temas, '[]'::jsonb) INTO v_temas_arr
            FROM public.cursos
            WHERE id = v_curso_id;

            SELECT COALESCE(jsonb_agg(elem), '[]'::jsonb)
            INTO v_temas_arr
            FROM jsonb_array_elements(v_temas_arr) elem
            WHERE elem #>> '{}' <> v_tema;

            UPDATE public.cursos
            SET temas = v_temas_arr,
                updated_at = now()
            WHERE id = v_curso_id;

            DELETE FROM public.temas_curso
            WHERE curso_id = v_curso_id
              AND titulo = v_tema;
    END CASE;

    UPDATE public.solicitudes_aprobacion
    SET estado = 'aprobado',
        revisado_por = COALESCE(auth.uid(), p_revisor_id),
        fecha_revision = now(),
        observacion_revision = p_observacion,
        updated_at = now()
    WHERE id = p_solicitud_id;

    RETURN jsonb_build_object(
        'success', true,
        'message', 'Solicitud aprobada y aplicada con éxito'
    );
END;
$function$;
```

### C. SQL — Acotar RLS por curso/rol en `encuestas_participacion`, `respuestas_encuesta`, `temas_curso` y `cursos`

```sql
-- 1. encuestas_participacion
DROP POLICY IF EXISTS "encuestas_select_scoped" ON public.encuestas_participacion;
CREATE POLICY "encuestas_select_scoped" ON public.encuestas_participacion
FOR SELECT TO authenticated
USING (
  public.is_coordinador()
  OR public.is_super_admin()
  OR creada_por = (SELECT auth.uid())
  OR EXISTS (
    SELECT 1 FROM public.cursos c
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE c.id = encuestas_participacion.curso_id
      AND (c.profesor_id = (SELECT auth.uid()) OR p.user_id = (SELECT auth.uid()) OR p.perfil_id = (SELECT auth.uid()))
  )
  OR EXISTS (
    SELECT 1 FROM public.inscripciones i
    JOIN public.alumnos a ON a.id = i.alumno_id
    WHERE i.curso_id = encuestas_participacion.curso_id
      AND i.deleted_at IS NULL
      AND a.user_id = (SELECT auth.uid())
  )
);

DROP POLICY IF EXISTS "encuestas_delete_policy" ON public.encuestas_participacion;
CREATE POLICY "encuestas_delete_policy" ON public.encuestas_participacion
FOR DELETE TO authenticated
USING (
  public.is_super_admin()
  OR public.is_coordinador()
  OR creada_por = (SELECT auth.uid())
  OR EXISTS (
    SELECT 1 FROM public.cursos c
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE c.id = encuestas_participacion.curso_id
      AND (c.profesor_id = (SELECT auth.uid()) OR p.user_id = (SELECT auth.uid()) OR p.perfil_id = (SELECT auth.uid()))
  )
);

-- 2. respuestas_encuesta (acotar profesor al curso y prohibir DELETE al alumno)
DROP POLICY IF EXISTS "respuestas_select_all" ON public.respuestas_encuesta;
CREATE POLICY "respuestas_select_all" ON public.respuestas_encuesta
FOR SELECT TO authenticated
USING (
  public.is_super_admin()
  OR public.is_coordinador()
  OR EXISTS (
    SELECT 1 FROM public.encuestas_participacion ep
    JOIN public.cursos c ON c.id = ep.curso_id
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE ep.id = respuestas_encuesta.encuesta_id
      AND (
        ep.creada_por = (SELECT auth.uid())
        OR c.profesor_id = (SELECT auth.uid())
        OR p.user_id = (SELECT auth.uid())
        OR p.perfil_id = (SELECT auth.uid())
      )
  )
  OR EXISTS (
    SELECT 1 FROM public.alumnos a
    WHERE a.id = respuestas_encuesta.alumno_id
      AND a.user_id = (SELECT auth.uid())
  )
);

DROP POLICY IF EXISTS "respuestas_insert_scoped" ON public.respuestas_encuesta;
CREATE POLICY "respuestas_insert_scoped" ON public.respuestas_encuesta
FOR INSERT TO authenticated
WITH CHECK (
  public.is_super_admin()
  OR public.is_coordinador()
  OR EXISTS (
    SELECT 1 FROM public.encuestas_participacion ep
    JOIN public.cursos c ON c.id = ep.curso_id
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE ep.id = respuestas_encuesta.encuesta_id
      AND (
        ep.creada_por = (SELECT auth.uid())
        OR c.profesor_id = (SELECT auth.uid())
        OR p.user_id = (SELECT auth.uid())
        OR p.perfil_id = (SELECT auth.uid())
      )
  )
  OR EXISTS (
    SELECT 1 FROM public.alumnos a
    WHERE a.id = respuestas_encuesta.alumno_id
      AND a.user_id = (SELECT auth.uid())
  )
);

DROP POLICY IF EXISTS "respuestas_update_scoped" ON public.respuestas_encuesta;
CREATE POLICY "respuestas_update_scoped" ON public.respuestas_encuesta
FOR UPDATE TO authenticated
USING (
  public.is_super_admin()
  OR public.is_coordinador()
  OR EXISTS (
    SELECT 1 FROM public.encuestas_participacion ep
    JOIN public.cursos c ON c.id = ep.curso_id
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE ep.id = respuestas_encuesta.encuesta_id
      AND (
        ep.creada_por = (SELECT auth.uid())
        OR c.profesor_id = (SELECT auth.uid())
        OR p.user_id = (SELECT auth.uid())
        OR p.perfil_id = (SELECT auth.uid())
      )
  )
  OR EXISTS (
    SELECT 1 FROM public.alumnos a
    WHERE a.id = respuestas_encuesta.alumno_id
      AND a.user_id = (SELECT auth.uid())
  )
)
WITH CHECK (
  public.is_super_admin()
  OR public.is_coordinador()
  OR EXISTS (
    SELECT 1 FROM public.encuestas_participacion ep
    JOIN public.cursos c ON c.id = ep.curso_id
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE ep.id = respuestas_encuesta.encuesta_id
      AND (
        ep.creada_por = (SELECT auth.uid())
        OR c.profesor_id = (SELECT auth.uid())
        OR p.user_id = (SELECT auth.uid())
        OR p.perfil_id = (SELECT auth.uid())
      )
  )
  OR EXISTS (
    SELECT 1 FROM public.alumnos a
    WHERE a.id = respuestas_encuesta.alumno_id
      AND a.user_id = (SELECT auth.uid())
  )
);

DROP POLICY IF EXISTS "respuestas_delete_policy" ON public.respuestas_encuesta;
CREATE POLICY "respuestas_delete_policy" ON public.respuestas_encuesta
FOR DELETE TO authenticated
USING (
  public.is_super_admin()
  OR public.is_coordinador()
  OR EXISTS (
    SELECT 1 FROM public.encuestas_participacion ep
    JOIN public.cursos c ON c.id = ep.curso_id
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE ep.id = respuestas_encuesta.encuesta_id
      AND (
        ep.creada_por = (SELECT auth.uid())
        OR c.profesor_id = (SELECT auth.uid())
        OR p.user_id = (SELECT auth.uid())
        OR p.perfil_id = (SELECT auth.uid())
      )
  )
);

-- 3. temas_curso y cursos
DROP POLICY IF EXISTS "temas_curso_insert_admin" ON public.temas_curso;
CREATE POLICY "temas_curso_insert_admin" ON public.temas_curso
FOR INSERT TO authenticated
WITH CHECK (
  public.is_super_admin()
  OR public.is_coordinador()
  OR EXISTS (
    SELECT 1 FROM public.cursos c
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE c.id = temas_curso.curso_id
      AND (c.profesor_id = (SELECT auth.uid()) OR p.user_id = (SELECT auth.uid()) OR p.perfil_id = (SELECT auth.uid()))
  )
);

DROP POLICY IF EXISTS "temas_curso_update_admin" ON public.temas_curso;
CREATE POLICY "temas_curso_update_admin" ON public.temas_curso
FOR UPDATE TO authenticated
USING (
  public.is_super_admin()
  OR public.is_coordinador()
  OR EXISTS (
    SELECT 1 FROM public.cursos c
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE c.id = temas_curso.curso_id
      AND (c.profesor_id = (SELECT auth.uid()) OR p.user_id = (SELECT auth.uid()) OR p.perfil_id = (SELECT auth.uid()))
  )
)
WITH CHECK (
  public.is_super_admin()
  OR public.is_coordinador()
  OR EXISTS (
    SELECT 1 FROM public.cursos c
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE c.id = temas_curso.curso_id
      AND (c.profesor_id = (SELECT auth.uid()) OR p.user_id = (SELECT auth.uid()) OR p.perfil_id = (SELECT auth.uid()))
  )
);

DROP POLICY IF EXISTS "cursos_update_admin_prof" ON public.cursos;
CREATE POLICY "cursos_update_admin_prof" ON public.cursos
FOR UPDATE TO authenticated
USING (
  public.is_coordinador()
  OR profesor_id = (SELECT auth.uid())
  OR EXISTS (
    SELECT 1 FROM public.profesores p
    WHERE p.id = cursos.profesor_id
      AND (p.user_id = (SELECT auth.uid()) OR p.perfil_id = (SELECT auth.uid()))
  )
)
WITH CHECK (
  public.is_coordinador()
  OR profesor_id = (SELECT auth.uid())
  OR EXISTS (
    SELECT 1 FROM public.profesores p
    WHERE p.id = cursos.profesor_id
      AND (p.user_id = (SELECT auth.uid()) OR p.perfil_id = (SELECT auth.uid()))
  )
);
```

### D. Dart — Correcciones exactas en cliente Flutter

1. **`lib/features/coordinator/data/coordinator_repository.dart:430-436`** (reemplazar clave `'email'` por `'correo'`):
```dart
    final studentRes = await _supabase.from('alumnos').upsert({
      'nombre_completo': nombre.trim(),
      'cedula': cleanCedula,
      'telefono': telefono?.trim(),
      'correo': email?.trim(),
      'curso': courseName,
    }, onConflict: 'cedula').select('id').single();
```

2. **`lib/features/coordinator/presentation/widgets/coordinator_roster_dialogs.dart:56-74`** (evitar `pop()` previo al `await`, capturar error y mostrar `SnackBar`/estado de carga; aplicar el mismo patrón en `showCoordinatorAddTemaDialog` líneas 107-118):
```dart
        ElevatedButton(
          onPressed: () async {
            if (nombreCtrl.text.trim().isEmpty ||
                cedulaCtrl.text.trim().isEmpty) {
              return;
            }
            try {
              await repository.coordinatorAddStudent(
                courseId: course.id,
                courseName: course.nombre,
                nombre: nombreCtrl.text.trim(),
                cedula: cedulaCtrl.text.trim(),
                telefono: tlfCtrl.text.trim(),
                email: emailCtrl.text.trim(),
              );
              if (dCtx.mounted) Navigator.of(dCtx).pop();
              onSuccess();
            } catch (e) {
              if (dCtx.mounted) {
                ScaffoldMessenger.of(dCtx).showSnackBar(
                  SnackBar(content: Text('No se pudo guardar: $e')),
                );
              }
            }
          },
          child: const Text('Guardar'),
        ),
```

3. **`lib/src/features/auth/data/auth_repository.dart:812-817`**: eliminar `'email'` del `.select(...)` y reemplazar el acceso directo de `anon` sobre `alumnos`/`perfiles` por una RPC `SECURITY DEFINER` mínima o validación directa por correo electrónico.

4. **`lib/features/student/data/student_repository.dart:2`**: eliminar la importación sin uso `import 'dart:io';`.

---

## 6. Plan de Acción Inmediato (Priorizado Pre-Presentación)

1. **[Bloqueante #1 — 5 min] Restaurar políticas Storage (`H-01`) y activar protección de contraseñas filtradas (`H-08`)**:
   - Aplicar el bloque **5.A** en Supabase SQL Editor para rehabilitar la subida/visualización de `comprobantes` y `justificativos` y asegurar `avatars`.
2. **[Bloqueante #2 — 5 min] Corregir `alumnos.email` -> `correo` (`H-02`)**:
   - Aplicar el bloque **5.B** en Supabase para corregir `public.aprobar_solicitud()`.
   - Editar `lib/features/coordinator/data/coordinator_repository.dart:434`, `coordinator_roster_dialogs.dart:56-118` y `auth_repository.dart:814`.
3. **[Bloqueante #3 — 5 min] Endurecer políticas RLS transversales (`H-03`)**:
   - Aplicar el bloque **5.C** en Supabase para evitar borrados de pagos por alumnas y accesos/borrados cruzados entre docentes.
4. **[Recomendado antes de demo — 15 min] Limpieza de datos y Auth (`H-04`, `H-05`)**:
   - Verificar/fusionar la fila duplicada `"Reposteria Basica"` (`3fe665e7-421e-45b7-be2d-d0bb8d60de38`) hacia `"Repostería Básica"`.
   - Confirmar en `ForgotPasswordDialog` que durante la presentación el restablecimiento se pruebe usando el **correo electrónico** registrado (funcional en Web y Android).
   - Eliminar el `import 'dart:io';` sobrante en `student_repository.dart:2`.
5. **[Verificación Post-Cambios — 5 min]**:
   - Ejecutar `flutter analyze`, `flutter test` y probar en vivo una subida de comprobante, una aprobación de solicitud en Coordinación y un login/cierre de sesión antes de compilar la versión final.
6. **[Post-Presentación / Backlog Técnico]**:
   - Añadir índices a las 6 llaves foráneas faltantes, optimizar las 49 políticas `auth_rls_initplan`, eliminar `login-guard` y `run-migration` huérfanas, actualizar `web/manifest.json` y planificar `targetSdk 35` + `firebase_core` compatible con Built-in Kotlin.
