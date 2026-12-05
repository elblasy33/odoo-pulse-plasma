#!/bin/sh
# Extract translatable strings, merge them into po/*.po and compile the catalogs into the package.
set -eu
cd "$(dirname "$0")/.."
DOMAIN="plasma_applet_io.github.odoopulse"
FILES=$(cd package && find contents -name '*.qml' -o -name '*.js' | sort)
(cd package && xgettext --from-code=UTF-8 -C --kde -ci18n -ki18n:1 -ki18nc:1c,2 -ki18np:1,2 -ki18ncp:1c,2,3 \
    --package-name=odoopulse -o ../po/odoopulse.pot $FILES 2>/dev/null)
for po in po/*.po; do
    lang=$(basename "$po" .po)
    msgmerge --quiet --update --backup=none "$po" po/odoopulse.pot
    mkdir -p "package/contents/locale/$lang/LC_MESSAGES"
    msgfmt --check -o "package/contents/locale/$lang/LC_MESSAGES/$DOMAIN.mo" "$po"
    echo "compiled $lang ($(msgfmt --statistics -o /dev/null "$po" 2>&1))"
done
