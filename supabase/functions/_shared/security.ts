const DEFAULT_ALLOWED_ORIGINS = [
  "https://vladimirarguelles.github.io",
  "https://umbral-immujer.pages.dev",
];

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;

export function getAllowedOrigins(): string[] {
  const configured = (Deno.env.get("ALLOWED_ORIGINS") ?? "")
    .split(",")
    .map((origin) => origin.trim())
    .filter((origin) => origin.length > 0)
    .flatMap((origin) => {
      try {
        const parsed = new URL(origin);
        if (
          (parsed.protocol !== "https:" && parsed.protocol !== "http:") ||
          parsed.origin.toLowerCase() !==
            origin.replace(/\/$/, "").toLowerCase() ||
          parsed.pathname !== "/" ||
          parsed.search !== "" ||
          parsed.hash !== ""
        ) {
          return [];
        }
        return [parsed.origin.toLowerCase()];
      } catch (error) {
        console.error(
          "[cors] ALLOWED_ORIGINS contiene un origen inválido",
          error,
        );
        return [];
      }
    });

  return Array.from(new Set([...DEFAULT_ALLOWED_ORIGINS, ...configured]));
}

export function isOriginAllowed(origin: string | null): boolean {
  if (!origin) return true;
  const normalized = origin.trim().toLowerCase();
  if (getAllowedOrigins().includes(normalized)) return true;
  return /^https?:\/\/(localhost|127\.0\.0\.1)(:\d{1,5})?$/.test(normalized);
}

export function buildCorsHeaders(
  req: Request,
  methods = "POST, OPTIONS",
  extraHeaders = "authorization, x-client-info, apikey, content-type",
): Record<string, string> {
  const origin = req.headers.get("Origin");
  const headers: Record<string, string> = {
    "Access-Control-Allow-Headers": extraHeaders,
    "Access-Control-Allow-Methods": methods,
    "Vary": "Origin",
  };
  if (origin && isOriginAllowed(origin)) {
    headers["Access-Control-Allow-Origin"] = origin;
  }
  return headers;
}

export function rejectDisallowedOrigin(
  req: Request,
  methods = "POST, OPTIONS",
  extraHeaders = "authorization, x-client-info, apikey, content-type",
): Response | null {
  const origin = req.headers.get("Origin");
  if (origin && !isOriginAllowed(origin)) {
    return new Response(
      JSON.stringify({
        success: false,
        error: "Origen de solicitud no autorizado por CORS.",
      }),
      {
        status: 403,
        headers: {
          ...buildCorsHeaders(req, methods, extraHeaders),
          "Content-Type": "application/json",
        },
      },
    );
  }
  return null;
}

export function jsonResponse(
  body: unknown,
  status: number,
  corsHeaders: Record<string, string>,
): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { ...corsHeaders, "Content-Type": "application/json" },
  });
}

export function safeServerErrorResponse(
  contextTag: string,
  err: unknown,
  corsHeaders: Record<string, string>,
  publicMessage = "Ocurrió un error interno al procesar la solicitud.",
): Response {
  const refId = crypto.randomUUID().slice(0, 8);
  console.error(`[${contextTag}] ref=${refId}`, err);
  return jsonResponse(
    {
      success: false,
      error: `${publicMessage} (Ref: ${refId})`,
    },
    500,
    corsHeaders,
  );
}

export function isValidUuid(value: string | null | undefined): boolean {
  if (!value || typeof value !== "string") return false;
  return UUID_REGEX.test(value.trim());
}

export function validatePasswordStrength(password: string): string | null {
  const trimmed = password.trim();
  if (trimmed.length < 8) {
    return "La contraseña debe contener al menos 8 caracteres.";
  }
  if (!/[a-zA-Z]/.test(trimmed) || !/[0-9]/.test(trimmed)) {
    return "La contraseña debe combinar letras y al menos un número.";
  }
  return null;
}

export function timingSafeEqual(a: string, b: string): boolean {
  const enc = new TextEncoder();
  const bytesA = enc.encode(a);
  const bytesB = enc.encode(b);
  if (bytesA.length !== bytesB.length || bytesA.length === 0) {
    return false;
  }
  let diff = 0;
  for (let i = 0; i < bytesA.length; i++) {
    diff |= bytesA[i] ^ bytesB[i];
  }
  return diff === 0;
}
