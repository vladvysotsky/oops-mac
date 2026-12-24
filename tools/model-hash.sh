#!/bin/bash
# Печатает готовую строку ModelFile для ModelCatalog: имя, URL, SHA-256, размер.
#
# Контрольную сумму нельзя придумать или взять из того же ответа, что и файл, —
# она измеряется по реально опубликованному файлу. Поэтому скрипт качает файл
# целиком и считает хеш сам.
#
#   tools/model-hash.sh https://huggingface.co/ggerganov/whisper.cpp/resolve/main/ggml-small.bin
set -euo pipefail

URL="${1:?укажите URL}"
NAME="$(basename "${URL%%\?*}")"
TMP="$(mktemp -t oops-model)"
trap 'rm -f "$TMP"' EXIT

echo "==> качаю $URL" >&2
curl -fL --progress-bar -o "$TMP" "$URL"

SIZE="$(stat -f%z "$TMP")"
HASH="$(shasum -a 256 "$TMP" | cut -d' ' -f1)"

cat <<OUT
ModelFile(
    name: "$NAME",
    url: "$URL",
    sha256: "$HASH",
    size: ${SIZE}
)
OUT
