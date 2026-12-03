-- =============================================================================
-- Corrección de Recursión Infinita (42P17) en políticas RLS de public.alumnos
--   Causa raíz:
--     alumnos_select_authorized consultaba public.profesores (vía inscripciones
--     y cursos), mientras que profesores_select_all consultaba public.alumnos,
--     generando un ciclo RLS mutuo.
--   Solución:
--     1. Crear función auxiliar SECURITY DEFINER public.es_personal_autorizado()
--        con SET search_path = public, pg_temp; para validar roles autorizados
--        (super_admin, coordinador, profesor y operador_inscripcion activo) sin
--        disparar evaluación RLS cruzada.
--     2. Reemplazar alumnos_select_authorized para que un alumno solo lea su
--        propio registro (user_id = auth.uid() o pre-registro por correo) y el
--        personal autorizado consulte alumnos sin ciclos RLS.
-- =============================================================================

CREATE OR REPLACE FUNCTION public.es_personal_autorizado()
RETURNS boolean
LANGUAGE plpgsql
STABLE
SECURITY DEFINER
SET search_path = public, pg_temp
AS $$
BEGIN
  IF auth.uid() IS NULL THEN
    RETURN false;
  END IF;

  RETURN (
    public.is_super_admin()
    OR public.is_coordinador()
    OR public.is_profesor()
    OR public.is_operador_inscripcion_activo()
  );
END;
$$;

REVOKE ALL ON FUNCTION public.es_personal_autorizado() FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.es_personal_autorizado() TO authenticated;

ALTER TABLE public.alumnos ENABLE ROW LEVEL SECURITY;

ALTER POLICY "alumnos_select_authorized"
  ON public.alumnos
  TO authenticated
  USING (
    public.es_personal_autorizado()
    OR auth.uid() = user_id
    OR (
      user_id IS NULL
      AND correo IS NOT NULL
      AND lower(correo) = lower(auth.jwt() ->> 'email')
    )
  );
