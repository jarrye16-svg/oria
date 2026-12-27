# Hospedagem no Cloudflare Pages

O frontend web é compilado e servido pelo Cloudflare Pages a partir deste
repositório. Dados, autenticação e Edge Functions continuam no Supabase.

```txt
GitHub (main) -> Cloudflare Pages -> https://oria.bravuni.dev/oria/ -> Supabase
```

## Configuração do projeto

| Campo | Valor |
| --- | --- |
| Branch de produção | `main` |
| Framework preset | None |
| Comando de build | `bash tool/cloudflare_pages/build.sh` |
| Diretório de saída | `build/pages` |
| Diretório raiz | (vazio) |
| `SUPABASE_URL` | URL do projeto Supabase |
| `SUPABASE_ANON_KEY` | chave publicável (`sb_publishable_...`), nunca `service_role`/`sb_secret` |

O script instala o Flutter 3.50.1, confere as variáveis, roda análise, regras
financeiras e testes, compila com base `/oria/` e recusa bundle sem a
configuração pública ou com chave privilegiada. Se algo falhar, a versão
publicada anterior continua no ar.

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
redefinição de senha voltam para `oria.bravuni.dev`, porque só esse endereço
está autorizado no Supabase Auth. Teste esses dois no domínio oficial.

## Rollback

1. **Versão com problema:** no projeto do Pages, em Deployments, escolha a
   publicação anterior e use *Rollback to this deployment*.
2. **Problema no Pages:** remova `oria.bravuni.dev` dos domínios do projeto e
   recrie o CNAME `oria` (proxied) para o túnel do servidor anterior. O destino
   exato está em `SRV-ORIA.md` (arquivo local). O servidor precisa estar ligado.

O túnel do servidor anterior também atende outro site. Não o exclua nem desligue
o aparelho por causa desta migração.
