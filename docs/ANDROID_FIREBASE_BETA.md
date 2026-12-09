# Oria no Android: beta pelo Firebase App Distribution

O GitHub gera o APK do Oria e manda para os testadores pelo Firebase.
Você não precisa de Android Studio nem de Flutter no computador. Só precisa
configurar uma vez os itens abaixo.

- Nome do pacote do app: `dev.bravuni.oria`. Ele não muda depois que o app
  entrar na Play Store.
- O workflow fica em `.github/workflows/android-beta.yml`.

## 1. Chave de assinatura (uma vez só)

A chave identifica o app como seu. Toda atualização precisa ser assinada com ela.

No PowerShell, em uma pasta fora do repositório:

```powershell
keytool -genkeypair -v -keystore oria-upload.jks -keyalg RSA -keysize 2048 -validity 10000 -alias oria
```

O `keytool` vem com o Java ou com o Android Studio. Se o comando não for
encontrado, procure por `keytool.exe` dentro da pasta `jbr\bin` do Android
Studio.

1. Anote a senha que você escolher.
2. Copie o arquivo em Base64 para a área de transferência:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes("oria-upload.jks")) | Set-Clipboard
```

> **Importante:** guarde o `oria-upload.jks` e a senha num lugar seguro, como
> um gerenciador de senhas ou um drive com backup. Se perder a chave, os
> testadores não conseguem mais atualizar o app; vão precisar desinstalar e
> instalar de novo. Ela também será a chave de upload na Play Store.
> **Nunca** coloque o `.jks` no repositório.

## 2. Firebase

1. Abra o [console do Firebase](https://console.firebase.google.com/) e clique
   em **Adicionar projeto** → `Oria`. O Google Analytics é opcional.
2. Clique em **Adicionar app → Android**.
   - Em **Nome do pacote**, coloque `dev.bravuni.oria`.
   - Em **Apelido**, coloque `Oria`.
   - Pule o download do `google-services.json`. Ele não é necessário aqui.
3. Em **Configurações do projeto → Geral → Seus apps**, copie o **ID do app**.
   Ele começa com `1:` e termina com `:android:...`.
4. No menu, abra **App Distribution** e clique em **Começar**.
   - Em **Testadores e grupos**, crie o grupo **beta**. O ID do grupo deve
     ficar `beta`.
   - Adicione os e-mails dos testadores.
5. Crie a conta de serviço que o GitHub vai usar para enviar o app:
   1. Vá em **Configurações do projeto → Contas de serviço** e abra o link do
      Google Cloud.
   2. Clique em **Criar conta de serviço** → nome `github-oria`.
   3. Dê o papel **Administrador do Firebase App Distribution**.
   4. Abra a conta criada e vá em **Chaves → Adicionar chave → JSON**. Um
      arquivo será baixado.
   5. Abra o arquivo e copie o conteúdo inteiro. Depois de cadastrar o segredo
      no GitHub, apague o arquivo.

## 3. Segredos no GitHub

Vá em **Settings → Secrets and variables → Actions → New repository secret**
e cadastre cada item da tabela:

| Nome | Valor |
| --- | --- |
| `SUPABASE_URL` | Já deve existir, porque é usado pelo deploy web |
| `SUPABASE_ANON_KEY` | Já deve existir |
| `ANDROID_KEYSTORE_BASE64` | O texto Base64 do passo 1 |
| `ANDROID_KEYSTORE_PASSWORD` | A senha da chave |
| `ANDROID_KEY_ALIAS` | `oria` |
| `ANDROID_KEY_PASSWORD` | Opcional. Só se você usou uma senha diferente para a chave |
| `FIREBASE_ANDROID_APP_ID` | O ID do app do passo 2.3 |
| `FIREBASE_SERVICE_ACCOUNT` | O JSON inteiro do passo 2.5 |
| `GOOGLE_WEB_CLIENT_ID` | Opcional. Ativa o login com Google no app; veja `docs/LOGIN_GOOGLE.md` |

## 4. Gerar e enviar uma versão

Vá em **Actions → Android beta (Firebase App Distribution) → Run workflow**.

- Escreva as notas da versão, que os testadores vão ver.
- O grupo padrão é `beta`.

A execução leva cerca de 10 minutos. No fim:

- Os testadores do grupo recebem um e-mail do Firebase para instalar o app.
- O APK também fica disponível para download na própria execução, em
  **Artifacts**, por 14 dias.

Se faltar algum segredo, o primeiro passo falha e diz qual é.

## Para os testadores

1. Abra o e-mail do Firebase no celular Android e aceite o convite.
2. Instale o app **App Tester** quando o Firebase pedir, ou baixe pelo link.
3. Na primeira vez, o Android pede para **permitir instalação desta fonte**.
   Pode permitir.
4. As próximas versões aparecem no App Tester.

## Como funciona por dentro

- Enquanto o repositório não tiver a pasta `android/`, o workflow cria o
  projeto Android na hora, com `flutter create`.
- Em seguida ele aplica três ajustes:
  - nome **Oria** no app;
  - permissão de internet;
  - ícone do app, a partir de `tool/android/res`.
- Links de convite, de entrada na casa e de redefinição de senha gerados pelo
  app Android apontam para a versão web (`https://jarrye16-svg.github.io/oria/`),
  que abre em qualquer celular. Essa lógica está em `lib/core/app_links.dart`.
- Quando for preciso personalizar mais o Android (deep links, tela de abertura
  etc.), rode `flutter create --platforms=android --org dev.bravuni .` uma vez
  no seu computador e faça commit da pasta `android/`. A partir daí o workflow
  usa a pasta do repositório.
