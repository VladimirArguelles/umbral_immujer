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

interface DolarVzlaResponse {
  current?: {
    date?: string;
    usd?: number;
    eur?: number;
  };
}

interface RateResponse {
  promedio: number | string;
  fechaActualizacion?: string;
  moneda?: string;
  fuente?: string;
}

const SPANISH_MONTHS: Record<string, string> = {
  enero: "01",
  febrero: "02",
  marzo: "03",
  abril: "04",
  mayo: "05",
  junio: "06",
  julio: "07",
  agosto: "08",
  septiembre: "09",
  octubre: "10",
  noviembre: "11",
  diciembre: "12",
};

function parseSpanishDateText(text: string): string | null {
  const clean = text.toLowerCase().trim();
  const match = clean.match(/(\d{1,2})\s+(?:de\s+)?([a-záéíóú]+)(?:\s+de)?\s+(\d{4})/i);
  if (!match) return null;

  const day = match[1].padStart(2, "0");
  const monthName = match[2];
  const year = match[3];
  const month = SPANISH_MONTHS[monthName];
  if (!month) return null;
  return `${year}-${month}-${day}`;
}

function formatDateIso(d: Date): string {
  const y = d.getFullYear();
  const m = String(d.getMonth() + 1).padStart(2, "0");
  const day = String(d.getDate()).padStart(2, "0");
  return `${y}-${m}-${day}`;
}

serve(async (req: Request) => {
  const extraHeaders =
    "authorization, x-client-info, apikey, content-type, x-cron-secret";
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
    const anonKey = Deno.env.get("SUPABASE_ANON_KEY") ?? "";
    const supabaseServiceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    const cronSecret = Deno.env.get("CRON_SECRET") ?? "";

    if (!supabaseUrl || !anonKey) {
      return jsonResponse(
        { error: "Configuración de servidor incompleta." },
        500,
        corsHeaders,
      );
    }

    const suppliedCronSecret = req.headers.get("x-cron-secret") ?? "";
    const authHeader = req.headers.get("Authorization") ?? "";
    let authorized = cronSecret.length > 0 &&
      timingSafeEqual(suppliedCronSecret, cronSecret);

    if (!authorized && authHeader.startsWith("Bearer ")) {
      const bearerToken = authHeader.slice(7).trim();
      if (bearerToken.length > 0) {
        const userClient = createClient(supabaseUrl, anonKey, {
          global: { headers: { Authorization: authHeader } },
          auth: { persistSession: false },
        });
        const { data: userData } = await userClient.auth.getUser();
        const uid = userData?.user?.id;
        if (uid && isValidUuid(uid)) {
          const { data: profile } = await userClient
            .from("perfiles")
            .select("rol")
            .or(`id.eq.${uid},user_id.eq.${uid}`)
            .limit(1)
            .maybeSingle();
          if (profile?.rol === "super_admin") {
            authorized = true;
          }
        }
      }
    }

    if (!authorized) {
      return jsonResponse(
        { error: "No autorizado para ejecutar la sincronización BCV." },
        401,
        corsHeaders,
      );
    }

    if (!supabaseServiceKey) {
      return jsonResponse(
        { error: "Configuración de servidor incompleta." },
        500,
        corsHeaders,
      );
    }

    const supabase = createClient(supabaseUrl, supabaseServiceKey, {
      auth: { persistSession: false },
    });

    let tasaUsd = 0;
    let tasaEur = 0;
    let fechaValorOficial = "";
    let fuenteUtilizada = "";

    // 1. Consulta directa y prioritaria a bcv.org.ve
    try {
      const controller = new AbortController();
      const timeoutId = setTimeout(() => controller.abort(), 7000);

      const bcvRes = await fetch("https://www.bcv.org.ve/", {
        signal: controller.signal,
        headers: {
          "User-Agent":
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36",
          Accept:
            "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,*/*;q=0.8",
          "Accept-Language": "es-VE,es-ES;q=0.9,es;q=0.8,en;q=0.7",
          "Cache-Control": "no-cache",
          Pragma: "no-cache",
        },
      });

      clearTimeout(timeoutId);

      if (bcvRes.ok) {
        const html = await bcvRes.text();
        const matchUsd = html.match(/id="dolar"[\s\S]*?<strong[^>]*>\s*([\d.,]+)\s*<\/strong>/i);
        if (matchUsd?.[1]) {
          tasaUsd = parseFloat(matchUsd[1].trim().replace(/\./g, "").replace(",", "."));
        }

        const matchEur = html.match(/id="euro"[\s\S]*?<strong[^>]*>\s*([\d.,]+)\s*<\/strong>/i);
        if (matchEur?.[1]) {
          tasaEur = parseFloat(matchEur[1].trim().replace(/\./g, "").replace(",", "."));
        }

        const matchFechaAttr = html.match(/content="(\d{4}-\d{2}-\d{2})T/i);
        if (matchFechaAttr?.[1]) {
          fechaValorOficial = matchFechaAttr[1];
        }

        if (!fechaValorOficial) {
          const matchFechaTexto = html.match(/Fecha\s+Valor[\s\S]*?<strong[^>]*>([\s\S]*?)<\/strong>/i);
          if (matchFechaTexto?.[1]) {
            const parsed = parseSpanishDateText(matchFechaTexto[1]);
            if (parsed) fechaValorOficial = parsed;
          }
        }

        if (!fechaValorOficial) {
          const matchDateDisplay = html.match(/class="date-display-single"[^>]*>([\s\S]*?)<\/span>/i);
          if (matchDateDisplay?.[1]) {
            const parsed = parseSpanishDateText(matchDateDisplay[1]);
            if (parsed) fechaValorOficial = parsed;
          }
        }

        if (tasaUsd > 0) {
          fuenteUtilizada = "BCV Oficial Directo (bcv.org.ve)";
        }
      }
    } catch (e) {
      console.warn("[sync-bcv-rate] Consulta directa bcv.org.ve falló:", e);
    }

    // 2. Fallback primario
    if (!tasaUsd || tasaUsd <= 0 || !fechaValorOficial) {
      try {
        const resVzla = await fetch("https://rates.dolarvzla.com/bcv/current.json", {
          headers: { Accept: "application/json" },
        });
        if (resVzla.ok) {
          const dataVzla: DolarVzlaResponse = await resVzla.json();
          if (dataVzla.current?.usd && dataVzla.current.usd > 0) {
            if (!tasaUsd || tasaUsd <= 0) tasaUsd = Number(dataVzla.current.usd);
            if ((!tasaEur || tasaEur <= 0) && dataVzla.current.eur) {
              tasaEur = Number(dataVzla.current.eur);
            }
            if (!fechaValorOficial && dataVzla.current.date) {
              fechaValorOficial = dataVzla.current.date.trim();
            }
            if (!fuenteUtilizada) {
              fuenteUtilizada = "rates.dolarvzla.com (BCV Realtime CDN)";
            }
          }
        }
      } catch (e) {
        console.warn("[sync-bcv-rate] Fallo rates.dolarvzla.com:", e);
      }
    }

    // 3. Fallback secundario
    if (!tasaUsd || tasaUsd <= 0 || !tasaEur || tasaEur <= 0) {
      try {
        const resUsd = await fetch("https://ve.dolarapi.com/v1/dolares/oficial", {
          headers: { Accept: "application/json" },
        });
        if (resUsd.ok) {
          const dataUsd: RateResponse = await resUsd.json();
          if (!tasaUsd || tasaUsd <= 0) tasaUsd = parseFloat(String(dataUsd.promedio));
          if (!fechaValorOficial && dataUsd.fechaActualizacion) {
            fechaValorOficial = dataUsd.fechaActualizacion.split("T")[0];
          }
          if (!fuenteUtilizada) fuenteUtilizada = "DolarAPI Oficial";
        }

        const resEur = await fetch("https://ve.dolarapi.com/v1/euros/oficial", {
          headers: { Accept: "application/json" },
        });
        if (resEur.ok) {
          const dataEur: RateResponse = await resEur.json();
          if (!tasaEur || tasaEur <= 0) tasaEur = parseFloat(String(dataEur.promedio));
          if (!fechaValorOficial && dataEur.fechaActualizacion) {
            fechaValorOficial = dataEur.fechaActualizacion.split("T")[0];
          }
        }
      } catch (e) {
        console.warn("[sync-bcv-rate] Fallo DolarAPI:", e);
      }
    }

    if (!Number.isFinite(tasaUsd) || tasaUsd <= 0) {
      return jsonResponse(
        {
          success: false,
          error: "No se pudo obtener una tasa oficial BCV válida en este momento.",
        },
        502,
        corsHeaders,
      );
    }

    if (!Number.isFinite(tasaEur) || tasaEur <= 0) {
      tasaEur = Number((tasaUsd * 1.08).toFixed(4));
    }

    const nowCaracas = new Date(
      new Date().toLocaleString("en-US", { timeZone: "America/Caracas" }),
    );
    const hourCaracas = nowCaracas.getHours();
    const horaCaracasStr = nowCaracas.toLocaleTimeString("es-VE", {
      hour: "2-digit",
      minute: "2-digit",
      hour12: true,
    });

    let franjaSincronizacion = "Sincronización Manual / Extra";
    if (hourCaracas >= 6 && hourCaracas < 10) {
      franjaSincronizacion = "Mañana 1 (Apertura 08:00 AM VET)";
    } else if (hourCaracas >= 10 && hourCaracas < 13) {
      franjaSincronizacion = "Mañana 2 (Media Mañana 11:00 AM VET)";
    } else if (hourCaracas >= 13 && hourCaracas < 16) {
      franjaSincronizacion = "Tarde 1 (Cierre Bancario 02:00 PM VET)";
    } else if (hourCaracas >= 16) {
      franjaSincronizacion = "Tarde 2 (Post 04:00 PM - Publicación Oficial Fecha Valor BCV)";
    }

    const fechaFinal = fechaValorOficial || formatDateIso(nowCaracas);

    const { data: upsertData, error: upsertError } = await supabase
      .from("tasa_cambiaria")
      .upsert(
        {
          fecha: fechaFinal,
          tasa_bcv: tasaUsd,
          tasa_eur: tasaEur,
          creado_en: new Date().toISOString(),
        },
        { onConflict: "fecha" },
      )
      .select();

    if (upsertError) {
      return safeServerErrorResponse(
        "sync-bcv-rate:upsert",
        upsertError,
        corsHeaders,
        "No se pudo persistir la tasa BCV.",
      );
    }

    await supabase
      .from("configuracion_general")
      .upsert(
        [
          {
            clave: "tasa_cambio_oficial",
            valor: tasaUsd,
            actualizado_en: new Date().toISOString(),
          },
          {
            clave: "tasa_eur_oficial",
            valor: tasaEur,
            actualizado_en: new Date().toISOString(),
          },
        ],
        { onConflict: "clave" },
      );

    return jsonResponse(
      {
        success: true,
        message: `Tasa oficial BCV sincronizada [${franjaSincronizacion} - ${horaCaracasStr}] con Fecha Valor oficial (${fechaFinal}): USD Bs. ${tasaUsd}, EUR Bs. ${tasaEur}.`,
        franja: franjaSincronizacion,
        hora_caracas: horaCaracasStr,
        fecha_valor: fechaFinal,
        tasa_bcv: tasaUsd,
        tasa_eur: tasaEur,
        fuente: fuenteUtilizada || "BCV Oficial",
        data: upsertData,
      },
      200,
      corsHeaders,
    );
  } catch (error) {
    return safeServerErrorResponse("sync-bcv-rate", error, corsHeaders);
  }
});
