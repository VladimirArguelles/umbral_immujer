-- ==============================================================================
-- Migración: Cumplimiento de Privacidad y Consentimiento IA
-- Archivo: 20261201140000_privacy_consent_schema_and_rpc.sql
-- ==============================================================================

ALTER TABLE public.perfiles
  ADD COLUMN IF NOT EXISTS privacy_policy_version TEXT,
  ADD COLUMN IF NOT EXISTS privacy_accepted_at TIMESTAMPTZ,
  ADD COLUMN IF NOT EXISTS ai_consent_accepted_at TIMESTAMPTZ;

CREATE TABLE IF NOT EXISTS public.consentimientos_usuario (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  policy_version TEXT NOT NULL,
  accepted_privacy BOOLEAN NOT NULL DEFAULT true,
  accepted_ai_disclosure BOOLEAN NOT NULL DEFAULT false,
  source TEXT NOT NULL DEFAULT 'app'
    CHECK (source IN ('register', 'app', 'modal', 'profile')),
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_consentimientos_usuario_user_id
  ON public.consentimientos_usuario(user_id);

CREATE INDEX IF NOT EXISTS idx_consentimientos_usuario_created_at
  ON public.consentimientos_usuario(created_at DESC);

CREATE OR REPLACE TRIGGER tr_consentimientos_usuario_updated_at
  BEFORE UPDATE ON public.consentimientos_usuario
  FOR EACH ROW
  EXECUTE FUNCTION public.update_updated_at_column();

ALTER TABLE public.consentimientos_usuario ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'consentimientos_usuario' AND policyname = 'consentimientos_select_own'
  ) THEN
    CREATE POLICY "consentimientos_select_own"
      ON public.consentimientos_usuario
      FOR SELECT
      TO authenticated
      USING (auth.uid() = user_id OR public.is_super_admin());
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'consentimientos_usuario' AND policyname = 'consentimientos_insert_own'
  ) THEN
    CREATE POLICY "consentimientos_insert_own"
      ON public.consentimientos_usuario
      FOR INSERT
      TO authenticated
      WITH CHECK (auth.uid() = user_id);
  END IF;

  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'consentimientos_usuario' AND policyname = 'consentimientos_delete_own'
  ) THEN
    CREATE POLICY "consentimientos_delete_own"
      ON public.consentimientos_usuario
      FOR DELETE
      TO authenticated
      USING (auth.uid() = user_id OR public.is_super_admin());
  END IF;
END $$;

CREATE OR REPLACE FUNCTION public.fn_capture_initial_privacy_consent()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, auth, pg_temp
AS $$
DECLARE
  v_meta JSONB;
  v_version TEXT;
  v_accepted_at TIMESTAMPTZ;
  v_ai_accepted_at TIMESTAMPTZ;
BEGIN
  IF NEW.user_id IS NULL THEN
    RETURN NEW;
  END IF;

  IF NEW.privacy_policy_version IS NULL THEN
    SELECT raw_user_meta_data INTO v_meta
    FROM auth.users
    WHERE id = NEW.user_id;

    v_version := NULLIF(trim(COALESCE(v_meta->>'privacy_policy_version', '')), '');
    IF v_version IS NOT NULL AND length(v_version) <= 32 THEN
      NEW.privacy_policy_version := v_version;
      v_accepted_at := COALESCE(
        NULLIF(v_meta->>'privacy_accepted_at', '')::timestamptz,
        now()
      );
      NEW.privacy_accepted_at := v_accepted_at;

      IF NULLIF(v_meta->>'ai_consent_accepted_at', '') IS NOT NULL THEN
        v_ai_accepted_at := (v_meta->>'ai_consent_accepted_at')::timestamptz;
        NEW.ai_consent_accepted_at := v_ai_accepted_at;
      END IF;
    END IF;
  END IF;

  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$$;

CREATE OR REPLACE TRIGGER tr_perfiles_capture_initial_consent
  BEFORE INSERT ON public.perfiles
  FOR EACH ROW
  EXECUTE FUNCTION public.fn_capture_initial_privacy_consent();

REVOKE ALL ON FUNCTION public.fn_capture_initial_privacy_consent() FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.registrar_consentimiento_privacidad(
  p_policy_version TEXT,
  p_accept_ai BOOLEAN DEFAULT true,
  p_source TEXT DEFAULT 'app'
)
RETURNS JSONB
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
DECLARE
  v_uid UUID := auth.uid();
  v_version TEXT := trim(COALESCE(p_policy_version, ''));
  v_source TEXT := lower(trim(COALESCE(p_source, 'app')));
  v_now TIMESTAMPTZ := now();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Autenticación requerida para registrar consentimiento.';
  END IF;

  IF v_version = '' OR length(v_version) > 32 THEN
    RAISE EXCEPTION 'Versión de política de privacidad inválida.';
  END IF;

  IF v_source NOT IN ('register', 'app', 'modal', 'profile') THEN
    v_source := 'app';
  END IF;

  UPDATE public.perfiles
  SET
    privacy_policy_version = v_version,
    privacy_accepted_at = COALESCE(privacy_accepted_at, v_now),
    ai_consent_accepted_at = CASE
      WHEN COALESCE(p_accept_ai, false) THEN COALESCE(ai_consent_accepted_at, v_now)
      ELSE ai_consent_accepted_at
    END,
    updated_at = v_now
  WHERE id = v_uid OR user_id = v_uid;

  INSERT INTO public.consentimientos_usuario (
    user_id,
    policy_version,
    accepted_privacy,
    accepted_ai_disclosure,
    source
  )
  VALUES (
    v_uid,
    v_version,
    true,
    COALESCE(p_accept_ai, false),
    v_source
  );

  RETURN jsonb_build_object(
    'success', true,
    'policy_version', v_version,
    'accepted_ai', COALESCE(p_accept_ai, false),
    'accepted_at', v_now
  );
END;
$$;

REVOKE ALL ON FUNCTION public.registrar_consentimiento_privacidad(TEXT, BOOLEAN, TEXT) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_consentimiento_privacidad(TEXT, BOOLEAN, TEXT) TO authenticated;
