import assert from 'node:assert/strict';
import {readFile} from 'node:fs/promises';
import {pathToFileURL} from 'node:url';

const pglitePath = process.argv[2];
if (!pglitePath) throw Error('Passe o caminho de @electric-sql/pglite/dist/index.js');
const { PGlite } = await import(pathToFileURL(pglitePath).href);
const db = new PGlite();
const migration = name => readFile(new URL(`../migrations/${name}`, import.meta.url), 'utf8');
const base = await migration('20261211170453_20261211121500_family_push_notifications.sql');
const goals = await migration('0020_financial_integrity.sql');
const hardening = await migration('20261213070059_family_push_delivery_hardening.sql');
const delivery = await migration('20261214031710_oria_004_device_push_delivery.sql');
const chromiumEndpoint = await migration('20261214150000_oria_004_chromium_push_endpoint.sql');

await db.exec(`
  create role anon;
  create role authenticated;
  create role service_role;
  create schema auth;
  create schema private;
  create schema vault;
  create table auth.users(id uuid primary key);
  create function auth.uid() returns uuid language sql stable as
    'select nullif(current_setting(''request.jwt.claim.sub'', true), '''')::uuid';
  create table public.houses(id uuid primary key);
  create table public.house_members(house_id uuid, user_id uuid, status text);
  create function public.is_house_member(p_house_id uuid) returns boolean language sql stable as
    'select exists(select 1 from public.house_members where house_id=p_house_id and user_id=auth.uid() and status=''active'')';
  create table public.entries(id uuid primary key default gen_random_uuid(), house_id uuid,
    type text, status text default 'pending', amount numeric default 40, goal_id uuid,
    is_private boolean not null default false, updated_at timestamptz default now());
  create table public.financial_cards(id uuid primary key default gen_random_uuid(), house_id uuid,
    visibility text default 'shared');
  create table public.goals(id uuid primary key default gen_random_uuid(), house_id uuid,
    current_amount numeric default 0, target_amount numeric default 100, updated_at timestamptz default now());
  create table public.goal_movements(id uuid primary key default gen_random_uuid(),
    house_id uuid, goal_id uuid, entry_id uuid, kind text, amount numeric);
  create table vault.decrypted_secrets(id uuid primary key,decrypted_secret text);
  create function public.get_or_create_web_push_key(text,text) returns text language sql as 'select $1';
  create function public.get_push_event_for_delivery(bigint,text) returns text language sql as 'select $2';
  create function public.get_web_push_private_key(bigint,text) returns text language sql as 'select $2';
  create function public.mark_push_event_delivered(bigint,text) returns text language sql as 'select $2';
  create function public.remove_dead_push_subscription(bigint,text,text) returns text language sql as 'select $2';
`);
await db.exec(base.slice(base.indexOf('create table if not exists public.push_subscriptions'),
  base.indexOf('create or replace function public.remove_push_subscription')));
await db.exec(goals.slice(goals.indexOf('create or replace function public.apply_goal_movement'),
  goals.indexOf('create or replace function public.sync_entry_goal_movement')));
await db.exec(hardening);
await db.exec(base.slice(base.indexOf('drop trigger if exists notify_family_entry_changes')));
await db.exec(delivery);

const id = n => `12300000-0000-0000-0000-${String(n).padStart(12, '0')}`;
const [a,b,c,h1,h2,deviceA,deviceB,deviceB2,deviceC,secret] = Array.from({length:10}, (_, i) => id(i+1));
const config = [a,b,c].map(x => `('${x}')`).join(',');
await db.exec(`
  insert into auth.users values ${config};
  insert into public.houses values ('${h1}'),('${h2}');
  insert into public.house_members values ('${h1}','${a}','active'),
    ('${h1}','${b}','active'),('${h2}','${c}','active');
  insert into vault.decrypted_secrets values ('${secret}','fixture-private-key');
  insert into private.web_push_config(public_key,private_secret_id)
    values ('fixture-public-key','${secret}');
`);
const query = async (sql, args = []) => (await db.query(sql, args)).rows;
const val = async (sql, args = []) => (await query(sql, args))[0]?.value;
const signIn = who => query("select set_config('request.jwt.claim.sub',$1,false)", [who]);
const endpoint = device => 'https://fcm.googleapis.com/fixture-' + device;
const register = (device, address = endpoint(device)) => query(
  'select public.register_push_device($1,$2,$3,$4)', [device,address,'a'.repeat(87),'b'.repeat(22)]);
const requestTest = (house, device) => val('select public.request_push_device_test($1,$2,$3) as value',
  [house,device,endpoint(device)]);

for (const [who, devices] of [[a,[deviceA]],[b,[deviceB,deviceB2]],[c,[deviceC]]]) {
  await signIn(who);
  for (const device of devices) await register(device);
}
const chromium = 'https://jmt17.google.com/fcm/send/device:fixture-01';
await assert.rejects(register(id(97), chromium), /inválido/);
await db.exec(chromiumEndpoint);
await register(id(97), chromium);
assert.equal(await val('select public.get_push_device_state($1,$2) as value', [id(97), chromium]), true);
await query('select public.remove_push_device($1)', [id(97)]);
for (const host of [
  'https://jmt17.google.com/log',
  'https://jmt17.google.com.example/fcm/send/fixture',
  'https://jmt17.google.com/fcm/send/fixture?redirect=1',
]) {
  await assert.rejects(register(id(97), host), /inválido/);
}
await assert.rejects(register(id(99), endpoint(deviceB)), /outro aparelho/);
await assert.rejects(register(id(98), 'https://fcm.googleapis.com.example/test'), /inválido/);
assert.equal(await val('select public.get_push_device_state($1,$2) as value',
  [deviceB,endpoint(deviceB)]), false);
await query('select public.remove_push_device($1)', [deviceB]);

await db.exec('set role anon');
await assert.rejects(query('select * from public.claim_push_deliveries(1)'), /permission denied/);
await assert.rejects(query('select public.request_push_device_test($1,$2,$3)', [h1,deviceB,endpoint(deviceB)]), /permission denied/);
await db.exec('reset role; set role authenticated');
await assert.rejects(query('select * from public.claim_push_deliveries(1)'), /permission denied/);
await assert.rejects(query('select * from public.push_subscriptions'), /permission denied/);
assert.equal(await val("select has_function_privilege('authenticated','public.authorize_push_delivery(bigint,uuid,uuid)','execute') as value"), false);
assert.equal(await val("select has_function_privilege('anon','public.finish_push_delivery(bigint,uuid,uuid,text)','execute') as value"), false);
await db.exec('reset role');
assert.equal(await val("select has_table_privilege('authenticated','private.family_push_deliveries','select') as value"), false);
assert.equal(await val("select relrowsecurity as value from pg_class where oid='private.family_push_tests'::regclass"), true);

await signIn(a);
const spend = await val("insert into public.entries(house_id,type) values ($1,'expense') returning id as value", [h1]);
const incoming = await val("insert into public.entries(house_id,type) values ($1,'income') returning id as value", [h1]);
await query("update public.entries set amount=30 where id=$1", [spend]);
await query("delete from public.entries where id=$1", [incoming]);
await query("insert into public.financial_cards(house_id) values ($1)", [h1]);
const goal = await val("insert into public.goals(house_id) values ($1) returning id as value", [h1]);
await query("insert into public.goal_movements(house_id,goal_id,kind,amount) values ($1,$2,'deposit',10)", [h1,goal]);
await query("insert into public.goal_movements(house_id,goal_id,kind,amount) values ($1,$2,'deposit',90)", [h1,goal]);
assert.equal(await val('select current_amount as value from public.goals where id=$1',[goal]), '100');
const events = await query('select kind,user_id,title,body from private.family_push_events order by id');
assert.deepEqual(events.map(row => row.kind), [
  'expense_created','income_created','entry_updated','entry_deleted',
  'card_created','goal_created','goal_deposit','goal_completed',
]);
assert.ok(events.every(row => row.user_id === b && row.title === '' && row.body === ''));
assert.equal(await val('select count(*)::int as value from private.family_push_deliveries'), 16);

await query("insert into public.goal_movements(house_id,goal_id,kind,amount) values ($1,$2,'withdraw',10)", [h1,goal]);
assert.equal(await val('select count(*)::int as value from private.family_push_events'),8);
await query("delete from private.family_push_daily_quota");
await query("insert into public.goal_movements(house_id,goal_id,kind,amount) values ($1,$2,'withdraw',1)", [h1,goal]);
assert.equal(await val('select kind as value from private.family_push_events order by id desc limit 1'),'goal_withdrawal');

await query("insert into public.entries(house_id,type,is_private) values ($1,'expense',true)", [h1]);
await query("insert into public.financial_cards(house_id,visibility) values ($1,'personal')", [h1]);
await db.exec('begin');
await query("insert into public.entries(house_id,type) values ($1,'expense')", [h1]);
assert.equal(await val('select count(*)::int as value from private.family_push_events'),10);
await db.exec('rollback');
assert.equal(await val('select count(*)::int as value from private.family_push_events'),9);

await signIn(b);
assert.equal(await requestTest(h2,deviceB),'unavailable');
assert.equal(await requestTest(h1,deviceA),'unavailable');
assert.equal(await requestTest(h1,deviceB),'queued');
assert.equal(await requestTest(h1,deviceB2),'limited');
assert.deepEqual(await query(`select s.installation_id from private.family_push_events e
  join private.family_push_deliveries d on d.event_id=e.id
  join public.push_subscriptions s on s.id=d.subscription_id where e.kind='device_test'`),
[{installation_id: deviceB}]);

await query("update public.entries set is_private=true where id=$1", [spend]);
const args = c => [c.event_id,c.subscription_id,c.claim_id];
await db.exec('set role service_role');
const first = await query('select * from public.claim_push_deliveries(16)');
assert.equal(first.length,16);
const concurrent = await query('select * from public.claim_push_deliveries(16)');
assert.equal(concurrent.length,3);
await db.exec('reset role');
const all = [...first,...concurrent];
assert.equal(new Set(all.map(c => c.event_id+'/'+c.subscription_id)).size,19);
assert.equal((await query('select * from public.authorize_push_delivery($1,$2,$3)',args(first[0]))).length,0);
const testEventId = await val("select id::text as value from private.family_push_events where kind='device_test'");
const testClaim = all.find(c => c.event_id===testEventId);
assert.equal((await query('select * from public.authorize_push_delivery($1,$2,$3)',args(testClaim)))[0].installation_id,deviceB);
assert.equal((await query('select * from public.authorize_push_delivery($1,$2,$3)',
  [testClaim.event_id,testClaim.subscription_id,id(90)])).length,0);

await query("update public.house_members set status='inactive' where user_id=$1", [b]);
assert.equal((await query('select * from public.authorize_push_delivery($1,$2,$3)',args(testClaim))).length,0);
await query("update public.house_members set status='active' where user_id=$1", [b]);
await query("select public.finish_push_delivery($1,$2,$3,'retry')", args(testClaim));
assert.equal((await query('select * from public.claim_push_deliveries(16)')).length,0);
for (let attempt=2;attempt<=3;attempt++) {
  await query("update private.family_push_deliveries set next_attempt_at=now() where event_id=$1", [testEventId]);
  const [claim] = await query('select * from public.claim_push_deliveries(1)');
  assert.equal(claim.event_id,testEventId);
  assert.notEqual(claim.claim_id,testClaim.claim_id);
  await query("select public.finish_push_delivery($1,$2,$3,'retry')", args(claim));
}
assert.equal(await val('select outcome as value from private.family_push_deliveries where event_id=$1', [testEventId]),'discarded');
await query("select public.finish_push_delivery($1,$2,$3,'accepted')", args(first[4]));
assert.equal(await val("select count(*)::int as value from private.family_push_deliveries where outcome='accepted'"),1);
await query("select public.finish_push_delivery($1,$2,$3,'expired')", args(first[5]));
assert.equal(await val('select count(*)::int as value from public.push_subscriptions where user_id=$1',[b]),1);
const remaining = await val('select installation_id as value from public.push_subscriptions where user_id=$1',[b]);
for (let requested=1; requested<5; requested++) {
  await query("update private.family_push_tests set last_requested_at=now()-interval '2 minutes' where user_id=$1", [b]);
  assert.equal(await requestTest(h1,remaining),'queued');
}
await query("update private.family_push_tests set last_requested_at=now()-interval '2 minutes' where user_id=$1", [b]);
assert.equal(await requestTest(h1,remaining),'limited');
await query('select public.remove_push_device($1)', [deviceB]);
await query('select public.remove_push_device($1)', [deviceB2]);
assert.equal(await val('select count(*)::int as value from private.family_push_deliveries'),0);
console.log('ORIA-004 SQL OK: eventos, 2 aparelhos, outra casa, remoção, privacidade, rollback, cotas, privilégios e retries.');
await db.close();
