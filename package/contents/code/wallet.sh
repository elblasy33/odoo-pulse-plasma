#!/bin/sh
# Odoo Pulse — KWallet bridge.
# The API key never appears on a command line: it goes kdialog → shell variable → printf (builtin) → stdin.
#
#   wallet.sh status                   → prints "enabled" / "disabled"        (exit 0)
#   wallet.sh read   <entry>           → prints the secret                     (exit 0 found, 1 missing, 2 wallet error)
#   wallet.sh store  <entry> <title> <prompt>  → asks with a password dialog  (exit 0 saved, 3 cancelled, 2 error)
#   wallet.sh delete <entry>
set -u
FOLDER="OdooPulse"
APP="Odoo Pulse"
WALLET=$(kreadconfig6 --file kwalletrc --group Wallet --key "Default Wallet" --default kdewallet 2>/dev/null)
[ -n "$WALLET" ] || WALLET=kdewallet

QDBUS=""
for q in qdbus6 qdbus /usr/lib/qt6/bin/qdbus /usr/lib64/qt6/bin/qdbus; do
    if command -v "$q" >/dev/null 2>&1; then QDBUS="$q"; break; fi
done
SVC=org.kde.kwalletd6
OBJ=/modules/kwalletd6

wallet_call() { [ -n "$QDBUS" ] && "$QDBUS" "$SVC" "$OBJ" "$@" 2>/dev/null; }

with_handle() {
    H=$(wallet_call org.kde.KWallet.open "$WALLET" 0 "$APP")
    [ -n "${H:-}" ] && [ "$H" -ge 0 ] 2>/dev/null || return 2
    "$@"
    rc=$?
    wallet_call org.kde.KWallet.close "$H" false "$APP" >/dev/null
    return $rc
}

ensure_folder_h() {
    [ "$(wallet_call org.kde.KWallet.hasFolder "$H" "$FOLDER" "$APP")" = "true" ] && return 0
    [ "$(wallet_call org.kde.KWallet.createFolder "$H" "$FOLDER" "$APP")" = "true" ]
}

remove_h() { wallet_call org.kde.KWallet.removeEntry "$H" "$FOLDER" "$1" "$APP" >/dev/null; }

case "${1:-}" in
status)
    if [ "$(wallet_call org.kde.KWallet.isEnabled)" = "true" ] && command -v kwallet-query >/dev/null 2>&1; then
        echo enabled
    else
        echo disabled
    fi
    ;;
read)
    out=$(kwallet-query -f "$FOLDER" -r "$2" "$WALLET" 2>/dev/null)
    rc=$?
    # kwallet-query exits non-zero for a missing folder/entry as well
    if [ $rc -ne 0 ] || [ -z "$out" ]; then exit 1; fi
    printf '%s' "$out"
    ;;
store)
    KEY=$(kdialog --title "$3" --password "$4" 2>/dev/null) || exit 3
    [ -n "$KEY" ] || exit 3
    with_handle ensure_folder_h || exit 2
    printf '%s' "$KEY" | kwallet-query -f "$FOLDER" -w "$2" "$WALLET" >/dev/null 2>&1 || exit 2
    KEY=""
    ;;
delete)
    with_handle remove_h "$2"
    ;;
*)
    echo "usage: $0 status|read|store|delete" >&2
    exit 64
    ;;
esac
