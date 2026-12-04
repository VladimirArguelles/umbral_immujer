-- ============================================================================
-- Migración: Correcciones Pre-Presentación de Seguridad RLS, Storage y Esquema
-- Fecha: 2026-12-03
-- Contenido:
--   1. Restaurar políticas RLS en storage.objects para buckets privados
--      'comprobantes' y 'justificativos', y acotar escritura en 'avatars'.
--   2. Corregir public.aprobar_solicitud() para usar public.alumnos.correo
--      (en lugar de la columna inexistente email) y exigir guardia de rol.
--   3. Endurecer políticas RLS en encuestas_participacion, respuestas_encuesta,
--      temas_curso y cursos (aislamiento por curso, sin DELETE de pagos por alumno).
--   4. Añadir índices de cobertura para las 6 llaves foráneas sin indexar.
-- ============================================================================

-- ----------------------------------------------------------------------------
-- 1. STORAGE.OBJECTS: comprobantes, justificativos y avatars
-- ----------------------------------------------------------------------------
DROP POLICY IF EXISTS "Public Access comprobantes" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can upload comprobantes" ON storage.objects;
DROP POLICY IF EXISTS "comprobantes_select_authorized" ON storage.objects;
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
      WHERE (
        re.comprobante_url = storage.objects.name
        OR position('/' || storage.objects.name IN COALESCE(re.comprobante_url, '')) > 0
      )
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

DROP POLICY IF EXISTS "Public Access justificativos" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can upload justificativos" ON storage.objects;
DROP POLICY IF EXISTS "justificativos_select_authorized" ON storage.objects;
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
        AND storage.objects.name LIKE 'justificativos/%_' || a.id::text || '_%'
    )
    OR EXISTS (
      SELECT 1
      FROM public.justificativos_asistencia ja
      JOIN public.cursos c ON c.id = ja.curso_id
      LEFT JOIN public.profesores p ON c.profesor_id = p.id
      WHERE (
        ja.comprobante_url = storage.objects.name
        OR position('/' || storage.objects.name IN COALESCE(ja.comprobante_url, '')) > 0
      )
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
        AND storage.objects.name LIKE 'justificativos/%_' || a.id::text || '_%'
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
        AND storage.objects.name LIKE 'justificativos/%_' || a.id::text || '_%'
    )
  )
)
WITH CHECK (
  bucket_id = 'justificativos' AND (
    public.is_super_admin()
    OR public.is_coordinador()
    OR EXISTS (
      SELECT 1
      FROM public.alumnos a
      WHERE a.user_id = (SELECT auth.uid())
        AND storage.objects.name LIKE 'justificativos/%_' || a.id::text || '_%'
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

DROP POLICY IF EXISTS "Authenticated users can upload avatars" ON storage.objects;
DROP POLICY IF EXISTS "Authenticated users can update avatars" ON storage.objects;
DROP POLICY IF EXISTS "avatars_insert_own" ON storage.objects;
DROP POLICY IF EXISTS "avatars_update_own" ON storage.objects;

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

-- ----------------------------------------------------------------------------
-- 2. RPC aprobar_solicitud(): email -> correo + guardia de rol
-- ----------------------------------------------------------------------------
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

-- ----------------------------------------------------------------------------
-- 3. RLS ESTRICTO POR CURSO Y ROL
-- ----------------------------------------------------------------------------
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
      AND (
        c.profesor_id = (SELECT auth.uid())
        OR p.user_id = (SELECT auth.uid())
        OR p.perfil_id = (SELECT auth.uid())
      )
  )
  OR EXISTS (
    SELECT 1 FROM public.inscripciones i
    JOIN public.alumnos a ON a.id = i.alumno_id
    WHERE i.curso_id = encuestas_participacion.curso_id
      AND i.deleted_at IS NULL
      AND a.user_id = (SELECT auth.uid())
  )
);

DROP POLICY IF EXISTS "encuestas_insert_prof_scoped" ON public.encuestas_participacion;
CREATE POLICY "encuestas_insert_prof_scoped" ON public.encuestas_participacion
FOR INSERT TO authenticated
WITH CHECK (
  public.is_coordinador()
  OR public.is_super_admin()
  OR (
    (creada_por IS NULL OR creada_por = (SELECT auth.uid()))
    AND EXISTS (
      SELECT 1 FROM public.cursos c
      LEFT JOIN public.profesores p ON c.profesor_id = p.id
      WHERE c.id = encuestas_participacion.curso_id
        AND (
          c.profesor_id = (SELECT auth.uid())
          OR p.user_id = (SELECT auth.uid())
          OR p.perfil_id = (SELECT auth.uid())
        )
    )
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
      AND (
        c.profesor_id = (SELECT auth.uid())
        OR p.user_id = (SELECT auth.uid())
        OR p.perfil_id = (SELECT auth.uid())
      )
  )
);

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
  OR (
    EXISTS (
      SELECT 1 FROM public.alumnos a
      WHERE a.id = respuestas_encuesta.alumno_id
        AND a.user_id = (SELECT auth.uid())
    )
    AND EXISTS (
      SELECT 1 FROM public.encuestas_participacion ep
      JOIN public.inscripciones i ON i.curso_id = ep.curso_id
      WHERE ep.id = respuestas_encuesta.encuesta_id
        AND i.alumno_id = respuestas_encuesta.alumno_id
        AND i.deleted_at IS NULL
    )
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
      AND (
        c.profesor_id = (SELECT auth.uid())
        OR p.user_id = (SELECT auth.uid())
        OR p.perfil_id = (SELECT auth.uid())
      )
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
      AND (
        c.profesor_id = (SELECT auth.uid())
        OR p.user_id = (SELECT auth.uid())
        OR p.perfil_id = (SELECT auth.uid())
      )
  )
)
WITH CHECK (
  public.is_super_admin()
  OR public.is_coordinador()
  OR EXISTS (
    SELECT 1 FROM public.cursos c
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE c.id = temas_curso.curso_id
      AND (
        c.profesor_id = (SELECT auth.uid())
        OR p.user_id = (SELECT auth.uid())
        OR p.perfil_id = (SELECT auth.uid())
      )
  )
);

DROP POLICY IF EXISTS "temas_curso_delete_admin" ON public.temas_curso;
CREATE POLICY "temas_curso_delete_admin" ON public.temas_curso
FOR DELETE TO authenticated
USING (
  public.is_super_admin()
  OR public.is_coordinador()
  OR EXISTS (
    SELECT 1 FROM public.cursos c
    LEFT JOIN public.profesores p ON c.profesor_id = p.id
    WHERE c.id = temas_curso.curso_id
      AND (
        c.profesor_id = (SELECT auth.uid())
        OR p.user_id = (SELECT auth.uid())
        OR p.perfil_id = (SELECT auth.uid())
      )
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

-- ----------------------------------------------------------------------------
-- 4. ÍNDICES PARA LLAVES FORÁNEAS SIN COBERTURA
-- ----------------------------------------------------------------------------
CREATE INDEX IF NOT EXISTS idx_asistencia_recorded_by
  ON public.asistencia (recorded_by);

CREATE INDEX IF NOT EXISTS idx_assistant_logs_ticket_id
  ON public.assistant_logs (ticket_id);

CREATE INDEX IF NOT EXISTS idx_configuraciones_impresora_user_id
  ON public.configuraciones_impresora (user_id);

CREATE INDEX IF NOT EXISTS idx_justificativos_asistencia_reviewed_by
  ON public.justificativos_asistencia (reviewed_by);

CREATE INDEX IF NOT EXISTS idx_respuestas_encuesta_alumno_id
  ON public.respuestas_encuesta (alumno_id);

CREATE INDEX IF NOT EXISTS idx_solicitudes_aprobacion_revisado_por
  ON public.solicitudes_aprobacion (revisado_por);
