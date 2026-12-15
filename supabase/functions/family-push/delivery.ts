export type Rpc = (name: string, parameters: Record<string, unknown>) =>
  PromiseLike<{ data: unknown; error: unknown }>;

type Claim = { event_id: string; subscription_id: string; claim_id: string };
type Destination = {
  kind: string;
  installation_id: string;
  endpoint: string;
  p256dh: string;
  auth_secret: string;
  vapid_public_key: string;
  vapid_private_key: string;
};
export type Payload = { eventId: string; installationId: string; title: string; body: string };
export type Deliver = (destination: Destination, payload: Payload) => Promise<void>;
type Outcome = 'accepted' | 'retry' | 'discarded' | 'expired';

const messages = new Map<string, [string, string]>([
  ['expense_created', ['Nova despesa', 'Uma nova despesa foi registrada na sua casa.']],
  ['income_created', ['Nova receita', 'Uma nova receita foi registrada na sua casa.']],
  ['entry_updated', ['Lançamento atualizado', 'Um lançamento da sua casa foi alterado.']],
  ['entry_deleted', ['Lançamento excluído', 'Um lançamento da sua casa foi excluído.']],
  ['card_created', ['Novo cartão', 'Um novo cartão foi adicionado à sua casa.']],
  ['goal_created', ['Nova meta', 'Uma nova meta foi criada na sua casa.']],
  ['goal_deposit', ['Seu porquinho cresceu!', 'Um novo aporte foi realizado em uma das suas metas.']],
  ['goal_withdrawal', ['Porquinho atualizado', 'Uma retirada foi realizada em uma das suas metas.']],
  ['goal_completed', ['Meta conquistada! 🎉', 'Vocês alcançaram mais um objetivo financeiro.']],
  ['device_test', ['Teste do Ovinci', 'As notificações do Ovinci chegaram neste aparelho.']],
]);

const uuid = /^[\da-f]{8}-(?:[\da-f]{4}-){3}[\da-f]{12}$/i;
const provider = /^https:\/\/(?:fcm\.googleapis\.com|updates\.push\.services\.mozilla\.com|web\.push\.apple\.com|[a-z0-9-]+\.push\.apple\.com|[a-z0-9-]+\.notify\.windows\.com)\/[^\s#]+$/;
const chromiumStagingProvider = /^https:\/\/jmt17\.google\.com\/fcm\/send\/[A-Za-z0-9_:-]+$/;

async function authorized(request: Request, secret: string): Promise<boolean> {
  const presented = request.headers.get('authorization') ?? '';
  if (!secret || presented.length > 4096) return false;
  const encoder = new TextEncoder();
  const [actual, expected] = await Promise.all(
    [presented, 'Bearer ' + secret].map(async (credential) =>
      new Uint8Array(await crypto.subtle.digest('SHA-256', encoder.encode(credential)))),
  );
  let mismatch = 0;
  for (let i = 0; i < expected.length; i++) mismatch |= actual[i] ^ expected[i];
  return mismatch === 0;
}

function providerOutcome(error: unknown): Outcome {
  const status = (error as { statusCode?: number } | null)?.statusCode;
  if (status === 404 || status === 410) return 'expired';
  if (!status || status === 408 || status === 429 || status >= 500) return 'retry';
  return 'discarded';
}

function sendable(destination: Destination): boolean {
  return typeof destination.endpoint === 'string' && destination.endpoint.length <= 2048 &&
    (provider.test(destination.endpoint) || chromiumStagingProvider.test(destination.endpoint)) &&
    uuid.test(destination.installation_id) &&
    Boolean(destination.p256dh && destination.auth_secret);
}

async function processClaim(claim: Claim, rpc: Rpc, deliver: Deliver): Promise<Outcome> {
  if (!claim || !/^[1-9]\d{0,18}$/.test(claim.event_id) ||
    !uuid.test(claim.subscription_id) || !uuid.test(claim.claim_id)) {
    throw Error('Invalid claim');
  }
  const params = {
    p_event_id: claim.event_id, p_subscription_id: claim.subscription_id, p_claim_id: claim.claim_id,
  };
  let result: Outcome = 'retry';
  try {
    const authorized = await rpc('authorize_push_delivery', params);
    if (authorized.error || !Array.isArray(authorized.data)) throw Error('Authorization unavailable');
    const destination = authorized.data[0] as Destination | undefined;
    const message = destination && messages.get(destination.kind);
    if (!destination || !message || !sendable(destination)) {
      result = 'discarded';
    } else if (destination.vapid_public_key && destination.vapid_private_key) {
      try {
        await deliver(destination, {
          eventId: claim.event_id, installationId: destination.installation_id,
          title: message[0], body: message[1],
        });
        result = 'accepted';
      } catch (error) {
        result = providerOutcome(error);
      }
    }
  } catch {
    // Leave the delivery eligible for a bounded retry on temporary database failures.
  }
  const completion = await rpc('finish_push_delivery', { ...params, p_result: result });
  if (completion.error) throw Error('Completion failed');
  return result;
}

export async function dispatchFamilyPush(
  request: Request, secret: string, rpc: Rpc, deliver: Deliver,
): Promise<Response> {
  if (request.method !== 'POST') return new Response(null, { status: 405 });
  if (!await authorized(request, secret)) return new Response(null, { status: 401 });

  try {
    const { data, error } = await rpc('claim_push_deliveries', { p_limit: 16 });
    if (error || !Array.isArray(data) || data.length > 16) throw Error('Claim failed');
    const totals = { claimed: data.length, accepted: 0, retry: 0, discarded: 0, expired: 0, failures: 0 };
    for (let offset = 0; offset < data.length; offset += 4) {
      const results = await Promise.allSettled(
        (data.slice(offset, offset + 4) as Claim[]).map((claim) => processClaim(claim, rpc, deliver)),
      );
      for (const result of results) {
        if (result.status === 'fulfilled') totals[result.value]++;
        else totals.failures++;
      }
    }
    // Retention housekeeping is independent from delivery.
    try {
      const cleanup = await rpc('prune_push_delivery_log', {});
      if (cleanup.error) totals.failures++;
    } catch {
      totals.failures++;
    }
    return Response.json(totals, { status: totals.failures ? 502 : 200 });
  } catch {
    return new Response(null, { status: 500 });
  }
}
