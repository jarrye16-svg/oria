import assert from "node:assert/strict";
import { type Deliver, dispatchFamilyPush, type Rpc } from "./delivery.ts";

const claim = {
  event_id: "9223372036854775807",
  subscription_id: "10000000-0000-0000-0000-000000000001",
  claim_id: "20000000-0000-0000-0000-000000000001",
};
const destination = {
  kind: "goal_completed",
  installation_id: "30000000-0000-0000-0000-000000000001",
  endpoint: "https://fcm.googleapis.com/fictitious",
  p256dh: "fixture",
  auth_secret: "fixture",
  vapid_public_key: "fixture",
  vapid_private_key: "fixture",
  name: "Nome da pessoa",
  amount: 350,
};
const request = (credential?: string) =>
  new Request("https://oria.example/push", {
    method: "POST",
    headers: credential ? { authorization: "Bearer " + credential } : {},
  });

function fixture(data: unknown = [destination]) {
  const calls: Array<[string, Record<string, unknown>]> = [];
  const rpc: Rpc = (name, params) => {
    calls.push([name, params]);
    const result = name === "claim_push_deliveries"
      ? [claim]
      : name === "authorize_push_delivery" ? data : null;
    return Promise.resolve({ data: result, error: null });
  };
  return { rpc, calls };
}

Deno.test("delivery rejects anonymous and normal credentials without accessing storage", async () => {
  const { rpc, calls } = fixture();
  const deliver: Deliver = () => Promise.reject(Error("unexpected"));
  for (const token of [undefined, "user-session", "invalid", "service-key-extra"]) {
    const response = await dispatchFamilyPush(request(token), "service-key", rpc, deliver);
    assert.equal(response.status, 401);
  }
  assert.deepEqual(calls, []);
});

Deno.test("authorized push sends only the agreed privacy-safe payload", async () => {
  const { rpc, calls } = fixture();
  const response = await dispatchFamilyPush(request("service-key"), "service-key", rpc, (_, body) => {
    assert.deepEqual(body, {
      eventId: claim.event_id,
      installationId: destination.installation_id,
      title: "Meta conquistada! 🎉",
      body: "Vocês alcançaram mais um objetivo financeiro.",
    });
    return Promise.resolve();
  });
  assert.equal(response.status, 200);
  assert.equal((await response.json()).accepted, 1);
  assert.equal(calls[2][1].p_result, "accepted");
});

Deno.test("revoked or invalid destination is discarded without contacting a provider", async () => {
  for (const data of [
    [],
    [{ ...destination, endpoint: "https://fcm.googleapis.com.example/endpoint" }],
    [{ ...destination, endpoint: "https://jmt17.google.com/fcm/send/fixture?redirect=1" }],
    [{ ...destination, endpoint: "https://jmt17.google.com.example/fcm/send/fixture" }],
    [{ ...destination, endpoint: "https://jmt17.google.com/log" }],
  ]) {
    const { rpc, calls } = fixture(data);
    const response = await dispatchFamilyPush(request("service-key"), "service-key", rpc, () => {
      assert.fail("provider called");
    });
    assert.equal((await response.json()).discarded, 1);
    assert.equal(calls[2][1].p_result, "discarded");
  }
});

Deno.test("Chromium staging subscriptions reach the specified Google endpoint", async () => {
  const endpoint = "https://jmt17.google.com/fcm/send/device:fixture-01";
  const { rpc, calls } = fixture([{ ...destination, endpoint }]);
  const response = await dispatchFamilyPush(request("service-key"), "service-key", rpc, (target) => {
    assert.equal(target.endpoint, endpoint);
    return Promise.resolve();
  });
  assert.equal((await response.json()).accepted, 1);
  assert.equal(calls[2][1].p_result, "accepted");
});

Deno.test("provider failures are classified per device", async () => {
  for (const [statusCode, expected] of [
    [404, "expired"], [410, "expired"], [429, "retry"], [503, "retry"],
    [408, "retry"], [undefined, "retry"], [400, "discarded"],
  ] as const) {
    const { rpc, calls } = fixture();
    const response = await dispatchFamilyPush(
      request("service-key"), "service-key", rpc,
      () => Promise.reject({ statusCode }),
    );
    assert.equal((await response.json())[expected], 1);
    assert.equal(calls[2][1].p_result, expected);
  }
});

Deno.test("an unavailable signing key is retried without contacting a provider", async () => {
  const { rpc, calls } = fixture([{ ...destination, vapid_private_key: null }]);
  const response = await dispatchFamilyPush(request("service-key"), "service-key", rpc, () => {
    assert.fail("provider called without a signing key");
  });
  assert.equal((await response.json()).retry, 1);
  assert.equal(calls[2][1].p_result, "retry");
});
