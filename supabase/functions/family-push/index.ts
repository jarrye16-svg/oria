import webpush from "npm:web-push@3.6.7";
import { createClient } from "npm:@supabase/supabase-js@2";

const corsHeaders = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Headers": "authorization, apikey, content-type, x-client-info",
  "Access-Control-Allow-Methods": "GET, POST, OPTIONS",
};

const supabaseUrl = Deno.env.get("SUPABASE_URL")!;
const publishableKey =
  Deno.env.get("SUPABASE_PUBLISHABLE_KEY") ??
  Deno.env.get("SUPABASE_ANON_KEY")!;
const db = createClient(supabaseUrl, publishableKey, {
  auth: { autoRefreshToken: false, persistSession: false },
});

async function getVapidPublicKey(client: ReturnType<typeof createClient>) {
  const { data: existing, error: existingError } = await client.rpc("get_web_push_public_key");
  if (existingError) throw existingError;
  if (existing) return existing as string;
  const proposed = webpush.generateVAPIDKeys();
  const { data, error } = await client.rpc("get_or_create_web_push_key", {
    p_proposed_public_key: proposed.publicKey,
    p_proposed_private_key: proposed.privateKey,
  });
  if (error) throw error;
  return data as string;
}

async function getVapidKeys(
  eventId: number,
  signature: string,
  publicKey: string,
) {
  const { data: privateKey, error: privateError } = await db.rpc(
    "get_web_push_private_key",
    { p_event_id: eventId, p_signature: signature },
  );
  if (privateError || !privateKey) throw privateError ?? new Error("VAPID key unavailable");
  return { publicKey: publicKey as string, privateKey: privateKey as string };
}

Deno.serve(async (request) => {
  if (request.method === "OPTIONS") {
    return new Response("ok", { headers: corsHeaders });
  }

  try {
    if (request.method === "GET") {
      const authorization = request.headers.get("authorization");
      if (!authorization) return Response.json({ error: "Authentication required" }, { status: 401, headers: corsHeaders });
      const client = createClient(supabaseUrl, publishableKey, {
        auth: { autoRefreshToken: false, persistSession: false },
        global: { headers: { Authorization: authorization } },
      });
      const publicKey = await getVapidPublicKey(client);
      return Response.json({ publicKey }, { headers: corsHeaders });
    }

    if (request.method !== "POST") {
      return Response.json({ error: "Method not allowed" }, { status: 405, headers: corsHeaders });
    }

    const payload = await request.json();
    const eventId = Number(payload.event_id);
    const signature = String(payload.signature ?? "");
    if (!Number.isSafeInteger(eventId) || eventId <= 0 || signature.length !== 64) {
      return Response.json({ error: "Invalid event" }, { status: 400, headers: corsHeaders });
    }

    const { data: subscriptions, error: deliveryError } = await db.rpc(
      "get_push_event_for_delivery",
      { p_event_id: eventId, p_signature: signature },
    );
    if (deliveryError) {
      return Response.json({ error: "Invalid event signature" }, { status: 401, headers: corsHeaders });
    }

    if (Array.isArray(subscriptions) && subscriptions.length > 0) {
      const keys = await getVapidKeys(
        eventId,
        signature,
        String(subscriptions[0].vapid_public_key ?? ""),
      );
      if (!keys.publicKey) throw new Error("VAPID public key unavailable");
      webpush.setVapidDetails("https://oria.bravuni.dev", keys.publicKey, keys.privateKey);
      await Promise.all(subscriptions.map(async (subscription) => {
        const pushSubscription = {
          endpoint: subscription.endpoint,
          keys: { p256dh: subscription.p256dh, auth: subscription.auth_secret },
        };
        const message = JSON.stringify({
          eventId,
          title: subscription.title,
          body: subscription.body,
          url: "/oria/",
        });
        try {
          await webpush.sendNotification(pushSubscription, message, { TTL: 60 * 60 * 24 });
        } catch (error) {
          const status = (error as { statusCode?: number }).statusCode;
          if (status === 404 || status === 410) {
            const { error: cleanupError } = await db.rpc("remove_dead_push_subscription", {
              p_event_id: eventId,
              p_signature: signature,
              p_endpoint: subscription.endpoint,
            });
            if (cleanupError) throw cleanupError;
          } else {
            console.error("Web Push delivery failed", status ?? "unknown status");
            throw error;
          }
        }
      }));
    }

    const { error: markError } = await db.rpc("mark_push_event_delivered", {
      p_event_id: eventId,
      p_signature: signature,
    });
    if (markError) throw markError;
    return new Response(null, { status: 204, headers: corsHeaders });
  } catch (_error) {
    return Response.json({ error: "Push delivery failed" }, { status: 500, headers: corsHeaders });
  }
});
