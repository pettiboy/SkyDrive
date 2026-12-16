#!/bin/sh
# Stage only the public site. Native artifacts stay outside Firebase Hosting.
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d .site.XXXXXX)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/assets"
cp index.html style.css site.js tour.css tour.js sw.js manifest.webmanifest preview.jpg "$stage/"
cp assets/get-demo.png assets/sky-180.png assets/sky-192.png assets/sky-512.png assets/alpine.webp assets/foothills.webp assets/dock.svg assets/mark.svg \
   assets/instrument-italic.woff2 assets/manrope.woff2 \
   assets/instrument-OFL.txt assets/manrope-OFL.txt "$stage/assets/"
rm -rf ./dist
mv "$stage" dist
