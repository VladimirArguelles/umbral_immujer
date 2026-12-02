-- =============================================================================
-- Vault cron secret, minimización de PII en verificar_pre_registro_alumno,
-- auditoría ampliada y REVOKEs RPC. Auth aplica su rate limit nativo por IP.
-- =============================================================================

DELETE FROM public.configuracion_general
WHERE clave = 'limite_intentos_login';

-- Configure the Edge Function secret CRON_SECRET with this Vault value before
-- enabling the schedule; the function rejects calls when the values differ.
DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM vault.secrets WHERE name = 'bcv_cron_secret'
  ) THEN
    PERFORM vault.create_secret(
      replace(gen_random_uuid()::text || gen_random_uuid()::text, '-', ''),
      'bcv_cron_secret',
      'Token secreto exclusivo para invocar Edge Function sync-bcv-rate desde pg_cron'
    );
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.verify_internal_cron_token(
  p_secret_name TEXT,
  p_token TEXT
)
RETURNS BOOLEAN
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, vault, pg_temp
AS $function$
DECLARE
  v_expected TEXT;
BEGIN
  IF p_secret_name IS NULL OR trim(p_secret_name) = '' THEN
    RETURN FALSE;
  END IF;
  IF p_token IS NULL OR trim(p_token) = '' THEN
    RETURN FALSE;
  END IF;

  SELECT decrypted_secret
  INTO v_expected
  FROM vault.decrypted_secrets
  WHERE name = trim(p_secret_name)
  LIMIT 1;

  IF v_expected IS NULL OR trim(v_expected) = '' THEN
    RETURN FALSE;
  END IF;

  RETURN trim(p_token) = trim(v_expected);
END;
$function$;

REVOKE ALL ON FUNCTION public.verify_internal_cron_token(TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.verify_internal_cron_token(TEXT, TEXT) TO service_role;

DO $$
BEGIN
  IF EXISTS (SELECT 1 FROM pg_extension WHERE extname = 'pg_cron') THEN
    BEGIN
      PERFORM cron.unschedule('sync-bcv-rate-4x-daily');
    EXCEPTION WHEN OTHERS THEN NULL;
    END;

    PERFORM cron.schedule(
      'sync-bcv-rate-4x-daily',
      '0 12,15,18,21 * * *',
      $cron$
      SELECT net.http_post(
        url := 'https://kkgacvhbcxgoxjpnkxmw.supabase.co/functions/v1/sync-bcv-rate',
        headers := jsonb_build_object(
          'Content-Type', 'application/json',
          'x-cron-secret', COALESCE(
            (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'bcv_cron_secret' LIMIT 1),
            ''
          )
        ),
        body := '{}'::jsonb
      );
      $cron$
    );
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.verificar_pre_registro_alumno(
  p_cedula TEXT DEFAULT NULL,
  p_correo TEXT DEFAULT NULL
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_clean_cedula TEXT;
  v_numeric_cedula TEXT;
  v_input_email TEXT;
  v_alumno RECORD;
  v_perfil_existente RECORD;
  v_tiene_inscripcion BOOLEAN := FALSE;
  v_masked_email TEXT := NULL;
  v_masked_phone TEXT := NULL;
BEGIN
  v_clean_cedula := regexp_replace(trim(COALESCE(p_cedula, '')), '[^0-9a-zA-Z]', '', 'g');
  v_numeric_cedula := regexp_replace(trim(COALESCE(p_cedula, '')), '[^0-9]', '', 'g');
  v_input_email := lower(trim(COALESCE(p_correo, '')));

  IF v_clean_cedula = '' AND v_input_email = '' THEN
    RETURN jsonb_build_object(
      'valido', FALSE,
      'motivo', 'Debes ingresar una cédula o correo válido'
    );
  END IF;

  IF v_clean_cedula <> '' AND length(v_clean_cedula) < 5 THEN
    RETURN jsonb_build_object(
      'valido', FALSE,
      'motivo', 'Documento demasiado corto para verificar en el padrón.'
    );
  END IF;

  SELECT id, cedula, telefono, correo, user_id
  INTO v_alumno
  FROM public.alumnos
  WHERE (v_numeric_cedula <> '' AND regexp_replace(cedula, '\D', '', 'g') = v_numeric_cedula)
     OR (v_clean_cedula <> '' AND regexp_replace(cedula, '[^0-9a-zA-Z]', '', 'g') = v_clean_cedula)
  ORDER BY created_at DESC
  LIMIT 1;

  IF v_alumno.id IS NULL THEN
    RETURN jsonb_build_object(
      'valido', FALSE,
      'motivo', 'La cédula ingresada no se encuentra registrada en el padrón de alumnas. Contacte a Coordinación.'
    );
  END IF;

  IF v_input_email = ''
     OR lower(trim(COALESCE(v_alumno.correo, ''))) <> v_input_email THEN
    RETURN jsonb_build_object(
      'valido', FALSE,
      'codigo', 'VERIFICATION_REQUIRED',
      'motivo', 'La cédula y el correo no coinciden con el padrón. Verifica los datos o contacta a Coordinación.'
    );
  END IF;

  IF v_alumno.user_id IS NOT NULL THEN
    SELECT id, correo, rol INTO v_perfil_existente
    FROM public.perfiles
    WHERE id = v_alumno.user_id OR user_id = v_alumno.user_id
    LIMIT 1;

    IF v_perfil_existente.id IS NOT NULL THEN
      RETURN jsonb_build_object(
        'valido', FALSE,
        'codigo', 'YA_REGISTRADO',
        'motivo', 'Esta participante ya cuenta con un usuario activo en el sistema. Inicie sesión directamente.'
      );
    END IF;
  END IF;

  SELECT EXISTS (
    SELECT 1 FROM public.inscripciones
    WHERE alumno_id = v_alumno.id AND deleted_at IS NULL
  ) INTO v_tiene_inscripcion;

  IF NOT v_tiene_inscripcion THEN
    RETURN jsonb_build_object(
      'valido', FALSE,
      'codigo', 'NOT_ENROLLED',
      'motivo', 'El registro no cuenta con una inscripción activa. Contacta a Coordinación.'
    );
  END IF;

  IF v_alumno.correo IS NOT NULL AND position('@' IN v_alumno.correo) > 1 THEN
    v_masked_email := left(split_part(v_alumno.correo, '@', 1), 2)
      || '***@'
      || split_part(v_alumno.correo, '@', 2);
  END IF;

  IF v_alumno.telefono IS NOT NULL AND length(trim(v_alumno.telefono)) >= 4 THEN
    v_masked_phone := '***' || right(regexp_replace(v_alumno.telefono, '\D', '', 'g'), 4);
  END IF;

  RETURN jsonb_build_object(
    'valido', TRUE,
    'codigo', 'ELIGIBLE',
    'correo_hint', v_masked_email,
    'telefono_hint', v_masked_phone,
    'tiene_inscripcion', TRUE
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.verificar_pre_registro_alumno(TEXT, TEXT)
  FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.verificar_pre_registro_alumno(TEXT, TEXT)
  TO anon, authenticated;

CREATE OR REPLACE FUNCTION public.auditar_exposicion_seguridad()
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $function$
DECLARE
  v_rec RECORD;
  v_findings JSONB := '[]'::jsonb;
  v_count INTEGER := 0;
  v_public_readonly_catalogs TEXT[] := ARRAY[
    'cursos',
    'temas_curso',
    'tasa_cambiaria'
  ];
  v_exposed_cols TEXT;
BEGIN
  IF NOT public.is_super_admin()
     AND auth.role() IS DISTINCT FROM 'service_role'
     AND session_user NOT IN ('postgres', 'supabase_admin') THEN
    PERFORM public.registrar_alerta_seguridad(
      'RPC auditar_exposicion_seguridad()',
      'Intento no autorizado de ejecutar la auditoría de exposición de seguridad.',
      jsonb_build_object('accion', 'BLOQUEADO'),
      auth.uid()
    );
    RAISE EXCEPTION 'Acceso denegado: Solo Super Admin puede ejecutar la auditoría de seguridad.';
  END IF;

  FOR v_rec IN
    SELECT c.relname AS table_name
    FROM pg_class c
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relkind = 'r'
      AND c.relrowsecurity = false
    ORDER BY c.relname
  LOOP
    v_count := v_count + 1;
    v_findings := v_findings || jsonb_build_array(jsonb_build_object(
      'tipo', 'RLS_DESACTIVADO',
      'objetivo', 'public.' || v_rec.table_name,
      'detalle', 'La tabla no tiene Row Level Security habilitado.'
    ));
  END LOOP;

  FOR v_rec IN
    SELECT
      p.tablename,
      p.policyname,
      p.cmd,
      p.roles
    FROM pg_policies p
    WHERE p.schemaname = 'public'
      AND NOT ('service_role' = ANY(p.roles) AND array_length(p.roles, 1) = 1)
      AND NOT (p.tablename = ANY(v_public_readonly_catalogs) AND p.cmd = 'SELECT')
      AND NOT (p.tablename = 'soporte_conocimiento' AND p.cmd = 'SELECT' AND 'authenticated' = ANY(p.roles) AND NOT ('anon' = ANY(p.roles)) AND NOT ('public' = ANY(p.roles)))
      AND (
        lower(regexp_replace(COALESCE(p.qual, ''), '\s+', '', 'g')) IN ('true', '(true)')
        OR lower(regexp_replace(COALESCE(p.with_check, ''), '\s+', '', 'g')) IN ('true', '(true)')
      )
    ORDER BY p.tablename, p.policyname
  LOOP
    SELECT string_agg(column_name, ', ' ORDER BY ordinal_position)
    INTO v_exposed_cols
    FROM information_schema.columns
    WHERE table_schema = 'public'
      AND table_name = v_rec.tablename;

    v_count := v_count + 1;
    v_findings := v_findings || jsonb_build_array(jsonb_build_object(
      'tipo', 'POLITICA_ABIERTA',
      'objetivo', 'public.' || v_rec.tablename,
      'politica', v_rec.policyname,
      'comando', v_rec.cmd,
      'roles', v_rec.roles,
      'columnas_expuestas', COALESCE(v_exposed_cols, 'todas')
    ));
  END LOOP;

  FOR v_rec IN
    SELECT id
    FROM storage.buckets
    WHERE id NOT IN ('app-updates', 'avatars')
      AND public = true
  LOOP
    v_count := v_count + 1;
    v_findings := v_findings || jsonb_build_array(jsonb_build_object(
      'tipo', 'BUCKET_PRIVADO_PUBLICO',
      'objetivo', 'storage.buckets/' || v_rec.id,
      'detalle', 'Bucket privado configurado con public = true.'
    ));
  END LOOP;

  FOR v_rec IN
    SELECT p.policyname, p.cmd, p.roles, COALESCE(p.qual, p.with_check) AS expr
    FROM pg_policies p
    WHERE p.schemaname = 'storage'
      AND p.tablename = 'objects'
      AND ('public' = ANY(p.roles) OR 'anon' = ANY(p.roles))
      AND (
        COALESCE(p.qual, '') ~* '(comprobantes|justificativos|updates)'
        OR COALESCE(p.with_check, '') ~* '(comprobantes|justificativos|updates)'
      )
      AND COALESCE(p.qual, '') NOT ILIKE '%app-updates%'
      AND COALESCE(p.with_check, '') NOT ILIKE '%app-updates%'
    ORDER BY p.policyname
  LOOP
    v_count := v_count + 1;
    v_findings := v_findings || jsonb_build_array(jsonb_build_object(
      'tipo', 'STORAGE_POLICY_ABIERTA',
      'objetivo', 'storage.objects/' || v_rec.policyname,
      'comando', v_rec.cmd,
      'roles', v_rec.roles
    ));
  END LOOP;

  RETURN jsonb_build_object(
    'status', CASE WHEN v_count = 0 THEN 'secure' ELSE 'vulnerabilities_detected' END,
    'findings_count', v_count,
    'findings', v_findings,
    'audited_at', now()
  );
END;
$function$;

REVOKE ALL ON FUNCTION public.auditar_exposicion_seguridad() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.auditar_exposicion_seguridad() TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.es_personal_autorizado() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.es_personal_autorizado() TO authenticated, service_role;

REVOKE ALL ON FUNCTION public.registrar_alerta_seguridad(TEXT, TEXT, JSONB, UUID) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.registrar_alerta_seguridad(TEXT, TEXT, JSONB, UUID) TO service_role;

REVOKE ALL ON FUNCTION public.fn_proteger_respuestas_encuesta() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.fn_validar_cupo_inscripcion() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.actualizar_config_tasa_bcv() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.tr_alumnos_auto_inscribir() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.tr_fn_prevent_unauthorized_role_change() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.tr_fn_recalcular_encuesta() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.validate_inscripcion_cupo() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.fn_capture_initial_privacy_consent() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.auto_confirm_user_trigger() FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;
