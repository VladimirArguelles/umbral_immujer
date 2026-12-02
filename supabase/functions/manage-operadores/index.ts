import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.0";
import { purgeUserDataAndStorage } from "../_shared/purge_user_data.ts";
import {
  buildCorsHeaders,
  isValidUuid,
  jsonResponse,
  rejectDisallowedOrigin,
  safeServerErrorResponse,
  validatePasswordStrength,
} from "../_shared/security.ts";

const EMAIL_REGEX = /^[^\s@]+@[^\s@]+\.[^\s@]+$/;

serve(async (req: Request) => {
  const corsHeaders = buildCorsHeaders(req, "POST, OPTIONS");
  const corsReject = rejectDisallowedOrigin(req, "POST, OPTIONS");
  if (corsReject) return corsReject;

  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Método no permitido." }, 405, corsHeaders);
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

    if (!supabaseUrl || !supabaseAnonKey || !serviceRoleKey) {
      return jsonResponse(
        { error: "Configuración de Supabase incompleta en el servidor." },
        500,
        corsHeaders,
      );
    }

    const authHeader = req.headers.get("Authorization") ?? "";
    if (!authHeader.startsWith("Bearer ")) {
      return jsonResponse(
        { error: "No autorizado: falta token de sesión." },
        401,
        corsHeaders,
      );
    }

    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false },
    });
    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false },
    });

    const { data: userData, error: userError } = await userClient.auth.getUser();
    if (userError || !userData?.user?.id || !isValidUuid(userData.user.id)) {
      return jsonResponse(
        { error: "Sesión inválida o expirada." },
        401,
        corsHeaders,
      );
    }

    const callerId = userData.user.id;
    const { data: callerProfile, error: profileError } = await adminClient
      .from("perfiles")
      .select("rol")
      .or(`id.eq.${callerId},user_id.eq.${callerId}`)
      .limit(1)
      .maybeSingle();

    if (profileError || callerProfile?.rol !== "super_admin") {
      return jsonResponse(
        { error: "Acceso denegado: solo Super Admin puede gestionar operadores." },
        403,
        corsHeaders,
      );
    }

    const payload = await req.json().catch(() => null);
    if (!payload || typeof payload !== "object") {
      return jsonResponse({ error: "Cuerpo JSON inválido." }, 400, corsHeaders);
    }

    const action = String((payload as Record<string, unknown>).action ?? "").trim();

    if (action === "create") {
      const email = String((payload as Record<string, unknown>).email ?? "")
        .trim()
        .toLowerCase();
      const password = String((payload as Record<string, unknown>).password ?? "").trim();
      const nombreCompleto = String(
        (payload as Record<string, unknown>).nombre_completo ?? "",
      ).trim();
      const cedula = String((payload as Record<string, unknown>).cedula ?? "")
        .trim()
        .slice(0, 32);
      const telefono = String((payload as Record<string, unknown>).telefono ?? "")
        .trim()
        .slice(0, 32);

      if (!email || email.length > 254 || !EMAIL_REGEX.test(email)) {
        return jsonResponse(
          { error: "Ingresa un correo electrónico válido." },
          400,
          corsHeaders,
        );
      }

      const passwordError = validatePasswordStrength(password);
      if (passwordError) {
        return jsonResponse({ error: passwordError }, 400, corsHeaders);
      }

      if (!nombreCompleto || nombreCompleto.length > 150) {
        return jsonResponse(
          { error: "El nombre completo es obligatorio (máx. 150 caracteres)." },
          400,
          corsHeaders,
        );
      }

      const { data: created, error: createError } = await adminClient.auth.admin.createUser({
        email,
        password,
        email_confirm: true,
        user_metadata: {
          nombre_completo: nombreCompleto,
          cedula: cedula || null,
          telefono: telefono || null,
          rol: "operador_inscripcion",
        },
      });

      if (createError || !created?.user) {
        console.error("[manage-operadores:createUser]", createError);
        const alreadyExists = createError?.message?.toLowerCase().includes("already");
        return jsonResponse(
          {
            error: alreadyExists
              ? "Ya existe una cuenta registrada con ese correo electrónico."
              : "No se pudo crear la credencial temporal del operador.",
          },
          400,
          corsHeaders,
        );
      }

      const newUserId = created.user.id;
      const { error: upsertError } = await adminClient.from("perfiles").upsert(
        {
          id: newUserId,
          user_id: newUserId,
          nombre_completo: nombreCompleto,
          cedula: cedula || null,
          telefono: telefono || null,
          correo: email,
          email,
          rol: "operador_inscripcion",
          acceso_activo: true,
        },
        { onConflict: "id" },
      );

      if (upsertError) {
        console.error("[manage-operadores:upsertPerfil]", upsertError);
        return jsonResponse(
          { error: "No se pudo guardar el perfil del operador." },
          400,
          corsHeaders,
        );
      }

      return jsonResponse(
        {
          success: true,
          user_id: newUserId,
          email,
          nombre_completo: nombreCompleto,
        },
        200,
        corsHeaders,
      );
    }

    if (action === "toggle_access") {
      const userId = String((payload as Record<string, unknown>).user_id ?? "").trim();
      const rawActivo = (payload as Record<string, unknown>).activo;
      if (!isValidUuid(userId)) {
        return jsonResponse(
          { error: "Identificador de usuario inválido." },
          400,
          corsHeaders,
        );
      }
      if (typeof rawActivo !== "boolean") {
        return jsonResponse(
          { error: "El estado de acceso debe ser booleano." },
          400,
          corsHeaders,
        );
      }

      const { error: banError } = await adminClient.auth.admin.updateUserById(userId, {
        ban_duration: rawActivo ? "none" : "876000h",
      });
      if (banError) {
        console.error("[manage-operadores:updateUserById]", banError);
        return jsonResponse(
          { error: "No se pudo actualizar el estado de acceso en Auth." },
          400,
          corsHeaders,
        );
      }

      const { error: perfilError } = await adminClient
        .from("perfiles")
        .update({ acceso_activo: rawActivo, updated_at: new Date().toISOString() })
        .or(`id.eq.${userId},user_id.eq.${userId}`)
        .eq("rol", "operador_inscripcion");

      if (perfilError) {
        console.error("[manage-operadores:updatePerfil]", perfilError);
        return jsonResponse(
          { error: "No se pudo actualizar el estado en el perfil del operador." },
          400,
          corsHeaders,
        );
      }

      return jsonResponse(
        { success: true, user_id: userId, acceso_activo: rawActivo },
        200,
        corsHeaders,
      );
    }

    if (action === "delete" || action === "delete_user") {
      const userId = String((payload as Record<string, unknown>).user_id ?? "").trim();
      if (!isValidUuid(userId)) {
        return jsonResponse(
          { error: "Identificador de usuario inválido." },
          400,
          corsHeaders,
        );
      }
      if (userId === callerId) {
        return jsonResponse(
          { error: "No puedes eliminar tu propia cuenta." },
          400,
          corsHeaders,
        );
      }

      const summary = await purgeUserDataAndStorage(adminClient, userId);
      return jsonResponse({ success: true, user_id: userId, summary }, 200, corsHeaders);
    }

    return jsonResponse({ error: "Acción no soportada." }, 400, corsHeaders);
  } catch (err) {
    return safeServerErrorResponse(
      "manage-operadores",
      err,
      corsHeaders,
      "No se pudo completar la operación solicitada.",
    );
  }
});
