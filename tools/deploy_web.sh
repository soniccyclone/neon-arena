#!/usr/bin/env bash
# Exports the web build and publishes it as the main build on GitHub Pages; previews of tickets stay up.
# Needs Godot's web export templates installed.
set -e
cd "$(dirname "$0")/.."
rm -rf build/web && mkdir -p build/web
godot --headless --path . --export-release Web build/web/index.html
test -s build/web/index.wasm
tools/publish_pages.sh build/web root
