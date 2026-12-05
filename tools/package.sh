#!/bin/sh
# Build a distributable .plasmoid archive (for store.kde.org or manual install).
set -eu
cd "$(dirname "$0")/.."
sh tools/i18n.sh >/dev/null
VERSION=$(python3 -c 'import json;print(json.load(open("package/metadata.json"))["KPlugin"]["Version"])')
mkdir -p dist
(cd package && zip -qr "../dist/odoo-pulse-$VERSION.plasmoid" . -x '*.swp')
echo "dist/odoo-pulse-$VERSION.plasmoid"
