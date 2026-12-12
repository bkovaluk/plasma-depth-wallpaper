#!/usr/bin/env bash
# Link the wallpaper and its tools into your home directory. Safe to re-run.
set -euo pipefail
D="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
mkdir -p ~/.local/share/plasma/wallpapers ~/.local/bin ~/Pictures/DepthClock/inbox
ln -sfn "$D/package" ~/.local/share/plasma/wallpapers/com.depthclock.wallpaper
for t in depthcut depthclock-add depthclock-edit; do ln -sfn "$D/tools/$t" ~/.local/bin/"$t"; done
command -v uv >/dev/null || echo "note: the tools need uv (https://docs.astral.sh/uv/)"
command -v magick >/dev/null || echo "note: depthclock-add needs ImageMagick"
echo "Installed. Pick the wallpaper type 'Depth' in Configure Desktop and Wallpaper."
