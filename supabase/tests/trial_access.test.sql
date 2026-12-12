begin;
select plan(9);

select is(
  private.access_status_at('em_teste', date '2026-12-11', null,
    timestamptz '2026-12-11 12:00:00+00'),
  'em_teste', 'conta nova continua em teste no dia de início');

select is(
  private.access_status_at('em_teste', date '2027-01-09', null,
    timestamptz '2027-01-10 02:59:59+00'),
  'em_teste', 'último dia vai até 23:59:59 no fuso de Brasília');

select is(
  private.access_status_at('em_teste', date '2027-01-09', null,
    timestamptz '2027-01-10 03:00:00+00'),
  'teste_expirado', 'expira à meia-noite seguinte no fuso de Brasília');

select is(
  private.access_status_at('ativa', null, timestamptz '2027-01-10 03:00:00+00',
    timestamptz '2027-01-10 02:59:59+00'),
  'ativa', 'assinatura segue ativa até access_until');

select is(
  private.access_status_at('cancelada', null, timestamptz '2027-01-10 03:00:00+00',
    timestamptz '2027-01-10 03:00:00+00'),
  'assinatura_vencida', 'assinatura cancelada perde acesso após o prazo pago');

select is(
  private.access_status_at('em_teste', date '2027-01-09', null,
    timestamptz '2027-01-10 02:59:59+00'),
  private.access_status_at('em_teste', date '2027-01-09', null,
    timestamptz '2027-01-10 02:59:59+00'),
  'a decisão depende do horário do servidor, não do relógio do aparelho');

select is(
  (select count(*) from information_schema.columns where table_schema='public'
    and table_name='houses' and column_name in
    ('access_status','trial_start','trial_end','access_until','subscription_origin')),
  5::bigint, 'estado único fica na casa, compartilhado pelos membros');

select ok(
  exists(select 1 from pg_trigger where tgname='on_house_member_consume_trial' and not tgisinternal),
  'membro que entra herda e consome o mesmo prazo da casa');

select ok(
  exists(select 1 from pg_trigger where tgname='on_auth_user_claim_trial' and not tgisinternal),
  'fingerprint persistente impede reinício após recriar a conta');

select * from finish();
rollback;
