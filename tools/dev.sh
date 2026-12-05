#!/bin/sh
# Run the widget in plasmoidviewer from the source tree.
#   tools/dev.sh            desktop (full representation)
#   tools/dev.sh panel      inside a horizontal panel (compact representation)
#   tools/dev.sh ar         desktop, Arabic UI (right-to-left)
set -eu
cd "$(dirname "$0")/.."
sh tools/i18n.sh >/dev/null
case "${1:-}" in
    panel) exec plasmoidviewer -a package -c org.kde.panel -f horizontal -l bottomedge -s 800x60 ;;
    ar)    LANGUAGE=ar LANG=ar_EG.UTF-8 exec plasmoidviewer -a package -s 1100x760 ;;
    *)     exec plasmoidviewer -a package -s 1100x760 ;;
esac
