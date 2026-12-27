#!/usr/bin/env bash
# Build de produção do app para o Cloudflare Pages.
#
# Comando de build no painel: bash tool/cloudflare_pages/build.sh
# Diretório de saída:         build/pages
# Supabase:                   valores públicos em public_config.sh; SUPABASE_URL e
#                             SUPABASE_ANON_KEY no painel têm prioridade
#
# O app continua em /oria/, como no servidor anterior, para preservar links de
# convite, PWAs instalados, sessões e inscrições de notificação.
set -euo pipefail
cd "$(dirname "$0")/../.."
. tool/cloudflare_pages/public_config.sh

FLUTTER_VERSION="${FLUTTER_VERSION:-3.50.1}"

if ! command -v flutter >/dev/null 2>&1 ||
  ! flutter --version 2>/dev/null | grep -Fq "Flutter $FLUTTER_VERSION "; then
  sdk="${FLUTTER_SDK_DIR:-$HOME/flutter-$FLUTTER_VERSION}"
  if [ ! -x "$sdk/bin/flutter" ]; then
    git clone --quiet --depth 1 --branch "$FLUTTER_VERSION" \
      https://github.com/flutter/flutter.git "$sdk"
  fi
  export PATH="$sdk/bin:$PATH"
fi
flutter --version

flutter pub get --enforce-lockfile
dart tool/verify_web_config.dart

# As mesmas verificações que bloqueavam a publicação no GitHub Actions.
flutter analyze --no-fatal-infos --no-fatal-warnings
dart test/core_regression.dart
flutter test

flutter build web --release --base-href /oria/ \
  --dart-define=SUPABASE_URL="$SUPABASE_URL" \
  --dart-define=SUPABASE_ANON_KEY="$SUPABASE_ANON_KEY"
dart tool/verify_web_config.dart build/web/main.dart.js
dart tool/version_web_entrypoints.dart build/web

if grep -Eq 'sb_secret_[A-Za-z0-9_-]{16,}|service_role' build/web/main.dart.js; then
  echo 'Publicação interrompida: chave privilegiada no bundle.' >&2
  exit 1
fi

out=build/pages
rm -rf "$out"
mkdir -p "$out/oria"
cp -R build/web/. "$out/oria/"
rm -f "$out/oria/.last_build_id"
# O Pages devolve o index.html da raiz para rotas inexistentes (SPA). Como o
# <base> é /oria/, a mesma página funciona em qualquer rota.
cp build/web/index.html "$out/index.html"
cp tool/cloudflare_pages/_headers tool/cloudflare_pages/_redirects "$out/"
echo "Build pronto em $out ($(find "$out" -type f | wc -l) arquivos)."
