#!/usr/bin/env bash
# sencium — install.sh
# Ein Kommando für Install *und* Update: einfach ausführen. Jedes Modul prüft
# selbst, was schon da ist (Paket installiert? Config vorhanden? Cursor schon
# gesetzt?) und überspringt oder aktualisiert entsprechend — deshalb kein
# Modus-Menü mehr für den Normalfall.
#
#   ./install.sh            Setup (Install oder Update, je nach Zustand)
#   ./install.sh backup     Aktuelle Konfiguration ins Repo sichern
#   ./install.sh restore    Konfiguration aus dem Repo zurückspielen

# Kein `set -e`: Module werden gesourct, und ein fehlgeschlagenes optionales
# Paket soll den Lauf nicht abbrechen. Fehler werden pro Schritt behandelt.
set -uo pipefail

SENCIUM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SENCIUM_DIR

source "$SENCIUM_DIR/lib/banner.sh"
source "$SENCIUM_DIR/lib/ui.sh"

banner

# --- Vorbedingungen -------------------------------------------------------
if [[ $EUID -eq 0 ]]; then
    c_err "Nicht als root ausführen — das Skript ruft sudo selbst auf, wo nötig."
    exit 1
fi

if ! command -v pacman &>/dev/null; then
    c_err "Kein pacman gefunden — dieses Skript setzt Arch/CachyOS voraus."
    exit 1
fi

if ! grep -qi cachyos /etc/os-release 2>/dev/null; then
    c_warn "Kein CachyOS erkannt — andere Arch-Derivate sind ungetestet."
fi

ensure_gum || exit 1

# sudo-Ticket einmal am Anfang holen, damit nicht mitten im Lauf gefragt wird
sudo -v || { c_err "sudo wird benötigt."; exit 1; }
# sudo-Ticket im Hintergrund frisch halten, solange das Skript läuft
while true; do sudo -n true; sleep 60; kill -0 "$$" 2>/dev/null || exit; done 2>/dev/null &
SUDO_KEEPALIVE_PID=$!
trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null' EXIT

run_module() {
    local mod="$SENCIUM_DIR/modules/$1"
    if [[ ! -f "$mod" ]]; then
        c_err "Modul fehlt: $1"
        return 1
    fi
    source "$mod"
}

case "${1:-}" in
    backup)
        run_module "backup.sh"
        ;;
    restore)
        run_module "restore.sh"
        ;;
    "")
        # nullglob: ohne das würde bei leerem Ordner der Glob-String selbst
        # als Dateiname durchgereicht
        shopt -s nullglob
        _mods=("$SENCIUM_DIR"/modules/setup/*.sh)
        shopt -u nullglob
        if [[ ${#_mods[@]} -eq 0 ]]; then
            c_err "Keine Setup-Module gefunden — ist das Repo vollständig?"
            exit 1
        fi
        for m in "${_mods[@]}"; do
            run_module "setup/$(basename "$m")"
        done
        c_ok "Setup abgeschlossen — für Theme/Cursor einmal ab- und wieder anmelden."
        ;;
    *)
        c_err "Unbekanntes Argument: '${1}' (gültig: 'backup', 'restore', oder keins für Setup)"
        exit 1
        ;;
esac

print_summary
