import { serve } from "https://deno.land/std@0.168.0/http/server.ts";
import { createClient } from "https://esm.sh/@supabase/supabase-js@2.39.0";
import {
  buildCorsHeaders,
  isValidUuid,
  jsonResponse,
  rejectDisallowedOrigin,
  safeServerErrorResponse,
  timingSafeEqual,
} from "../_shared/security.ts";

const SEMVER_REGEX = /^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$/;

serve(async (req: Request) => {
  const extraHeaders =
    "authorization, x-client-info, apikey, content-type, x-deploy-token";
  const corsHeaders = buildCorsHeaders(req, "POST, OPTIONS", extraHeaders);
  const corsReject = rejectDisallowedOrigin(req, "POST, OPTIONS", extraHeaders);
  if (corsReject) return corsReject;

  if (req.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  if (req.method !== "POST") {
    return jsonResponse({ error: "Método no permitido." }, 405, corsHeaders);
  }

  try {
    const supabaseUrl = Deno.env.get("SUPABASE_URL") ?? "";
    const serviceRoleKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const deploySecret = Deno.env.get("DEPLOY_SECRET") ?? "";

    if (!supabaseUrl || !serviceRoleKey) {
      return jsonResponse(
        { error: "Configuración de servidor incompleta." },
        500,
        corsHeaders,
      );
    }

    const deployToken = req.headers.get("x-deploy-token") ?? "";
    const authHeader = req.headers.get("Authorization") ?? "";
    let authorized = false;

    if (deploySecret && deployToken && timingSafeEqual(deployToken, deploySecret)) {
      authorized = true;
    } else if (authHeader.startsWith("Bearer ") && anonKey) {
      try {
        const userClient = createClient(supabaseUrl, anonKey, {
          global: { headers: { Authorization: authHeader } },
          auth: { persistSession: false },
        });
        const { data: userData } = await userClient.auth.getUser();
        const uid = userData?.user?.id;
        if (uid && isValidUuid(uid)) {
          const adminClient = createClient(supabaseUrl, serviceRoleKey, {
            auth: { persistSession: false },
          });
          const { data: profile } = await adminClient
            .from("perfiles")
            .select("rol")
            .or(`id.eq.${uid},user_id.eq.${uid}`)
            .limit(1)
            .maybeSingle();

          if (profile?.rol === "super_admin") {
            authorized = true;
          }
        }
      } catch {
        authorized = false;
      }
    }

    if (!authorized) {
      return jsonResponse(
        { error: "Acceso denegado: permisos insuficientes." },
        403,
        corsHeaders,
      );
    }

    const body = await req.json().catch(() => null);
    if (!body || typeof body !== "object" || Array.isArray(body)) {
      return jsonResponse({ error: "Cuerpo JSON inválido." }, 400, corsHeaders);
    }

    const bodyData = body as Record<string, unknown>;
    const rawVersion = typeof bodyData.version === "string"
      ? bodyData.version.trim()
      : "";
    const rawBuild = bodyData.build;
    const rawNotes = bodyData.notes === undefined
      ? ""
      : typeof bodyData.notes === "string"
      ? bodyData.notes.trim()
      : null;

    if (rawVersion.length > 32 || !SEMVER_REGEX.test(rawVersion)) {
      return jsonResponse(
        { error: "Formato de versión inválido. Se espera X.Y.Z." },
        400,
        corsHeaders,
      );
    }

    const buildIsInteger = typeof rawBuild === "number"
      ? Number.isSafeInteger(rawBuild)
      : typeof rawBuild === "string" && /^(0|[1-9]\d*)$/.test(rawBuild);
    const targetBuild = buildIsInteger ? Number(rawBuild) : Number.NaN;

    if (
      !Number.isSafeInteger(targetBuild) ||
      targetBuild <= 0 ||
      targetBuild > 1000000
    ) {
      return jsonResponse(
        { error: "El número de build debe ser un entero positivo válido." },
        400,
        corsHeaders,
      );
    }

    if (rawNotes === null || rawNotes.length > 1000) {
      return jsonResponse(
        { error: "Las notas de versión no deben superar 1000 caracteres." },
        400,
        corsHeaders,
      );
    }

    const adminClient = createClient(supabaseUrl, serviceRoleKey, {
      auth: { persistSession: false },
    });
    const nowIso = new Date().toISOString();

    const rows = [
      {
        clave: "app_build_number",
        valor: targetBuild,
        descripcion: "Número entero de compilación de la última versión",
        updated_at: nowIso,
      },
      {
        clave: "app_version_latest",
        valor: rawVersion,
        descripcion: "Versión semántica más reciente publicada",
        updated_at: nowIso,
      },
    ];

    if (rawNotes.length > 0) {
      rows.push({
        clave: "app_update_notes",
        valor: rawNotes,
        descripcion: "Notas de lanzamiento de la versión actual",
        updated_at: nowIso,
      });
    }

    const { error: upsertErr } = await adminClient
      .from("configuracion_general")
      .upsert(rows, { onConflict: "clave" });

    if (upsertErr) {
      return safeServerErrorResponse(
        "sync-version",
        upsertErr,
        corsHeaders,
        "No se pudo actualizar la configuración de versión.",
      );
    }

    return jsonResponse(
      { success: true, version: rawVersion, build: targetBuild },
      200,
      corsHeaders,
    );
  } catch (err) {
    return safeServerErrorResponse("sync-version", err, corsHeaders);
  }
});
