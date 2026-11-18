#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
# Preserve the supplied artwork; only resample its square canvas.
sips -z 1024 1024 Artwork/AppArchive-original.png --out Artwork/AppIcon-1024.png
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Artwork/AppIcon-1024.png --out "Artwork/AppIcon.iconset/icon_${size}x${size}.png"
  doubled=$((size * 2))
  sips -z "$doubled" "$doubled" Artwork/AppIcon-1024.png --out "Artwork/AppIcon.iconset/icon_${size}x${size}@2x.png"
done
iconutil -c icns Artwork/AppIcon.iconset -o Resources/AppIcon.icns
