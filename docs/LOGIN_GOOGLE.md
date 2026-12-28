# Login com a conta Google

O código já está pronto. O que falta é configurar três lugares, uma vez só:
o Google Cloud, o Supabase e o GitHub.

- Projeto Supabase do Oria: `hrfsphtwslcjnpvcwdxl`
- Endereço de retorno do Supabase: `https://hrfsphtwslcjnpvcwdxl.supabase.co/auth/v1/callback`
- Versão web: `https://ovinci.bravuni.dev/oria/`
- Pacote Android: `dev.bravuni.oria`

## 1. Google Cloud

Abra o [Google Cloud Console](https://console.cloud.google.com/). Se já criou
o projeto do Firebase, use o mesmo projeto.

### Tela de consentimento

Vá em **APIs e serviços → Tela de consentimento OAuth** (ou **Google Auth
Platform → Branding**) e preencha:

- Nome do app: `Oria`
- E-mail de suporte: o seu
- Tipo de usuário: **Externo**
- Escopos: só os básicos (`email`, `profile`, `openid`)

Depois **publique o app** em **Público-alvo → Publicar app**. Enquanto ele
estiver em "Teste", só os e-mails cadastrados como testadores conseguem
entrar.

### Credenciais

Crie as credenciais em **APIs e serviços → Credenciais → Criar credenciais →
ID do cliente OAuth**.

**Cliente "Aplicativo da Web"** (usado pela web e pelo Supabase):

- Nome: `Oria Web`
- Origens JavaScript autorizadas: `https://ovinci.bravuni.dev` e `https://oria.bravuni.dev`
- URIs de redirecionamento autorizados:
  `https://hrfsphtwslcjnpvcwdxl.supabase.co/auth/v1/callback`
- Guarde o **ID do cliente** e a **Chave secreta do cliente**.

**Cliente "Android"** (necessário para o botão funcionar no app instalado):

- Nome do pacote: `dev.bravuni.oria`
- Impressão digital SHA-1: é a da chave de assinatura criada no guia do
  Firebase. Para ver, rode no PowerShell, na pasta do `oria-upload.jks`:

```powershell
keytool -list -v -keystore oria-upload.jks -alias oria
```

Copie a linha `SHA1:`. Você não precisa guardar nada desse cliente: ele só
precisa existir.

## 2. Supabase

Abra o [painel do projeto Oria](https://supabase.com/dashboard/project/hrfsphtwslcjnpvcwdxl).

### Ativar o Google

Vá em **Authentication → Sign In / Providers → Google** e ligue a opção.

- **Client IDs**: o ID do cliente **Web**.
- **Client Secret**: a chave secreta do cliente **Web**.
- Salve.

### Endereços permitidos

Vá em **Authentication → URL Configuration**.

- **Site URL**: `https://ovinci.bravuni.dev/oria/`
- Em **Redirect URLs**, adicione `https://ovinci.bravuni.dev/oria/**` e
  `https://oria.bravuni.dev/oria/**`.
  Assim, links de convite (`?invite=...`) continuam funcionando depois do
  login.

## 3. GitHub

Em **Settings → Secrets and variables → Actions**, crie o segredo
`GOOGLE_WEB_CLIENT_ID` com o ID do cliente **Web**. Ele é usado no build do
app Android. A versão web não precisa dele.

## Como funciona

**Na web**, o botão "Continuar com o Google" leva para a página do Google e
volta para o Oria já logado.

**No app Android**, o botão abre o seletor de contas do próprio celular. Não
sai do app.

**Para quem já tem cadastro por e-mail e senha:** se entrar com o Google
usando o mesmo e-mail, o Supabase junta as duas formas de login na mesma
conta. A pessoa continua na mesma casa, com os mesmos dados.

**Para quem é novo:** a conta é criada na hora, com o nome vindo do Google.
Depois segue o fluxo normal de criar ou entrar numa casa.

## Se der erro

| Mensagem ou sintoma | O que verificar |
| --- | --- |
| `redirect_uri_mismatch` (web) | O URI de redirecionamento do cliente Web precisa ser exatamente o endereço `.../auth/v1/callback` acima |
| Volta para a página inicial em vez do Oria | Confira as **Redirect URLs** no Supabase |
| "Não foi possível entrar com o Google" (Android) | O SHA-1 do cliente Android tem que ser o da chave que assina o APK. O pacote tem que ser `dev.bravuni.oria` |
| "Login com Google ainda não está configurado" (Android) | Falta o segredo `GOOGLE_WEB_CLIENT_ID` no GitHub. Rode o workflow de novo depois de criar |
| Só alguns e-mails conseguem entrar | A tela de consentimento ainda está em modo "Teste". Publique o app |
