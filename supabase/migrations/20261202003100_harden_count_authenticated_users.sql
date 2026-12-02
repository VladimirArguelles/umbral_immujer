-- Restringe count_authenticated_users() exclusivamente a Super Admin o servicio interno.
CREATE OR REPLACE FUNCTION public.count_authenticated_users()
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth', 'pg_temp'
AS $function$
BEGIN
    IF current_user NOT IN ('postgres', 'service_role')
       AND (auth.uid() IS NULL OR NOT public.is_super_admin()) THEN
        RAISE EXCEPTION 'Acceso denegado: solo Super Admin puede consultar el conteo de usuarios.';
    END IF;

    RETURN (SELECT count(*) FROM auth.users);
END;
$function$;

REVOKE ALL ON FUNCTION public.count_authenticated_users() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.count_authenticated_users() TO authenticated, service_role;
