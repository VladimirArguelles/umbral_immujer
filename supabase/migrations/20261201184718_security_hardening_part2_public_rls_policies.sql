-- Complete restrictive RLS, Storage, and signup identity rules.

-- Require an enrolled learner to verify the email already registered on the roster.
CREATE OR REPLACE FUNCTION public.guard_student_signup_identity()
RETURNS TRIGGER
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_role TEXT := lower(COALESCE(
    NEW.raw_user_meta_data ->> 'rol',
    NEW.raw_user_meta_data ->> 'role',
    'alumno'
  ));
  v_cedula TEXT := regexp_replace(
    COALESCE(NEW.raw_user_meta_data ->> 'cedula', ''),
    '[^0-9a-zA-Z]',
    '',
    'g'
  );
  v_alumno_id UUID;
BEGIN
  IF v_role NOT IN ('alumno', 'student') THEN
    RETURN NEW;
  END IF;

  IF v_cedula = '' OR NEW.email IS NULL THEN
    RAISE EXCEPTION 'No fue posible verificar la identidad del alumno.';
  END IF;

  SELECT a.id
  INTO v_alumno_id
  FROM public.alumnos a
  WHERE regexp_replace(COALESCE(a.cedula, ''), '[^0-9a-zA-Z]', '', 'g') = v_cedula
    AND lower(trim(COALESCE(a.correo, ''))) = lower(trim(NEW.email))
  ORDER BY a.created_at DESC
  LIMIT 1;

  IF v_alumno_id IS NULL OR NOT EXISTS (
    SELECT 1
    FROM public.inscripciones i
    WHERE i.alumno_id = v_alumno_id
      AND i.deleted_at IS NULL
  ) THEN
    RAISE EXCEPTION 'No fue posible verificar la identidad y elegibilidad del alumno.';
  END IF;

  RETURN NEW;
END;
$function$;

REVOKE ALL ON FUNCTION public.guard_student_signup_identity()
  FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS tr_guard_student_signup_identity ON auth.users;
CREATE TRIGGER tr_guard_student_signup_identity
BEFORE INSERT ON auth.users
FOR EACH ROW
EXECUTE FUNCTION public.guard_student_signup_identity();

-- Remove permissive policies for the affected commands regardless of legacy names.
ALTER TABLE public.inscripciones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.asistencia ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profesores ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.encuestas_participacion ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.respuestas_encuesta ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.notificaciones ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.assistant_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.system_exceptions ENABLE ROW LEVEL SECURITY;

DO $$
DECLARE
  v_policy RECORD;
BEGIN
  FOR v_policy IN
    SELECT schemaname, tablename, policyname
    FROM pg_policies
    WHERE schemaname = 'public'
      AND (
        (tablename IN ('inscripciones', 'asistencia', 'profesores',
                       'encuestas_participacion', 'respuestas_encuesta')
          AND cmd IN ('SELECT', 'INSERT', 'UPDATE'))
        OR (tablename IN ('notificaciones', 'assistant_logs',
                          'system_exceptions') AND cmd = 'INSERT')
      )
  LOOP
    EXECUTE format(
      'DROP POLICY %I ON %I.%I',
      v_policy.policyname,
      v_policy.schemaname,
      v_policy.tablename
    );
  END LOOP;
END $$;

CREATE POLICY inscripciones_select_scoped
ON public.inscripciones
FOR SELECT TO authenticated
USING (
  public.is_coordinador()
  OR public.is_super_admin()
  OR public.is_profesor()
  OR public.is_operador_inscripcion_activo()
  OR EXISTS (
    SELECT 1
    FROM public.alumnos a
    WHERE a.id = inscripciones.alumno_id
      AND a.user_id = auth.uid()
  )
);

CREATE POLICY asistencia_select_scoped
ON public.asistencia
FOR SELECT TO authenticated
USING (
  public.is_coordinador()
  OR public.is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.alumnos a
    WHERE a.id = asistencia.alumno_id
      AND a.user_id = auth.uid()
  )
  OR EXISTS (
    SELECT 1
    FROM public.cursos c
    LEFT JOIN public.profesores p ON p.id = c.profesor_id
    WHERE c.id = asistencia.curso_id
      AND (c.profesor_id = auth.uid() OR p.user_id = auth.uid())
  )
);

CREATE POLICY asistencia_insert_assigned_staff
ON public.asistencia
FOR INSERT TO authenticated
WITH CHECK (
  public.is_coordinador()
  OR public.is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.cursos c
    LEFT JOIN public.profesores p ON p.id = c.profesor_id
    WHERE c.id = asistencia.curso_id
      AND (c.profesor_id = auth.uid() OR p.user_id = auth.uid())
  )
);

CREATE POLICY asistencia_update_assigned_staff
ON public.asistencia
FOR UPDATE TO authenticated
USING (
  public.is_coordinador()
  OR public.is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.cursos c
    LEFT JOIN public.profesores p ON p.id = c.profesor_id
    WHERE c.id = asistencia.curso_id
      AND (c.profesor_id = auth.uid() OR p.user_id = auth.uid())
  )
)
WITH CHECK (
  public.is_coordinador()
  OR public.is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.cursos c
    LEFT JOIN public.profesores p ON p.id = c.profesor_id
    WHERE c.id = asistencia.curso_id
      AND (c.profesor_id = auth.uid() OR p.user_id = auth.uid())
  )
);

CREATE POLICY profesores_insert_admin
ON public.profesores
FOR INSERT TO authenticated
WITH CHECK (public.is_coordinador() OR public.is_super_admin());

CREATE POLICY profesores_update_admin
ON public.profesores
FOR UPDATE TO authenticated
USING (public.is_coordinador() OR public.is_super_admin())
WITH CHECK (public.is_coordinador() OR public.is_super_admin());

CREATE POLICY encuestas_select_scoped
ON public.encuestas_participacion
FOR SELECT TO authenticated
USING (
  public.is_coordinador()
  OR public.is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.cursos c
    LEFT JOIN public.profesores p ON p.id = c.profesor_id
    WHERE c.id = encuestas_participacion.curso_id
      AND (c.profesor_id = auth.uid() OR p.user_id = auth.uid())
  )
  OR EXISTS (
    SELECT 1
    FROM public.inscripciones i
    JOIN public.alumnos a ON a.id = i.alumno_id
    WHERE i.curso_id = encuestas_participacion.curso_id
      AND i.deleted_at IS NULL
      AND a.user_id = auth.uid()
  )
);

CREATE POLICY encuestas_insert_assigned_staff
ON public.encuestas_participacion
FOR INSERT TO authenticated
WITH CHECK (
  public.is_coordinador()
  OR public.is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.cursos c
    LEFT JOIN public.profesores p ON p.id = c.profesor_id
    WHERE c.id = encuestas_participacion.curso_id
      AND (c.profesor_id = auth.uid() OR p.user_id = auth.uid())
  )
);

CREATE POLICY encuestas_update_assigned_staff
ON public.encuestas_participacion
FOR UPDATE TO authenticated
USING (
  public.is_coordinador()
  OR public.is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.cursos c
    LEFT JOIN public.profesores p ON p.id = c.profesor_id
    WHERE c.id = encuestas_participacion.curso_id
      AND (c.profesor_id = auth.uid() OR p.user_id = auth.uid())
  )
)
WITH CHECK (
  public.is_coordinador()
  OR public.is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.cursos c
    LEFT JOIN public.profesores p ON p.id = c.profesor_id
    WHERE c.id = encuestas_participacion.curso_id
      AND (c.profesor_id = auth.uid() OR p.user_id = auth.uid())
  )
);

CREATE POLICY respuestas_select_scoped
ON public.respuestas_encuesta
FOR SELECT TO authenticated
USING (
  public.is_coordinador()
  OR public.is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.alumnos a
    WHERE a.id = respuestas_encuesta.alumno_id
      AND a.user_id = auth.uid()
  )
  OR EXISTS (
    SELECT 1
    FROM public.encuestas_participacion e
    JOIN public.cursos c ON c.id = e.curso_id
    LEFT JOIN public.profesores p ON p.id = c.profesor_id
    WHERE e.id = respuestas_encuesta.encuesta_id
      AND (c.profesor_id = auth.uid() OR p.user_id = auth.uid())
  )
);

CREATE POLICY respuestas_insert_owner
ON public.respuestas_encuesta
FOR INSERT TO authenticated
WITH CHECK (
  EXISTS (
    SELECT 1
    FROM public.alumnos a
    WHERE a.id = respuestas_encuesta.alumno_id
      AND a.user_id = auth.uid()
  )
);

CREATE POLICY respuestas_update_owner_or_admin
ON public.respuestas_encuesta
FOR UPDATE TO authenticated
USING (
  public.is_coordinador()
  OR public.is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.alumnos a
    WHERE a.id = respuestas_encuesta.alumno_id
      AND a.user_id = auth.uid()
  )
)
WITH CHECK (
  public.is_coordinador()
  OR public.is_super_admin()
  OR EXISTS (
    SELECT 1
    FROM public.alumnos a
    WHERE a.id = respuestas_encuesta.alumno_id
      AND a.user_id = auth.uid()
  )
);

CREATE POLICY notificaciones_insert_own
ON public.notificaciones
FOR INSERT TO authenticated
WITH CHECK (usuario_origen_id = auth.uid());

CREATE POLICY assistant_logs_insert_own
ON public.assistant_logs
FOR INSERT TO authenticated
WITH CHECK (user_id = auth.uid());

CREATE OR REPLACE FUNCTION public.registrar_excepcion_sistema(
  p_error_message TEXT,
  p_severity VARCHAR DEFAULT 'error',
  p_module VARCHAR DEFAULT 'general',
  p_stack_trace TEXT DEFAULT NULL,
  p_metadata JSONB DEFAULT '{}'::JSONB
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_new_id UUID;
BEGIN
  IF auth.uid() IS NULL AND auth.role() IS DISTINCT FROM 'service_role' THEN
    RAISE EXCEPTION 'Se requiere una sesión autenticada para registrar excepciones.';
  END IF;
  IF p_severity NOT IN ('error', 'warning', 'critical') THEN
    RAISE EXCEPTION 'Severidad inválida';
  END IF;
  IF p_error_message IS NULL OR length(p_error_message) NOT BETWEEN 1 AND 4000 THEN
    RAISE EXCEPTION 'Detalle de error inválido';
  END IF;
  IF p_module IS NULL OR length(p_module) NOT BETWEEN 1 AND 100 THEN
    RAISE EXCEPTION 'Módulo inválido';
  END IF;
  IF p_stack_trace IS NOT NULL AND length(p_stack_trace) > 12000 THEN
    RAISE EXCEPTION 'Detalle técnico demasiado largo';
  END IF;
  IF p_metadata IS NULL OR jsonb_typeof(p_metadata) <> 'object' THEN
    RAISE EXCEPTION 'Metadatos inválidos';
  END IF;
  IF length(p_metadata::TEXT) > 8000 THEN
    RAISE EXCEPTION 'Metadatos demasiado extensos';
  END IF;

  INSERT INTO public.system_exceptions (
    severity, module, error_message, stack_trace, user_id, metadata
  )
  VALUES (
    p_severity, p_module, p_error_message, p_stack_trace, auth.uid(), p_metadata
  )
  RETURNING id INTO v_new_id;

  RETURN v_new_id;
END;
$function$;

REVOKE ALL ON FUNCTION public.registrar_excepcion_sistema(
  TEXT, VARCHAR, VARCHAR, TEXT, JSONB
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.registrar_excepcion_sistema(
  TEXT, VARCHAR, VARCHAR, TEXT, JSONB
) TO authenticated, service_role;

CREATE POLICY system_exceptions_insert_own
ON public.system_exceptions
FOR INSERT TO authenticated
WITH CHECK (user_id = auth.uid());

UPDATE storage.buckets
SET public = FALSE
WHERE id IN ('comprobantes', 'justificativos', 'updates');

DO $$
DECLARE
  v_policy RECORD;
BEGIN
  FOR v_policy IN
    SELECT policyname
    FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
      AND (
        (
          COALESCE(qual, '') || ' ' || COALESCE(with_check, '')
        ) ~* '(comprobantes|justificativos)'
        OR policyname IN (
          'Public Access comprobantes',
          'Public Access justificativos',
          'updates_anon_insert',
          'updates_anon_update',
          'updates_public_select',
          'comprobantes_select_authorized',
          'justificativos_select_authorized'
        )
      )
      AND NOT (
        cmd = 'SELECT'
        AND (COALESCE(qual, '') || ' ' || COALESCE(with_check, '')) ILIKE '%app-updates%'
      )
  LOOP
    EXECUTE format('DROP POLICY %I ON storage.objects', v_policy.policyname);
  END LOOP;
END $$;

CREATE POLICY comprobantes_select_authorized
ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'comprobantes'
  AND (
    public.is_coordinador()
    OR public.is_profesor()
    OR public.is_super_admin()
    OR EXISTS (
      SELECT 1 FROM public.alumnos a
      WHERE a.user_id = auth.uid()
        AND position('_' || a.id::TEXT || '_' IN name) > 0
    )
  )
);

CREATE POLICY justificativos_select_authorized
ON storage.objects
FOR SELECT TO authenticated
USING (
  bucket_id = 'justificativos'
  AND (
    public.is_coordinador()
    OR public.is_profesor()
    OR public.is_super_admin()
    OR EXISTS (
      SELECT 1 FROM public.alumnos a
      WHERE a.user_id = auth.uid()
        AND position('_' || a.id::TEXT || '_' IN name) > 0
    )
  )
);

-- Make the security audit include every public table and every Storage object policy.
CREATE OR REPLACE FUNCTION public.auditar_exposicion_seguridad()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, storage, pg_temp
AS $function$
DECLARE
  v_rec RECORD;
  v_findings JSONB := '[]'::JSONB;
  v_policy_inventory JSONB := '[]'::JSONB;
  v_count INTEGER := 0;
  v_open BOOLEAN;
  v_expected_public_catalogs TEXT[] := ARRAY['cursos', 'temas_curso', 'tasa_cambiaria'];
BEGIN
  IF NOT public.is_super_admin()
     AND auth.role() IS DISTINCT FROM 'service_role'
     AND session_user NOT IN ('postgres', 'supabase_admin') THEN
    RAISE EXCEPTION 'Acceso denegado';
  END IF;

  FOR v_rec IN
    SELECT c.relname AS table_name
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind IN ('r', 'p')
      AND c.relrowsecurity = FALSE
    ORDER BY c.relname
  LOOP
    v_count := v_count + 1;
    v_findings := v_findings || jsonb_build_array(jsonb_build_object(
      'tipo', 'RLS_DESACTIVADO',
      'objetivo', 'public.' || v_rec.table_name
    ));
  END LOOP;

  FOR v_rec IN
    SELECT tablename, policyname, cmd, roles, qual, with_check
    FROM pg_policies
    WHERE schemaname = 'public'
    ORDER BY tablename, policyname
  LOOP
    v_open :=
      lower(regexp_replace(COALESCE(v_rec.qual, ''), '\s+', '', 'g')) IN ('true', '(true)')
      OR lower(regexp_replace(COALESCE(v_rec.with_check, ''), '\s+', '', 'g')) IN ('true', '(true)');

    v_policy_inventory := v_policy_inventory || jsonb_build_array(jsonb_build_object(
      'schema', 'public',
      'table', v_rec.tablename,
      'policy', v_rec.policyname,
      'command', v_rec.cmd,
      'roles', v_rec.roles,
      'open', v_open
    ));

    IF v_open AND NOT (
      v_rec.tablename = ANY(v_expected_public_catalogs)
      AND v_rec.cmd = 'SELECT'
    ) THEN
      v_count := v_count + 1;
      v_findings := v_findings || jsonb_build_array(jsonb_build_object(
        'tipo', 'POLITICA_PUBLICA_ABIERTA',
        'objetivo', 'public.' || v_rec.tablename,
        'politica', v_rec.policyname,
        'comando', v_rec.cmd,
        'roles', v_rec.roles
      ));
    END IF;
  END LOOP;

  FOR v_rec IN
    SELECT policyname, cmd, roles, qual, with_check
    FROM pg_policies
    WHERE schemaname = 'storage'
      AND tablename = 'objects'
    ORDER BY policyname
  LOOP
    v_open :=
      lower(regexp_replace(COALESCE(v_rec.qual, ''), '\s+', '', 'g')) IN ('true', '(true)')
      OR lower(regexp_replace(COALESCE(v_rec.with_check, ''), '\s+', '', 'g')) IN ('true', '(true)');

    v_policy_inventory := v_policy_inventory || jsonb_build_array(jsonb_build_object(
      'schema', 'storage',
      'table', 'objects',
      'policy', v_rec.policyname,
      'command', v_rec.cmd,
      'roles', v_rec.roles,
      'open', v_open,
      'using', v_rec.qual,
      'with_check', v_rec.with_check
    ));

    IF (
      'public' = ANY(v_rec.roles)
      OR 'anon' = ANY(v_rec.roles)
      OR v_open
    ) AND NOT (
      v_rec.cmd = 'SELECT'
      AND (
        COALESCE(v_rec.qual, '') ILIKE '%app-updates%'
        OR COALESCE(v_rec.qual, '') ILIKE '%avatars%'
      )
      AND NOT v_open
    ) THEN
      v_count := v_count + 1;
      v_findings := v_findings || jsonb_build_array(jsonb_build_object(
        'tipo', 'POLITICA_STORAGE_ABIERTA',
        'objetivo', 'storage.objects/' || v_rec.policyname,
        'comando', v_rec.cmd,
        'roles', v_rec.roles
      ));
    END IF;
  END LOOP;

  RETURN jsonb_build_object(
    'status', CASE WHEN v_count = 0 THEN 'secure' ELSE 'vulnerabilities_detected' END,
    'findings_count', v_count,
    'findings', v_findings,
    'policy_inventory', v_policy_inventory,
    'audited_at', now()
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.auditar_exposicion_seguridad() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.auditar_exposicion_seguridad()
  TO authenticated, service_role;
