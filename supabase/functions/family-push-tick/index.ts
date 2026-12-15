import { createClient } from "npm:@supabase/supabase-js@2.120.0";

const url = Deno.env.get("SUPABASE_URL")!;
const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!;
const nonceFormat = /^[0-9a-f]{8}-(?:[0-9a-f]{4}-){3}[0-9a-f]{12}$/;
const signatureFormat = /^[0-9a-f]{64}$/;

Deno.serve(async (request) => {
  if (request.method !== "POST") return new Response(null, { status: 405 });
  if (!url || !serviceKey) return new Response(null, { status: 503 });
  const length = Number(request.headers.get("content-length"));
  if (!Number.isSafeInteger(length) || length < 1 || length > 384) {
    return new Response(null, { status: 400 });
  }
  try {
    const { timestamp, nonce, signature } = await request.json();
    const now = Math.floor(Date.now() / 1000);
    if (!Number.isSafeInteger(timestamp) || timestamp < now - 45 || timestamp > now + 5 ||
      typeof nonce !== "string" || !nonceFormat.test(nonce) ||
      typeof signature !== "string" || !signatureFormat.test(signature)) {
      return new Response(null, { status: 401 });
    }
    const server = createClient(url, serviceKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    const { data, error } = await server.rpc("consume_oria_push_tick", {
      p_timestamp: timestamp, p_nonce: nonce, p_signature: signature,
    });
    if (error) return new Response(null, { status: 503 });
    if (data !== true) return new Response(null, { status: 401 });
    const result = await fetch(new URL("/functions/v1/family-push", url), {
      method: "POST",
      headers: { Authorization: "Bearer " + serviceKey },
      redirect: "error",
      signal: AbortSignal.timeout(25000),
    });
    await result.body?.cancel();
    return new Response(null, { status: result.ok ? 204 : 502 });
  } catch {
    return new Response(null, { status: 502 });
  }
});
