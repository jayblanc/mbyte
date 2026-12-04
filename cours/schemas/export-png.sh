#!/usr/bin/env bash
# Exporte le schéma d'un HTML archify en PNG (fond clair) pour l'inclure dans les slides Marp.
# Usage : ./export-png.sh <schema.html>   → produit <schema>.png à côté
set -euo pipefail
html="$(realpath "$1")"
png="${html%.html}.png"
tmp="$(mktemp -d "$HOME/archify-export.XXXXXX")"   # sous $HOME : chromium (snap) ne lit pas /tmp
trap 'rm -rf "$tmp"' EXIT
read -r w h < <(grep -o '<svg viewBox="0 0 [0-9.]* [0-9.]*"' "$html" | head -1 | sed -E 's/.*0 0 ([0-9.]+) ([0-9.]+)"/\1 \2/')
cat "$html" > "$tmp/export.html"
cat >> "$tmp/export.html" <<'JS'
<script>
window.addEventListener('load', () => {
  document.documentElement.setAttribute('data-theme', 'light');
  const svg = document.querySelector('svg[data-quality-profile], svg[viewBox]');
  document.body.replaceChildren(svg);
  document.body.style.cssText = 'margin:0;background:#fff;overflow:hidden';
  svg.removeAttribute('width'); svg.removeAttribute('height');
  svg.setAttribute('preserveAspectRatio', 'xMidYMid meet');
  svg.style.cssText = 'position:fixed;inset:0;display:block;margin:0;padding:0;transform:none;' +
    'width:100vw !important;height:100vh !important;max-width:none !important;min-width:0 !important';
});
</script>
JS
chromium --headless --disable-gpu --hide-scrollbars --force-device-scale-factor=2 \
  --window-size="${w%.*},${h%.*}" --virtual-time-budget=4000 \
  --screenshot="$tmp/out.png" "file://$tmp/export.html" >/dev/null 2>&1
mv "$tmp/out.png" "$png"
echo "$png"
