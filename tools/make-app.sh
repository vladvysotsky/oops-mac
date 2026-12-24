#!/bin/bash
# Собирает Oops.app из SwiftPM-сборки.
#
# `swift build` даёт голый исполняемый файл, а macOS выдаёт разрешения не
# файлу, а бандлу: без Info.plist и подписи «Универсальный доступ» выдаётся
# терминалу, из которого запущено, и при следующем запуске исчезает. Поэтому
# разработка тоже идёт через .app.
#
#   tools/make-app.sh            — debug-сборка
#   tools/make-app.sh release    — release-сборка
set -euo pipefail

cd "$(dirname "$0")/.."
CONFIG="${1:-debug}"
APP="build/Oops.app"

echo "==> swift build -c $CONFIG"
swift build -c "$CONFIG"
BINARY="$(swift build -c "$CONFIG" --show-bin-path)/oops"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp App/Info.plist "$APP/Contents/Info.plist"
cp "$BINARY" "$APP/Contents/MacOS/oops"

# Подпись ad-hoc: Gatekeeper такую сборку не пропустит для других людей, но на
# своей машине этого достаточно, а главное — у бандла появляется стабильная
# подпись, и выданный «Универсальный доступ» переживает пересборку. Без неё
# macOS считает каждую сборку новой программой и просит разрешение заново.
codesign --force --deep --sign - "$APP"

echo "==> $APP"
echo "Первый запуск: open $APP — затем выдайте доступ в «Конфиденциальность и"
echo "безопасность → Универсальный доступ» и запустите снова."
