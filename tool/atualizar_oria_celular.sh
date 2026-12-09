#!/data/data/com.termux/files/usr/bin/bash
# Atualiza a cópia do Oria Web servida pelo celular (oria.bravuni.dev).
#
# Uso no Termux:
#   bash atualizar_oria_celular.sh                 # procura a pasta sozinho
#   bash atualizar_oria_celular.sh ~/sites/oria    # ou informe a pasta
#
# Baixa o pacote publicado pelo GitHub a cada atualização da main
# (release "web-latest"), guarda um backup da versão atual e troca os arquivos.
set -euo pipefail

URL="https://github.com/jarrye16-svg/oria/releases/download/web-latest"

for cmd in curl unzip; do
  if ! command -v "$cmd" >/dev/null 2>&1; then
    echo "Instalando $cmd..."
    pkg install -y "$cmd"
  fi
done

DEST="${1:-}"
if [ -z "$DEST" ]; then
  echo "Procurando a pasta do Oria..."
  DEST=$(find "$HOME" /storage/emulated/0 -maxdepth 6 -name flutter_bootstrap.js \
    -not -path "*/.oria-backup*" 2>/dev/null | xargs -r -n1 dirname | grep -i oria | head -n1 || true)
fi

if [ -z "$DEST" ] || [ ! -f "$DEST/index.html" ]; then
  echo "Não encontrei a pasta do Oria."
  echo "Rode de novo informando a pasta onde está o index.html do Oria:"
  echo "  bash atualizar_oria_celular.sh /caminho/da/pasta"
  exit 1
fi
DEST=$(cd "$DEST" && pwd)
echo "Pasta do Oria: $DEST"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "Baixando a versão mais nova..."
curl -fsSL "$URL/oria-web-versao.txt" -o "$TMP/versao.txt"
curl -fSL --progress-bar "$URL/oria-web.zip" -o "$TMP/oria-web.zip"
NOVA=$(tr -d '[:space:]' < "$TMP/versao.txt")

if [ -f "$DEST/.versao" ] && [ "$(tr -d '[:space:]' < "$DEST/.versao")" = "$NOVA" ]; then
  echo "Já está na versão mais nova (${NOVA:0:7}). Nada a fazer."
  exit 0
fi

mkdir -p "$TMP/novo"
unzip -q "$TMP/oria-web.zip" -d "$TMP/novo"
if [ ! -f "$TMP/novo/index.html" ] || [ ! -f "$TMP/novo/main.dart.js" ]; then
  echo "O pacote baixado parece incompleto. Nada foi alterado."
  exit 1
fi

BACKUP="$(dirname "$DEST")/.oria-backup-$(date +%Y%m%d-%H%M%S)"
echo "Guardando a versão atual em $BACKUP"
cp -a "$DEST" "$BACKUP"

# Troca o conteúdo, mantendo a pasta (e o que o servidor aponta para ela).
find "$DEST" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
cp -a "$TMP/novo/." "$DEST/"
echo "$NOVA" > "$DEST/.versao"

# Mantém só os 3 backups mais recentes.
ls -1dt "$(dirname "$DEST")"/.oria-backup-* 2>/dev/null | tail -n +4 | xargs -r rm -rf

echo "Pronto! Oria atualizado para a versão ${NOVA:0:7}."
echo "Se o navegador ainda mostrar a versão antiga, recarregue a página (ou limpe o cache)."
