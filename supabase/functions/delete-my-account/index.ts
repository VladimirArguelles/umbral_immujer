import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.0";
import { purgeUserDataAndStorage } from "../_shared/purge_user_data.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type",
  "Access-Control-Allow-Methods": "POST, OPTIONS",
};

function jsonResponse(body: unknown, status = 200) {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

serve(async (req: Request) => {
  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Método no permitido." }, 405);
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const supabaseAnonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";

    if (!supabaseUrl || !supabaseAnonKey || !serviceRoleKey) {
      return jsonResponse({ error: "Configuración de Supabase incompleta en el servidor." }, 500);
    }

    const authHeader = req.headers.get("Authorization") ?? "";
    if (!authHeader.startsWith("Bearer ")) {
      return jsonResponse({ error: "No autorizado: sesión requerida." }, 401);
    }

    const userClient = createClient(supabaseUrl, supabaseAnonKey, {
      global: { headers: { Authorization: authHeader } },
      auth: { persistSession: false },
    });

    const { data: userData, error: userErr } = await userClient.auth.getUser();
    if (userErr || !userData?.user?.id) {
      return jsonResponse({ error: "Sesión inválida o expirada." }, 401);
    }

    const userId = userData.user.id;
    const payload = await req.json().catch(() => ({}));
    const confirmation = String(payload?.confirmation ?? "").trim().toUpperCase();

    if (confirmation !== "ELIMINAR") {
      return jsonResponse(
        { error: "Confirmación inválida. Debes escribir ELIMINAR para continuar." },
        400
      );
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false },
    });

    // Proteger la plataforma contra quedar sin ningún Super Admin activo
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
          400
        );
      }
    }

    const summary = await purgeUserDataAndStorage(adminClient, userId);

    return jsonResponse({
      success: true,
      message: "Tu cuenta y todos tus datos personales han sido eliminados permanentemente.",
      summary,
    });
  } catch (err) {
    return jsonResponse(
      { error: err instanceof Error ? err.message : String(err) },
      500
    );
  }
});
