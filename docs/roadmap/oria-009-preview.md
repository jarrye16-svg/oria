# ORIA-009 · Oria Preview

O Preview tem entrada Flutter própria, identificação permanente, manifesto instalável, pasta `/oria-preview/`, sessão e preferências próprias e um service worker com cache restrito a essa pasta.

## Desenvolvimento

1. Na branch `develop`, rode `flutter pub get`.
2. Rode `dart tool/build_preview.dart --mock`.
3. Sirva `build/oria-preview` sob `/oria-preview/` em um servidor HTTP ligado a `127.0.0.1`. O build abre a Família Aurora fictícia. A autenticação é simulada, a versão local rejeita gravações e o Web Push está indisponível nesse modo.
4. Confira a versão e o modo em `preview-info.json`. A variável opcional `ORIA_PREVIEW_COMMIT` exibe o commit do build.

## Homologação integrada

- Use um projeto Supabase próprio, vazio, com credenciais próprias. As variáveis de build são `ORIA_PREVIEW_PROJECT_REF`, `ORIA_PREVIEW_SUPABASE_URL` e `ORIA_PREVIEW_SUPABASE_PUBLIC_KEY`. O build valida o formato, exclui a referência de produção e usa o Auth do destino para conferir a chave pública.
- Configure o endereço do Preview no Supabase Auth e restrinja os redirecionamentos ao Preview. Crie contas de teste exclusivas e use dados fictícios.
- As migrations históricas contêm três destinos de produção. Antes da primeira execução, gere localmente a sequência com `dart tool/prepare_preview_migrations.dart <referência-do-preview>` e revise as funções Edge. A ferramenta substitui os destinos históricos e gera uma cópia em `build/` sem executar SQL. Mantenha o cron e as integrações de envio desligados até testar o isolamento.
- O repositório auxiliar é `jarrye16-svg/oria-preview`. Ele usa o [workflow de publicação](oria-preview-pages.yml) na branch de infraestrutura, com Pages configurado para GitHub Actions. O build lê `develop` e apenas o job de publicação tem permissões de Pages.
- Após a primeira publicação, confirme login com contas fictícias, permissões por espaço, ausência de conexões de produção, atualização de cache e instalação em Android e iPhone reais.

## Rollback

Preserve o artefato da última execução aprovada com o SHA de `preview-info.json`. Para voltar, publique esse artefato pelo repositório auxiliar e confira pelo HTTPS o SHA e a inicialização em perfil limpo. Alterações de banco exigem plano de reversão próprio em homologação.

## Estado atual

A URL do Preview é https://jarrye16-svg.github.io/oria-preview/. Enquanto as três variáveis exclusivas do backend estiverem vazias, a publicação usa dados fictícios. A configuração parcial bloqueia o build. Banco dedicado, login integrado e push isolado aguardam provisionamento e testes.
