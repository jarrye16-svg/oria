import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2.120.0";
import { dispatchFamilyPush } from "./delivery.ts";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
  "Cache-Control": "no-store",
};

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const publishableKey =
  Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
  Deno.env.get("SUPABASE_ANON_KEY")!;

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders });
  }

  try {
    if (request.method === "GET") {
      const auth = request.headers.get("authorization") ?? "";
      const token = auth.match(/^Bearer (\S+)$/i)?.[1];
      if (!token) return new Response(null, { status: 401, headers: corsHeaders });
      const client = createClient(supabaseUrl, publishableKey, {
        auth: { autoRefreshToken: false, persistSession: false },
        global: { headers: { Authorization: auth } },
      });
      const { data: identity, error: authError } = await client.auth.getUser(token);
      if (authError || !identity.user) {
        return new Response(null, { status: 401, headers: corsHeaders });
      }
      const { data: publicKey, error } = await client.rpc("get_web_push_public_key");
      if (error || typeof publicKey !== "string" || !publicKey) {
        return new Response(null, { status: 503, headers: corsHeaders });
      }
      return Response.json({ publicKey }, { headers: corsHeaders });
    }

    const serviceKey = Deno.env.get("SUPABASE_SERVICE_ROLE_KEY") ?? "";
    if (!serviceKey) return new Response(null, { status: 503 });
    const server = createClient(supabaseUrl, serviceKey, {
      auth: { autoRefreshToken: false, persistSession: false },
    });
    return await dispatchFamilyPush(request, serviceKey, async (name, parameters) =>
      await server.rpc(name, parameters), async (destination, payload) => {
      await webpush.sendNotification({
        endpoint: destination.endpoint,
        keys: { p256dh: destination.p256dh, auth: destination.auth_secret },
      }, JSON.stringify(payload), {
        TTL: 300,
        timeout: 5000,
        topic: `oria-${payload.eventId}`,
        vapidDetails: {
          subject: "https://oria.bravuni.dev",
          publicKey: destination.vapid_public_key,
          privateKey: destination.vapid_private_key,
        },
      });
    });
  } catch {
    return new Response(null, { status: 500, headers: corsHeaders });
  }
});
