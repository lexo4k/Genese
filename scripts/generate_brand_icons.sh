#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

command -v rsvg-convert >/dev/null 2>&1 || {
  echo "rsvg-convert is required; install librsvg2-bin first." >&2
  exit 1
}

rsvg-convert -w 1024 -h 1024 assets/branding/telaviva-mark.svg > assets/branding/icon_square.png
rsvg-convert -w 1024 -h 1024 assets/branding/telaviva-foreground.svg > assets/branding/icon_foreground.png

dart run flutter_launcher_icons

test -s assets/branding/icon_square.png
test -s assets/branding/icon_foreground.png
test -s android/app/src/main/res/mipmap-hdpi/ic_launcher.png
echo "TelaViva launcher and PWA icons generated from the approved SVG mark."
