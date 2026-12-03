// Miqdar's Gemini relay (issue #45, ticket #50). The app holds no Gemini key: it sends the request it
// already builds, {"model": "...", "request": {generateContent body}}, here, with the phone's Supabase
// session (anonymous or Apple). This checks the session, allows only the app's models, takes one
// request from the daily allowance (public.gemini_take), and forwards the request to Google with the
// key, returning Google's status and answer unchanged, so the app reads it exactly as before.
// GET only opens the connection (the app warms it up before a request) and asks Google nothing.
//
// Secrets: GEMINI_API_KEY (required). Optional: MIQDAR_GEMINI_PER_USER_DAY (default 60),
// MIQDAR_GEMINI_TOTAL_DAY (default 2000), MIQDAR_GEMINI_MODELS (comma-separated).
// Our own refusals use Google's error shape with status MIQDAR_*, so the app can tell them apart.
import { createRemoteJWKSet, jwtVerify } from "jsr:@panva/jose@6";

const SUPABASE_URL = Deno.env.get("SUPABASE_URL") ?? "";
const SERVICE_KEY = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
const GEMINI_KEY = Deno.env.get("GEMINI_API_KEY") ?? "";
const PER_USER = Number(Deno.env.get("MIQDAR_GEMINI_PER_USER_DAY") ?? "60");
const TOTAL = Number(Deno.env.get("MIQDAR_GEMINI_TOTAL_DAY") ?? "2000");
const MODELS = new Set(
  (Deno.env.get("MIQDAR_GEMINI_MODELS") ?? "gemini-3.1-flash-lite,gemini-3.5-flash-lite,gemini-flash-latest")
    .split(",").map((m) => m.trim()).filter(Boolean),
);
const MAX_BODY_BYTES = 8 * 1024 * 1024;
const GEMINI = "https://generativelanguage.googleapis.com/v1beta/models";
const jwks = createRemoteJWKSet(new URL(`${SUPABASE_URL}/auth/v1/.well-known/jwks.json`));

const headers = {
  "Content-Type": "application/json",
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type",
};

function refuse(code: number, status: string, message: string): Response {
  return new Response(JSON.stringify({ error: { code, status, message } }), { status: code, headers });
}

/** The signed-in person's id, or null. Checked here, so the function needs no gateway JWT check. */
async function userOf(req: Request): Promise<string | null> {
  const token = (req.headers.get("Authorization") ?? "").replace(/^Bearer\s+/i, "");
  if (token.split(".").length !== 3) return null;
  try {
    const { payload } = await jwtVerify(token, jwks, { issuer: `${SUPABASE_URL}/auth/v1` });
    return payload.role === "authenticated" && typeof payload.sub === "string" ? payload.sub : null;
  } catch {
    // A project still signing sessions with its shared secret has no public keys: ask Auth instead.
    const answer = await fetch(`${SUPABASE_URL}/auth/v1/user`, {
      headers: { Authorization: `Bearer ${token}`, apikey: SERVICE_KEY },
    });
    if (!answer.ok) return null;
    const user = await answer.json();
    return typeof user?.id === "string" ? user.id : null;
  }
}

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response(null, { status: 204, headers });
  if (req.method === "GET") return new Response('{"ok":true}', { status: 200, headers });
  if (req.method !== "POST") return refuse(405, "MIQDAR_METHOD", "Use POST.");

  const user = await userOf(req);
  if (!user) return refuse(401, "MIQDAR_UNAUTHORIZED", "Sign in first.");
  if (Number(req.headers.get("content-length") ?? "0") > MAX_BODY_BYTES) {
    return refuse(413, "MIQDAR_TOO_LARGE", "The request is too large.");
  }
  let input: { model?: unknown; request?: unknown };
  try {
    input = await req.json();
  } catch {
    return refuse(400, "MIQDAR_BAD_REQUEST", "The request is not JSON.");
  }
  const model = typeof input.model === "string" ? input.model : "";
  if (!MODELS.has(model)) return refuse(400, "MIQDAR_MODEL", `Model ${model || "(none)"} is not allowed.`);
  if (typeof input.request !== "object" || input.request === null) {
    return refuse(400, "MIQDAR_BAD_REQUEST", "No Gemini request was sent.");
  }
  if (!GEMINI_KEY) return refuse(503, "MIQDAR_NO_KEY", "The server has no Gemini key.");

  const take = await fetch(`${SUPABASE_URL}/rest/v1/rpc/gemini_take`, {
    method: "POST",
    headers: { "Content-Type": "application/json", apikey: SERVICE_KEY, Authorization: `Bearer ${SERVICE_KEY}` },
    body: JSON.stringify({ p_user: user, p_per_user: PER_USER, p_total: TOTAL }),
  });
  if (!take.ok) return refuse(503, "MIQDAR_USAGE_UNAVAILABLE", "Could not check today's allowance.");
  const verdict = await take.json();
  if (verdict === "user_limit") {
    return refuse(429, "MIQDAR_DAILY_LIMIT", "You have reached today's limit of food analyses. Try again tomorrow.");
  }
  if (verdict === "total_limit") {
    return refuse(429, "MIQDAR_DAILY_LIMIT", "Miqdar has reached today's limit of food analyses. Try again tomorrow.");
  }

  const answer = await fetch(`${GEMINI}/${model}:generateContent`, {
    method: "POST",
    headers: { "Content-Type": "application/json", "x-goog-api-key": GEMINI_KEY },
    body: JSON.stringify(input.request),
  });
  return new Response(answer.body, { status: answer.status, headers });
});
