#!/bin/sh
# Install (or upgrade) the widget for the current user, then restart plasmashell to pick up QML changes.
#   tools/install.sh            install / upgrade
#   tools/install.sh --remove   uninstall
set -eu
cd "$(dirname "$0")/.."
ID="io.github.odoopulse"
if [ "${1:-}" = "--remove" ]; then
    kpackagetool6 -t Plasma/Applet -r "$ID"
    exit 0
fi
sh tools/i18n.sh
if kpackagetool6 -t Plasma/Applet -l 2>/dev/null | grep -qx "$ID"; then
    kpackagetool6 -t Plasma/Applet -u package
else
    kpackagetool6 -t Plasma/Applet -i package
fi
echo "Installed. Add “Odoo Pulse” from Add Widgets. If it was already on the desktop, run: systemctl --user restart plasma-plasmashell"
