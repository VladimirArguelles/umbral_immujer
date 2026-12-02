import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.0";
import { purgeUserDataAndStorage } from "../_shared/purge_user_data.ts";
import {
  buildCorsHeaders,
  isValidUuid,
  jsonResponse,
  rejectDisallowedOrigin,
  safeServerErrorResponse,
} from "../_shared/security.ts";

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
        { error: "No autorizado: sesión requerida." },
        401,
        corsHeaders,
      );
    }

    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false },
    });

    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData?.user?.id || !isValidUuid(userData.user.id)) {
      return jsonResponse(
        { error: "Sesión inválida o expirada." },
        401,
        corsHeaders,
      );
    }

    const userId = userData.user.id;
    const payload = await req.json().catch(() => null);
    if (!payload || typeof payload !== "object") {
      return jsonResponse({ error: "Solicitud JSON inválida." }, 400, corsHeaders);
    }

    const confirmation = String((payload as Record<string, unknown>).confirmation ?? "")
      .trim()
      .toUpperCase();

    if (confirmation !== "ELIMINAR") {
      return jsonResponse(
        { error: "Confirmación inválida. Debes escribir ELIMINAR para continuar." },
        400,
        corsHeaders,
      );
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false },
    });

    const { data: ownProfile } = await adminClient
      .from("perfiles")
      .select("rol")
      .or(`id.eq.${userId},user_id.eq.${userId}`)
      .limit(1)
      .maybeSingle();

    if (ownProfile?.rol === "super_admin") {
      const { count: superAdminCount } = await adminClient
        .from("perfiles")
        .select("id", { count: "exact", head: true })
        .eq("rol", "super_admin");

      if ((superAdminCount ?? 0) <= 1) {
        return jsonResponse(
          {
            error:
              "No puedes eliminar la única cuenta Super Admin activa. Asigna otro Super Admin antes de eliminar esta cuenta.",
          },
          400,
          corsHeaders,
        );
      }
    }

    const summary = await purgeUserDataAndStorage(adminClient, userId);

    return jsonResponse(
      {
        success: true,
        message: "Tu cuenta y todos tus datos personales han sido eliminados permanentemente.",
        summary,
      },
      200,
      corsHeaders,
    );
  } catch (err) {
    return safeServerErrorResponse(
      "delete-my-account",
      err,
      corsHeaders,
      "No se pudo completar la eliminación de la cuenta.",
    );
  }
});
