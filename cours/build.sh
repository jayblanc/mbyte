#!/usr/bin/env bash
# Génère slides.html et slides.pdf pour un ou plusieurs levels avec Marp.
# Usage : ./build.sh [1 2 3 4]   (sans argument : les quatre)
# Chromium installé en snap ne lit pas /tmp : on lui donne un dossier temporaire dans le home.
set -uo pipefail
cd "$(dirname "$0")"
export TMPDIR="$HOME/marp-tmp"
mkdir -p "$TMPDIR"
trap 'rm -rf "$TMPDIR" 2>/dev/null' EXIT
export CHROME_PATH="${CHROME_PATH:-$(command -v chromium || command -v chromium-browser || command -v google-chrome)}"

marp() { npx --yes --prefer-offline @marp-team/marp-cli@latest "$@"; }

levels=("$@")
[ ${#levels[@]} -eq 0 ] && levels=(1 2 3 4)

for n in "${levels[@]}"; do
  (
    cd "level-$n" || exit 1
    marp --no-stdin slides.md --html --allow-local-files -o slides.html 2>&1 | grep "=>"
    timeout 300 npx --yes --prefer-offline @marp-team/marp-cli@latest \
      --no-stdin slides.md --allow-local-files --pdf -o slides.pdf 2>&1 | grep "=>" \
      || echo "level-$n : échec ou délai dépassé pour le PDF"
  )
done
