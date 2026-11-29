#!/bin/bash
# Render the demo video (design/demo.mp4), the README GIF (design/demo.gif) and the GitHub
# social preview (design/social-preview.png). Needs ffmpeg.
set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p .build/demo
cp Tools/demo/main.swift .build/demo/main.swift
swiftc -O -module-name demo -o .build/demo/render .build/demo/main.swift $(find Sources -name '*.swift' ! -name main.swift)
./.build/demo/render .build/demo-frames
DEMO_SOCIAL=design/social-preview.png ./.build/demo/render

ffmpeg -loglevel error -y -framerate 30 -i .build/demo-frames/f%04d.png \
  -c:v libx264 -pix_fmt yuv420p -crf 20 -preset slow -movflags +faststart design/demo.mp4
ffmpeg -loglevel error -y -ss 1.8 -t 28 -i design/demo.mp4 \
  -vf "fps=12,scale=720:-1:flags=lanczos,split[a][b];[a]palettegen=max_colors=160:stats_mode=diff[p];[b][p]paletteuse=dither=bayer:bayer_scale=4:diff_mode=rectangle" \
  design/demo.gif
ls -lh design/demo.mp4 design/demo.gif
