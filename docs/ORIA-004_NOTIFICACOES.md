# ORIA-004 · Notificações da casa

## Diagnóstico e mudança

A versão anterior mostrava duas ações em Ajustes e não confirmava o registro no servidor. O envio original dependia de um callback assinado e registrava o resultado por evento, sem distinguir cada aparelho ou recuperar falhas transitórias. Uma leitura agregada da produção encontrou uma inscrição, oito eventos na janela consultada e oito marcados como concluídos. Esse indicador não comprovava aceitação no provedor nem chegada ao aparelho. A leitura também confirmou que o endurecimento local do despachante ainda não estava aplicado.

Na versão local, o switch reflete a permissão do navegador, a inscrição do aparelho e o vínculo com a conta no Supabase. O teste usa a mesma fila das movimentações, com destino restrito ao aparelho que o solicitou. Desligar retira o consentimento do worker, cancela a inscrição no navegador e revoga o vínculo no servidor. Uma falha de sincronização aparece em Ajustes e é tratada ao reabrir a tela. A troca de conta invalida o consentimento local anterior. A assinatura é renovada ao reabrir Ajustes, quando necessário.

A alteração financeira e a fila usam a mesma transação. O servidor retira da fila os envios já confirmados no banco, valida novamente o membro e o recurso e faz o envio em segundo plano. A fila tem uma entrega por evento e aparelho. Falhas temporárias têm até três tentativas e a fila deixa de enviar eventos com mais de dez minutos. Destinos que respondem 404 ou 410 são revogados. O histórico interno desta versão fica sete dias. O nome da pessoa, os valores e os dados bancários ficam fora do push. O clique abre a Home autenticada.

## Acesso

- As operações de registro, estado, revogação e solicitação de teste exigem sessão da conta. O teste confirma a associação à casa e o vínculo com o aparelho. Limite de um por minuto e cinco por dia UTC por conta.
- Os limites das movimentações são 80 eventos por casa, 20 por usuário destinatário, 8 por destinatário em cada casa e 30 por autor, por dia de Brasília. Cada conta pode vincular até dez aparelhos. O excedente não cria entregas.
- As funções de leitura de destinos e confirmação ficam restritas ao servidor. O POST exige a credencial de servidor e cada tentativa usa uma reserva temporária vinculada ao evento e ao aparelho. O callback assinado anterior perde acesso.
- As tabelas de entrega e de teste ficam no esquema privado, com RLS e sem acesso direto pelos papéis da aplicação. As tabelas financeiras continuam com as regras atuais. Uma remoção posterior à aceitação do provedor não recolhe uma notificação já aceita. Uma retransmissão após resposta ambígua usa o mesmo identificador e a mesma etiqueta visual.
- O fluxo cobre criação, edição e exclusão de lançamentos, criação de cartão e de meta, aporte, retirada e conquista. O aporte que cruza o objetivo gera apenas a conquista. Se a pessoa sacar e voltar a cruzar o objetivo, é uma nova conquista. A exclusão usa a visibilidade na hora da exclusão, pois o recurso já não existe na entrega.

## Arquivos

- Ajustes e sessão em `lib/widgets/push_device_settings.dart`, `lib/screens/settings_screen.dart`, `lib/screens/shell_screen.dart`, `lib/screens/auth_gate.dart`, `lib/services/auth_service.dart` e `lib/services/push_notification_*.dart`.
- Inscrição e worker Web em `web/oria_push.js`, `web/push/push-sw.js` e `web/index.html`.
- Banco em `supabase/migrations/20261214031710_oria_004_device_push_delivery.sql`, com dependência em `20261213070059_family_push_delivery_hardening.sql`.
- Edge em `supabase/functions/family-push/index.ts` e `delivery.ts`. O agendamento de produção usa `supabase/migrations/20261214040400_oria_004_managed_push_scheduler.sql` e `supabase/functions/family-push-tick/index.ts`.
- Testes em `test/push_device_settings_test.dart`, `supabase/functions/family-push/delivery_test.ts` e `supabase/tests/oria_004_push_smoke.mjs`.

## Compatibilidade e homologação

Na homologação local, passaram 109 testes Flutter e 5 testes do worker. O build Web compilou com configuração fictícia. O `flutter analyze --no-pub` apontou zero erros, um aviso anterior de importação não utilizada em `shell_screen.dart` e 181 apontamentos informativos.

O teste SQL executou as migrations do despachante no PostgreSQL local via PGlite. Cobriu as nove mensagens, membros A/B/C, dois aparelhos, revogação, recurso privado, rollback transacional, reserva de entrega, limites e privilégios. Os testes Deno cobriram a autorização da rota, a classificação de respostas do provedor e o conteúdo do payload.

O Chrome de teste registrou uma inscrição. O FCM devolveu HTTP 410 na primeira tentativa. Em um perfil novo, uma despesa fictícia de A entrou na fila SQL, o worker autorizou uma entrega para B, o FCM devolveu HTTP 201 e o Chrome de teste registrou a notificação “Nova despesa”. O mesmo fluxo no Edge recebeu HTTP 201 do Windows Push Notification Services e exibiu a notificação. Em cada rodada bem-sucedida, o worker contabilizou uma entrega aceita e zero falhas. Simulações separadas nos dois navegadores confirmaram o descarte de uma mensagem com instalação divergente e de mensagens após a retirada do consentimento. Os ensaios usaram origem local, chaves descartáveis, dados fictícios e perfis isolados.

Para reproduzir a suíte local, use `flutter test --no-pub`, `deno test supabase/functions/family-push/delivery_test.ts` e `deno check supabase/functions/family-push/index.ts`. Instale `@electric-sql/pglite@0.6.3` em um diretório de teste e passe o caminho de `@electric-sql/pglite/dist/index.js` a `node supabase/tests/oria_004_push_smoke.mjs`. O script cria um banco em memória.

| Plataforma | Comportamento esperado | Validação física nesta entrega |
| --- | --- | --- |
| Chrome e Edge no desktop | Origem segura e autorização do navegador | Push real nos dois navegadores, em perfis de teste locais |
| Firefox no desktop | Origem segura e autorização do navegador | Pendente |
| Android → PWA/Web | Navegador com Push API, sujeito à permissão do sistema | Pendente |
| Safari macOS | Depende da versão e das permissões de notificações | Pendente |
| iPhone/iPad com iOS/iPadOS 16.4 ou posterior | Adicionar à Tela de Início e abrir pelo ícone antes de ativar | Pendente |
| Android/iOS nativos | Este escopo cobre a versão Web/PWA | Fora desta etapa |

Referências de plataforma: [WebKit](https://webkit.org/blog/13878/web-push-for-web-apps-on-ios-and-ipados/), [MDN](https://developer.mozilla.org/en-US/docs/Web/API/PushManager/subscribe), [Flutter Web](https://docs.flutter.dev/platform-integration/web/faq) e [Supabase Edge Functions](https://supabase.com/docs/guides/functions).

Em um projeto isolado, cadastre A e B na mesma casa e C em outra. Ative A, dois aparelhos de B e um de C. Envie o teste de um dos aparelhos de B e confira os dois. Depois crie e altere uma despesa como A e confira o push genérico apenas em B. Repita com app aberto, em segundo plano, fechado e tela bloqueada. Desligue um aparelho de B, repita e confira somente o outro. No iPhone/iPad, teste também fora da Tela de Início e com permissão negada. Teste a troca de conta no mesmo dispositivo. Registre os horários e resultados sem copiar valores, endpoints ou segredos. Uma resposta HTTP de sucesso do provedor e a notificação vista no aparelho devem ser registradas como duas evidências.

## Publicação e recuperação

1. Confirme que o ambiente é de homologação. Para produção, aguarde autorização explícita. Preserve o artefato atual do S20 FE, a versão anterior da Edge Function, as definições SQL e as permissões atuais. Verifique o backup antes da troca.
2. Pare o despachante anterior. Aplique em conjunto e nesta ordem as migrations de endurecimento e ORIA-004 que estiverem faltando. Compare o histórico do projeto antes de aplicar qualquer outra migration e mantenha as implementações pendentes de IA, alertas de atenção e Raio-X desativadas.
3. Publique as duas Edge Functions e registre o trabalho `oria-004-family-push` no Supabase Cron, uma vez por minuto. O GET de `family-push` exige sessão validada e retorna apenas a chave VAPID pública. O POST aceita somente a credencial de servidor, que permanece no runtime gerenciado do Supabase. A função `family-push-tick` aceita somente o aviso assinado de uso único que o banco emite e obtém autorização de entrega dentro do Supabase. Se a homologação ainda não tiver VAPID, gere um par descartável e provisione pelo RPC administrativo antes de testar. Use a chave privada somente no Vault.
4. Gere o Flutter Web com `tool/build_production_web.ps1`, usando as credenciais públicas do ambiente de destino. Publique o artefato de forma atômica e valide em sessão limpa. Inscrições da versão antiga precisam ser ativadas de novo uma vez para se vincularem à instalação.
5. Se a versão falhar, pare o novo despachante, restaure o build anterior pelo mecanismo de rollback do S20 FE e mantenha as permissões restritas. Revisar separadamente qualquer reversão SQL, comparando as definições salvas. Evite reabrir a rota antiga, restaurar permissões de usuário comum ou reprocessar o estoque antigo. A fila nova pode permanecer isolada até a recuperação.

Ambiente do Flutter: `SUPABASE_URL` e `SUPABASE_ANON_KEY` com chave pública. Ambiente da Edge: `SUPABASE_URL`, `SUPABASE_PUBLISHABLE_KEY` ou `SUPABASE_ANON_KEY`, e `SUPABASE_SERVICE_ROLE_KEY` fornecida pelo Supabase.

## Publicação de 14/12/2026

O S20 FE confirmou `oria-004-web-20261214`. O backup anterior permanece no servidor em `~/oria/staging/oria-004-antes-20261214.tar.gz`. As alterações do banco foram aplicadas e as duas funções Edge publicadas. Chamadas anônimas às duas rotas retornaram HTTP 401 e o acesso público ao esquema técnico retornou HTTP 406. O primeiro ciclo automático do Cron consumiu um aviso de uso único e concluiu com HTTP 204. O ciclo verificou o despachante sem destinatários pendentes. A API pública não expõe a fila do pg_net. Permissões herdadas de leitura das tabelas internas do pg_net permaneceram no PostgreSQL, por isso a fila leva somente uma assinatura de uso único com validade curta, sem a chave administrativa. A entrega em aparelhos físicos de clientes ainda depende de validação.

Os hashes dos seis arquivos da implantação conferiram na origem e no HTTPS público. O Chrome abriu a tela de login em um contexto novo, sem sessão anterior. Os dois primeiros ciclos do Cron retornaram HTTP 204. A revisão automática bloqueou a execução manual adicional em produção pelo risco de entregar notificações a aparelhos reais. A verificação de produção observou apenas os ciclos originalmente agendados.

## Correção do registro no Chromium

O endereço legado `https://jmt17.google.com/fcm/send/…` já existia em uma inscrição do projeto, mas a regra inicial só aceitou o endereço de produção do FCM, entre outros provedores. A migration `20261214150000_oria_004_chromium_push_endpoint.sql` e a versão 3 do worker passaram a aceitar apenas o caminho de inscrição oficial nesse host adicional. A verificação no banco confirmou que o registro legado agora passa na validação e que caminhos diferentes ou domínios semelhantes continuam bloqueados. Passaram seis testes Deno e a suíte SQL local, incluindo registro antes e depois da migration.
