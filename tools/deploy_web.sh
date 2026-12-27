#!/bin/sh
# Exports the web build and publishes it to the gh-pages branch (GitHub Pages).
# Needs Godot's web export templates installed.
set -e
cd "$(dirname "$0")/.."
rm -rf build/web && mkdir -p build/web
godot --headless --path . --export-release Web build/web/index.html
test -s build/web/index.wasm
touch build/web/.nojekyll
src=$(git rev-parse --short HEAD)
url=$(git remote get-url origin)
cd build/web
rm -rf .git
git init -q -b gh-pages
git add -A
git commit -q -m "Web build of $src"
git push -q -f "$url" gh-pages
rm -rf .git
echo "Published web build of $src"
