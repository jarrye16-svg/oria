# Etapa 0 · Auditoria do Oria

Auditoria de 14/12/2026, horário de Brasília. O código de desenvolvimento foi separado em uma worktree na branch `develop`.

## Referência de produção

A URL pública redirecionou para `/oria/` e respondeu HTTP 200. O SHA-256 de `main.dart.js` público foi `a1f679f1d591fdb92f786b0143913abc1c8885ccf14209a1bdfe93f97d3376ef`, igual ao pacote local da publicação `oria-tema-horario-ui-20261214`. A versão do pacote é `0.10.0+2`. O commit `8900088` é a base do build local, que incluiu alterações de trabalho. A `main` remota estava em `0031e40`, ancestral da base local. A árvore completa em produção e os serviços internos do telefone não foram consultados por SSH.

O remoto tinha 34 branches e não tinha `develop`. A branch `feature/multi-house-selection` contém trabalho anterior de múltiplas casas. Os PRs abertos identificados foram #49 (auditoria móvel), #46 (privacidade), #42 (URLs), #39 (barra de status) e #5 (aportes). As alterações correspondentes devem ser conferidas pelo conteúdo antes de reaproveitar commits. A URL desejada para o Preview respondeu 404.

## Arquitetura e decisões existentes

| Área | Estado observado |
| --- | --- |
| Flutter e Design System | Flutter 3.50.1 no GitHub Actions. Layout em `ShellScreen`, componentes em `lib/widgets` e tokens em `lib/app/theme.dart`. Temas persistidos no aparelho e modo Automático por horário. |
| ORIA-001 e ORIA-002 | Início/Mês têm Novo lançamento. Cartões tem Novo Cartão, com fluxo de cadastro e arte por emissor. |
| ORIA-003 | Porquinhos já têm resumo, progresso, aporte, retirada, histórico e celebração. |
| ORIA-004 | Web Push usa service worker separado, vínculo de aparelho, outbox, limites e despachante. A experiência pública foi validada no iPhone na rodada anterior. O botão de teste foi retirado da interface. |
| Conta e espaços | Supabase Auth e `profiles` separam identidade de `houses` e `house_members`. A associação existente suporta seleção de múltiplas casas. A matriz ampliada de papéis e o histórico exigem auditoria da ORIA-006. |
| Financeiro | `entries`, `entry_groups`, `financial_cards`, `goals` e `goal_movements` sustentam Mês, Cartões, Porquinhos e Análise. Divisão parcial no assistente deve ser comparada ao modelo de acordos. |
| Supabase | Consulta somente de metadados confirmou RLS em casas, membros, perfis, lançamentos, cartões, metas, movimentações e tabelas de entrega. Os resultados descrevem a presença das políticas, não substituem testes por papel e espaço em homologação. |
| Web/PWA | Manifesto, Flutter bootstrap, cache e worker de push são servidos por caminho. CSP, URLs de Auth e migrations antigas de push citam produção. São pontos de isolamento obrigatórios. |
| CI e publicação | O repositório principal já tem validação, Pages e Android Beta. O telefone recebe artefato de publicação separado. Oria Preview precisa publicar em um destino distinto. |
| Dependências externas | Supabase Auth/Postgres/Edge, GitHub Actions/Pages, provedores Web Push do navegador, Google Fonts/CanvasKit e Cloudflare na hospedagem atual. |

## Riscos e prioridades

- Há mudanças de produção que só existiam no workspace. A baseline de desenvolvimento reúne código e testes selecionados, preservando o workspace original e excluindo configurações locais.
- Migrations históricas de notificações incluem destinos e segredo de assinatura de produção por referência no Vault. A execução em homologação exige revisão da sequência e remoção dos destinos fixos antes de habilitar qualquer envio.
- A avaliação por casa está pausada em produção. A ORIA-007 deve tratar a licença individual sem ativar cobrança nem reutilizar a elegibilidade por casa como regra comercial.
- Valores de lançamentos usam valores numéricos no modelo Flutter. Os futuros acordos devem usar centavos inteiros, arredondamento determinístico e histórico por competência.
- Não foi identificado um projeto Supabase de Preview ativo. A organização de destino deve ser indicada antes da criação. Docker não está operacional neste PC. O fallback inicial usa dados locais fictícios.
- A CLI do GitHub não tem sessão autenticada para criar o repositório auxiliar. A integração permitiu consultar os PRs. A saída pública do Preview permanece pendente de acesso ao destino.

## Proteção da produção

Verificações realizadas: HTTPS público, SHA-256 de um arquivo publicado, referências remotas e metadados de RLS. Durante esta etapa não houve publicação, mudança na \`main\`, escrita no S20 FE, alterações no Supabase de produção, DNS ou hospedagem. Não foram consultados dados financeiros nem executados workflows de produção.
