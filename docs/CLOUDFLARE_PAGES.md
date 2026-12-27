# Hospedagem no Cloudflare Pages

O frontend web é compilado e servido pelo Cloudflare Pages a partir deste
repositório. Dados, autenticação e Edge Functions continuam no Supabase.

```txt
GitHub (main) -> Cloudflare Pages -> https://ovinci.bravuni.dev/oria/ -> Supabase
```

## Configuração do projeto

| Campo | Valor |
| --- | --- |
| Branch de produção | `main` |
| Framework preset | None |
| Comando de build | `bash tool/cloudflare_pages/build.sh` |
| Diretório de saída | `build/pages` |
| Diretório raiz | (vazio) |
| Variáveis no painel | nenhuma obrigatória |

A URL e a chave publicável do Supabase vêm de
`tool/cloudflare_pages/public_config.sh`. `SUPABASE_URL` e `SUPABASE_ANON_KEY` no
painel têm prioridade. Nunca use `service_role` nem `sb_secret`.

O script instala o Flutter 3.50.1, confere a configuração, roda análise, regras
financeiras e testes, compila com base `/oria/` e recusa bundle sem a
configuração pública ou com chave privilegiada. Se algo falhar, a versão
publicada anterior continua no ar.

## Endereços

O endereço principal é `ovinci.bravuni.dev`. `oria.bravuni.dev` serve o mesmo app e
deve continuar ativo: sessões, PWAs instalados e notificações pertencem ao endereço
em que foram criados e não passam para o outro. Os dois precisam estar em Redirect
URLs no Supabase Auth.

## Caminhos

- O app continua em `/oria/`. Isso preserva convites, PWAs instalados, sessões e
  inscrições de notificação (escopo `/oria/push/`).
- `/` redireciona para `/oria/` (`tool/cloudflare_pages/_redirects`).
- Rotas inexistentes devolvem o app (SPA).
- `tool/cloudflare_pages/_headers` repete as regras de cache do servidor
  anterior e tira os endereços `*.pages.dev` dos buscadores.

## Previews

Outros branches geram um endereço `*.pages.dev`. Eles usam o **mesmo Supabase de
produção**: teste só com conta de teste. O login com Google e os links de
redefinição de senha só voltam para endereços autorizados no Supabase Auth, e os
`*.pages.dev` não estão. Teste esses dois no domínio oficial.

## Rollback

1. **Versão com problema:** no projeto do Pages, em Deployments, escolha a
   publicação anterior e use *Rollback to this deployment*.
2. **Problema no Pages:** remova `oria.bravuni.dev` dos domínios do projeto e
   recrie o registro `oria` (proxied) apontando para o túnel `oria`. O destino
   exato está em `SRV-ORIA.md` (arquivo local). O servidor precisa estar ligado.

Mantenha o túnel `oria` e o servidor anterior intactos até a homologação final.
