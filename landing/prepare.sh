#!/bin/sh
# Stage only the public site. Keep repository files and private builds out of Hosting.
set -eu
cd "$(dirname "$0")"
stage=$(mktemp -d .site.XXXXXX)
trap 'rm -rf "$stage"' EXIT
mkdir "$stage/assets"
cp index.html style.css site.js preview.jpg "$stage/"
cp assets/alpine.webp assets/foothills.webp assets/dock.svg assets/mark.svg \
   assets/instrument-italic.woff2 assets/manrope.woff2 \
   assets/instrument-OFL.txt assets/manrope-OFL.txt "$stage/assets/"
rm -rf ./dist
mv "$stage" dist
