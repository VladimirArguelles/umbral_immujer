-- Endurecimiento de controles de autorización en funciones RPC SECURITY DEFINER
-- y protección transaccional en dictamen de solicitudes académicas.

CREATE OR REPLACE FUNCTION public.sync_inscripciones_batch(payload jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
  v_item jsonb;
  v_alumno_id uuid;
  v_curso_id uuid;
  v_alumnos_count int := 0;
  v_insc_count int := 0;
  v_asist_count int := 0;
  v_temas_count int := 0;
BEGIN
  IF current_user NOT IN ('postgres', 'service_role')
     AND (auth.uid() IS NULL OR NOT public.is_super_admin()) THEN
    PERFORM public.registrar_alerta_seguridad(
      'RPC sync_inscripciones_batch()',
      'Intento no autorizado de ejecutar sincronización masiva en lote.',
      jsonb_build_object('accion', 'BLOQUEADO'),
      auth.uid()
    );
    RAISE EXCEPTION 'Acceso denegado: solo Super Admin o servicio interno puede ejecutar sincronización en lote.';
  END IF;

  FOR v_item IN SELECT * FROM jsonb_array_elements(payload->'cursos_meta')
  LOOP
    UPDATE public.cursos
    SET
      profesor_id = COALESCE((v_item->>'profesor_id')::uuid, profesor_id),
      horario = COALESCE(v_item->>'horario', horario),
      temas = COALESCE(v_item->'temas', temas),
      updated_at = now()
    WHERE id = (v_item->>'id')::uuid;
  END LOOP;

  FOR v_item IN SELECT * FROM jsonb_array_elements(payload->'temas_curso')
  LOOP
    IF NOT EXISTS (
      SELECT 1 FROM public.temas_curso
      WHERE curso_id = (v_item->>'curso_id')::uuid AND orden = (v_item->>'orden')::int
    ) THEN
      INSERT INTO public.temas_curso (curso_id, orden, modulo, titulo, descripcion)
      VALUES (
        (v_item->>'curso_id')::uuid,
        (v_item->>'orden')::int,
        v_item->>'modulo',
        v_item->>'titulo',
        v_item->>'descripcion'
      );
      v_temas_count := v_temas_count + 1;
    END IF;
  END LOOP;

  FOR v_item IN SELECT * FROM jsonb_array_elements(payload->'alumnos')
  LOOP
    INSERT INTO public.alumnos (nombre_completo, cedula, correo, telefono, curso, updated_at)
    VALUES (
      v_item->>'nombre_completo',
      v_item->>'cedula',
      v_item->>'correo',
      v_item->>'telefono',
      v_item->>'curso',
      now()
    )
    ON CONFLICT (cedula) DO UPDATE SET
      nombre_completo = EXCLUDED.nombre_completo,
      correo = EXCLUDED.correo,
      telefono = EXCLUDED.telefono,
      curso = COALESCE(EXCLUDED.curso, public.alumnos.curso),
      updated_at = now();

    v_alumnos_count := v_alumnos_count + 1;
  END LOOP;

  FOR v_item IN SELECT * FROM jsonb_array_elements(payload->'inscripciones')
  LOOP
    SELECT id INTO v_alumno_id FROM public.alumnos WHERE cedula = v_item->>'cedula' LIMIT 1;
    v_curso_id := (v_item->>'curso_id')::uuid;

    IF v_alumno_id IS NOT NULL AND v_curso_id IS NOT NULL THEN
      INSERT INTO public.inscripciones (curso_id, alumno_id, estado, updated_at)
      VALUES (v_curso_id, v_alumno_id, COALESCE(v_item->>'estado', 'activo'), now())
      ON CONFLICT (curso_id, alumno_id) DO UPDATE SET
        estado = EXCLUDED.estado,
        updated_at = now();
      v_insc_count := v_insc_count + 1;
    END IF;
  END LOOP;

  FOR v_item IN SELECT * FROM jsonb_array_elements(payload->'asistencias')
  LOOP
    SELECT id INTO v_alumno_id FROM public.alumnos WHERE cedula = v_item->>'cedula' LIMIT 1;
    v_curso_id := (v_item->>'curso_id')::uuid;

    IF v_alumno_id IS NOT NULL AND v_curso_id IS NOT NULL THEN
      INSERT INTO public.asistencia (curso_id, alumno_id, fecha, estado, updated_at)
      VALUES (
        v_curso_id,
        v_alumno_id,
        (v_item->>'fecha')::date,
        COALESCE(v_item->>'estado', 'Presente'),
        now()
      )
      ON CONFLICT (curso_id, alumno_id, fecha) DO UPDATE SET
        estado = EXCLUDED.estado,
        updated_at = now();
      v_asist_count := v_asist_count + 1;
    END IF;
  END LOOP;

  RETURN jsonb_build_object(
    'alumnos_synced', v_alumnos_count,
    'inscripciones_synced', v_insc_count,
    'asistencias_synced', v_asist_count,
    'temas_synced', v_temas_count
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.sync_inscripciones_batch(jsonb) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.sync_inscripciones_batch(jsonb) TO service_role;


CREATE OR REPLACE FUNCTION public.inscribir_alumno_por_cedula(p_cedula text, p_nombre_curso text)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_alumno_id uuid;
    v_curso_id uuid;
    v_inscripcion_id uuid;
BEGIN
    IF current_user NOT IN ('postgres', 'service_role')
       AND NOT public.can_manage_inscripciones() THEN
        PERFORM public.registrar_alerta_seguridad(
            'RPC inscribir_alumno_por_cedula()',
            'Intento no autorizado de inscribir alumnos por cédula.',
            jsonb_build_object('accion', 'BLOQUEADO'),
            auth.uid()
        );
        RAISE EXCEPTION 'Acceso denegado: no tienes permisos activos para inscribir alumnos.';
    END IF;

    SELECT id INTO v_alumno_id
    FROM public.alumnos
    WHERE regexp_replace(cedula, '\D', '', 'g') = regexp_replace(p_cedula, '\D', '', 'g')
    LIMIT 1;

    IF v_alumno_id IS NULL THEN
        RETURN NULL;
    END IF;

    SELECT id INTO v_curso_id
    FROM public.cursos
    WHERE nombre ILIKE '%' || p_nombre_curso || '%'
       OR p_nombre_curso ILIKE '%' || nombre || '%'
    LIMIT 1;

    IF v_curso_id IS NULL THEN
        INSERT INTO public.cursos (nombre, estado, created_at, updated_at)
        VALUES (p_nombre_curso, 'activo', NOW(), NOW())
        RETURNING id INTO v_curso_id;
    END IF;

    INSERT INTO public.inscripciones (curso_id, alumno_id, estado, created_at, updated_at)
    VALUES (v_curso_id, v_alumno_id, 'activo', NOW(), NOW())
    ON CONFLICT (curso_id, alumno_id) DO UPDATE
    SET updated_at = NOW(),
        estado = 'activo'
    RETURNING id INTO v_inscripcion_id;

    RETURN v_inscripcion_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.inscribir_alumno_por_cedula(text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.inscribir_alumno_por_cedula(text, text) TO authenticated, service_role;


-- Trigger transaccional para garantizar que aprobar_solicitud() y rechazar_solicitud()
-- solo puedan completarse por Coordinación, Super Admin o servicio interno,
-- revirtiendo toda la transacción si el llamador no tiene rol autorizado.
CREATE OR REPLACE FUNCTION public.tr_fn_enforce_solicitud_reviewer()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF TG_OP = 'UPDATE'
       AND NEW.estado IS DISTINCT FROM OLD.estado
       AND NEW.estado IN ('aprobado', 'rechazado') THEN
        IF COALESCE(auth.role(), '') IN ('anon', 'authenticated')
           AND (auth.uid() IS NULL OR (NOT public.is_coordinador() AND NOT public.is_super_admin())) THEN
            RAISE EXCEPTION 'Acceso denegado: solo Coordinación o Super Admin puede dictaminar solicitudes.';
        END IF;
        IF auth.uid() IS NOT NULL THEN
            NEW.revisado_por := auth.uid();
        END IF;
    END IF;
    RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.tr_fn_enforce_solicitud_reviewer() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE TRIGGER tr_solicitudes_aprobacion_enforce_reviewer
    BEFORE UPDATE ON public.solicitudes_aprobacion
    FOR EACH ROW
    EXECUTE FUNCTION public.tr_fn_enforce_solicitud_reviewer();

REVOKE ALL ON FUNCTION public.aprobar_solicitud(uuid, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.aprobar_solicitud(uuid, uuid, text) TO authenticated, service_role;


CREATE OR REPLACE FUNCTION public.rechazar_solicitud(p_solicitud_id uuid, p_revisor_id uuid, p_observacion text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF current_user NOT IN ('postgres', 'service_role')
       AND (auth.uid() IS NULL OR (NOT public.is_coordinador() AND NOT public.is_super_admin())) THEN
        PERFORM public.registrar_alerta_seguridad(
            'RPC rechazar_solicitud()',
            'Intento no autorizado de rechazar solicitud académica.',
            jsonb_build_object('solicitud_id', p_solicitud_id, 'accion', 'BLOQUEADO'),
            auth.uid()
        );
        RAISE EXCEPTION 'Acceso denegado: solo Coordinación o Super Admin puede rechazar solicitudes.';
    END IF;

    UPDATE public.solicitudes_aprobacion
    SET estado = 'rechazado',
        revisado_por = COALESCE(auth.uid(), p_revisor_id),
        fecha_revision = now(),
        observacion_revision = p_observacion,
        updated_at = now()
    WHERE id = p_solicitud_id
      AND estado = 'pendiente';

    IF NOT FOUND THEN
        RETURN jsonb_build_object('success', false, 'message', 'Solicitud no encontrada o ya procesada');
    END IF;

    RETURN jsonb_build_object('success', true, 'message', 'Solicitud rechazada correctamente');
END;
$function$;

REVOKE ALL ON FUNCTION public.rechazar_solicitud(uuid, uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.rechazar_solicitud(uuid, uuid, text) TO authenticated, service_role;


CREATE OR REPLACE FUNCTION public.notificar_cambio_perfil(p_usuario_id uuid, p_nombre text, p_correo text, p_telefono text, p_rol text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_titulo TEXT;
    v_mensaje TEXT;
BEGIN
    IF current_user NOT IN ('postgres', 'service_role')
       AND (auth.uid() IS NULL OR (auth.uid() IS DISTINCT FROM p_usuario_id AND NOT public.is_super_admin())) THEN
        PERFORM public.registrar_alerta_seguridad(
            'RPC notificar_cambio_perfil()',
            'Intento de emitir notificación de cambio de perfil para otro usuario.',
            jsonb_build_object('objetivo_id', p_usuario_id, 'accion', 'BLOQUEADO'),
            auth.uid()
        );
        RAISE EXCEPTION 'Acceso denegado: no puedes notificar cambios de perfil ajenos.';
    END IF;

    v_titulo := 'Perfil Actualizado: ' || p_nombre;
    v_mensaje := 'El usuario ' || p_nombre || ' (' || p_rol || ') ha actualizado sus datos personales. Correo: ' || COALESCE(p_correo, 'N/A') || ', Teléfono: ' || COALESCE(p_telefono, 'N/A') || '.';

    INSERT INTO public.notificaciones (usuario_origen_id, rol_destino, titulo, mensaje, tipo, datos)
    VALUES (p_usuario_id, 'coordinador', v_titulo, v_mensaje, 'perfil_actualizado', jsonb_build_object(
        'usuario_id', p_usuario_id,
        'nombre', p_nombre,
        'correo', p_correo,
        'telefono', p_telefono,
        'rol', p_rol
    ));

    INSERT INTO public.notificaciones (usuario_origen_id, rol_destino, titulo, mensaje, tipo, datos)
    VALUES (p_usuario_id, 'profesor', v_titulo, v_mensaje, 'perfil_actualizado', jsonb_build_object(
        'usuario_id', p_usuario_id,
        'nombre', p_nombre,
        'correo', p_correo,
        'telefono', p_telefono,
        'rol', p_rol
    ));

    INSERT INTO public.notificaciones (usuario_origen_id, rol_destino, titulo, mensaje, tipo, datos)
    VALUES (p_usuario_id, 'super_admin', v_titulo, v_mensaje, 'perfil_actualizado', jsonb_build_object(
        'usuario_id', p_usuario_id,
        'nombre', p_nombre,
        'correo', p_correo,
        'telefono', p_telefono,
        'rol', p_rol
    ));
END;
$function$;

REVOKE ALL ON FUNCTION public.notificar_cambio_perfil(uuid, text, text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.notificar_cambio_perfil(uuid, text, text, text, text) TO authenticated, service_role;


CREATE OR REPLACE FUNCTION public.recalcular_monto_encuesta(p_encuesta_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
DECLARE
    v_total INT;
    v_costo_usd NUMERIC(12, 2);
    v_tasa_bcv NUMERIC(12, 4);
    v_monto_ind_bs NUMERIC(12, 2);
BEGIN
    IF pg_trigger_depth() > 2 THEN
        RETURN;
    END IF;

    IF pg_trigger_depth() = 0 AND current_user NOT IN ('postgres', 'service_role') THEN
        IF auth.uid() IS NULL OR (
            NOT public.is_super_admin()
            AND NOT public.is_coordinador()
            AND NOT public.is_profesor()
            AND NOT EXISTS (
                SELECT 1
                FROM public.encuestas_participacion ep
                JOIN public.inscripciones i ON i.curso_id = ep.curso_id
                JOIN public.alumnos a ON a.id = i.alumno_id
                WHERE ep.id = p_encuesta_id
                  AND a.user_id = auth.uid()
            )
        ) THEN
            RAISE EXCEPTION 'Acceso denegado para recalcular monto de encuesta.';
        END IF;
    END IF;

    SELECT COUNT(*) INTO v_total
    FROM public.respuestas_encuesta
    WHERE encuesta_id = p_encuesta_id AND asistira = true;

    SELECT costo_total_insumos, tasa_bcv_usada INTO v_costo_usd, v_tasa_bcv
    FROM public.encuestas_participacion
    WHERE id = p_encuesta_id;

    IF v_tasa_bcv IS NULL OR v_tasa_bcv <= 0 THEN
        SELECT tasa_bcv INTO v_tasa_bcv
        FROM public.tasa_cambiaria
        ORDER BY fecha DESC
        LIMIT 1;

        IF v_tasa_bcv IS NULL OR v_tasa_bcv <= 0 THEN
            SELECT (valor::text)::numeric INTO v_tasa_bcv
            FROM public.configuracion_general
            WHERE clave = 'tasa_cambio_oficial';
        END IF;

        IF v_tasa_bcv IS NULL OR v_tasa_bcv <= 0 THEN
            v_tasa_bcv := 1.0000;
        END IF;
    END IF;

    IF v_total > 0 AND v_costo_usd IS NOT NULL THEN
        v_monto_ind_bs := ROUND(((v_costo_usd / v_total) * v_tasa_bcv), 2);
    ELSE
        v_monto_ind_bs := 0.00;
    END IF;

    UPDATE public.encuestas_participacion
    SET total_confirmados = v_total,
        monto_individual_calculado = v_monto_ind_bs,
        tasa_bcv_usada = v_tasa_bcv,
        updated_at = NOW()
    WHERE id = p_encuesta_id
      AND (
          total_confirmados IS DISTINCT FROM v_total OR
          monto_individual_calculado IS DISTINCT FROM v_monto_ind_bs OR
          tasa_bcv_usada IS DISTINCT FROM v_tasa_bcv
      );

    UPDATE public.respuestas_encuesta
    SET monto_asignado = CASE WHEN asistira THEN v_monto_ind_bs ELSE 0.00 END,
        updated_at = NOW()
    WHERE encuesta_id = p_encuesta_id
      AND monto_asignado IS DISTINCT FROM (CASE WHEN asistira THEN v_monto_ind_bs ELSE 0.00 END);
END;
$function$;

REVOKE ALL ON FUNCTION public.recalcular_monto_encuesta(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.recalcular_monto_encuesta(uuid) TO authenticated, service_role;


CREATE OR REPLACE FUNCTION public.obtener_operadores_inscripcion()
 RETURNS TABLE(user_id uuid, email text, nombre_completo text, cedula text, telefono text, acceso_activo boolean, created_at timestamp with time zone, last_sign_in_at timestamp with time zone)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
BEGIN
    IF current_user NOT IN ('postgres', 'service_role')
       AND (auth.uid() IS NULL OR NOT public.is_super_admin()) THEN
        RAISE EXCEPTION 'Acceso denegado: solo Super Admin puede consultar operadores temporales.';
    END IF;

    RETURN QUERY
    SELECT
        p.id AS user_id,
        COALESCE(u.email::TEXT, p.correo, p.email, '')::TEXT AS email,
        COALESCE(p.nombre_completo, 'Operador Temporal')::TEXT AS nombre_completo,
        p.cedula::TEXT,
        p.telefono::TEXT,
        COALESCE(p.acceso_activo, true) AS acceso_activo,
        COALESCE(u.created_at, p.created_at) AS created_at,
        u.last_sign_in_at
    FROM public.perfiles p
    LEFT JOIN auth.users u ON u.id = p.id OR u.id = p.user_id
    WHERE p.rol = 'operador_inscripcion'
    ORDER BY COALESCE(u.created_at, p.created_at) DESC;
END;
$function$;

REVOKE ALL ON FUNCTION public.obtener_operadores_inscripcion() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.obtener_operadores_inscripcion() TO authenticated, service_role;


CREATE OR REPLACE FUNCTION public.obtener_usuarios_registrados()
 RETURNS TABLE(user_id uuid, email text, nombre_completo text, cedula text, telefono text, rol text, created_at timestamp with time zone, last_sign_in_at timestamp with time zone, email_confirmed_at timestamp with time zone, avatar_url text)
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
BEGIN
    IF current_user NOT IN ('postgres', 'service_role')
       AND (auth.uid() IS NULL OR NOT public.is_super_admin()) THEN
        RAISE EXCEPTION 'Acceso denegado: solo Super Admin puede consultar usuarios registrados';
    END IF;

    RETURN QUERY
    SELECT
        u.id AS user_id,
        u.email::TEXT,
        COALESCE(p.nombre_completo, u.raw_user_meta_data->>'nombre_completo', 'Usuario')::TEXT,
        COALESCE(p.cedula, u.raw_user_meta_data->>'cedula')::TEXT,
        COALESCE(p.telefono, u.raw_user_meta_data->>'telefono')::TEXT,
        COALESCE(p.rol, u.raw_user_meta_data->>'rol', u.raw_user_meta_data->>'role', 'alumno')::TEXT,
        u.created_at,
        u.last_sign_in_at,
        u.email_confirmed_at,
        p.avatar_url::TEXT
    FROM auth.users u
    LEFT JOIN public.perfiles p ON u.id = p.id OR u.id = p.user_id
    ORDER BY u.created_at DESC;
END;
$function$;

REVOKE ALL ON FUNCTION public.obtener_usuarios_registrados() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.obtener_usuarios_registrados() TO authenticated, service_role;


CREATE OR REPLACE FUNCTION public.admin_set_inscripciones_activas(p_activas boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
BEGIN
    IF current_user NOT IN ('postgres', 'service_role')
       AND (auth.uid() IS NULL OR NOT public.is_super_admin()) THEN
        RAISE EXCEPTION 'Acceso denegado: solo Super Admin puede controlar el periodo de inscripciones.';
    END IF;

    INSERT INTO public.configuracion_general (clave, valor, descripcion, actualizado_en)
    VALUES (
        'inscripciones_activas',
        to_jsonb(p_activas),
        'Habilita o deshabilita el periodo de inscripciones y el acceso temporal de operadores de inscripción',
        now()
    )
    ON CONFLICT (clave) DO UPDATE
    SET valor = to_jsonb(p_activas),
        actualizado_en = now(),
        updated_at = now();

    RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_set_inscripciones_activas(boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_set_inscripciones_activas(boolean) TO authenticated, service_role;


CREATE OR REPLACE FUNCTION public.admin_toggle_operador_acceso(p_user_id uuid, p_activo boolean)
 RETURNS boolean
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
BEGIN
    IF current_user NOT IN ('postgres', 'service_role')
       AND (auth.uid() IS NULL OR NOT public.is_super_admin()) THEN
        RAISE EXCEPTION 'Acceso denegado: solo Super Admin puede modificar accesos temporales.';
    END IF;

    UPDATE public.perfiles
    SET acceso_activo = p_activo,
        updated_at = now()
    WHERE (id = p_user_id OR user_id = p_user_id)
      AND rol = 'operador_inscripcion';

    UPDATE auth.users
    SET banned_until = CASE WHEN p_activo THEN NULL ELSE '2099-12-31T23:59:59Z'::timestamptz END,
        updated_at = now()
    WHERE id = p_user_id;

    RETURN true;
END;
$function$;

REVOKE ALL ON FUNCTION public.admin_toggle_operador_acceso(uuid, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_toggle_operador_acceso(uuid, boolean) TO authenticated, service_role;


CREATE OR REPLACE FUNCTION public.registrar_ticket_soporte(p_modulo text, p_titulo text, p_descripcion text, p_diagnostico_ia text DEFAULT NULL::text, p_telemetria jsonb DEFAULT '{}'::jsonb, p_severidad text DEFAULT 'media'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
DECLARE
    v_user_id UUID := auth.uid();
    v_nombre TEXT := 'Usuario';
    v_rol TEXT := 'alumno';
    v_ticket_id UUID;
    v_result JSONB;
BEGIN
    IF v_user_id IS NULL AND current_user NOT IN ('postgres', 'service_role') THEN
        RAISE EXCEPTION 'Autenticación requerida para registrar ticket de soporte.';
    END IF;

    IF v_user_id IS NOT NULL THEN
        SELECT nombre_completo, rol::text INTO v_nombre, v_rol
        FROM public.perfiles
        WHERE id = v_user_id;
    END IF;

    INSERT INTO public.tickets_soporte (
        user_id,
        user_nombre,
        user_rol,
        modulo,
        titulo,
        descripcion,
        diagnostico_ia,
        telemetria,
        severidad,
        estado
    ) VALUES (
        v_user_id,
        COALESCE(v_nombre, 'Usuario'),
        COALESCE(v_rol, 'alumno'),
        p_modulo,
        p_titulo,
        p_descripcion,
        p_diagnostico_ia,
        COALESCE(p_telemetria, '{}'::jsonb),
        COALESCE(p_severidad, 'media'),
        'abierto'
    )
    RETURNING id INTO v_ticket_id;

    SELECT jsonb_build_object(
        'success', true,
        'ticket_id', v_ticket_id,
        'modulo', p_modulo,
        'estado', 'abierto',
        'mensaje', 'Ticket de soporte registrado satisfactoriamente.'
    ) INTO v_result;

    RETURN v_result;
END;
$function$;

REVOKE ALL ON FUNCTION public.registrar_ticket_soporte(text, text, text, text, jsonb, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_ticket_soporte(text, text, text, text, jsonb, text) TO authenticated, service_role;
