#!/usr/bin/env bash
# Gera favicon, ícones PWA e imagem Open Graph a partir da logo oficial.
# Requer ImageMagick (convert). Origem: public/brand/logo-original.png
set -euo pipefail
cd "$(dirname "$0")/../public"
SRC="brand/logo-original.png"
BG="#080808"

convert "$SRC" -resize 640x640 -quality 88 brand/logo.webp
convert "$SRC" -resize 256x256 -quality 88 brand/logo-256.webp

# Favicons
convert "$SRC" -resize 32x32 favicon-32.png
convert "$SRC" -define icon:auto-resize=48,32,16 favicon.ico
convert "$SRC" -resize 180x180 -background "$BG" -flatten apple-touch-icon.png

# PWA (any)
convert "$SRC" -resize 192x192 brand/icon-192.png
convert "$SRC" -resize 512x512 brand/icon-512.png

# PWA (maskable): logo dentro da zona segura (80%) sobre o fundo da marca
convert -size 512x512 "xc:$BG" \( "$SRC" -resize 400x400 \) -gravity center -composite brand/icon-maskable-512.png
convert -size 192x192 "xc:$BG" \( "$SRC" -resize 150x150 \) -gravity center -composite brand/icon-maskable-192.png

# Open Graph (1200x630)
convert -size 1200x630 "xc:$BG" \( "$SRC" -resize 600x600 \) -gravity center -composite -quality 88 brand/og-image.jpg

echo "Ativos gerados em public/ e public/brand/"
