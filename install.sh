#!/usr/bin/env bash
# sencium — install.sh
# Setup / Backup / Restore für CachyOS + KDE Plasma Dotfiles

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

# --- Moduslauswahl --------------------------------------------------------
MODE=$(choose_one "Was möchtest du tun?" \
    "Frisches Setup (alles)" \
    "Nur Apps installieren" \
    "Nur Theme & Widgets" \
    "Nur Wallpaper holen" \
    "Konfiguration sichern (Backup)" \
    "Konfiguration wiederherstellen (Restore)")

run_module() {
    local mod="$SENCIUM_DIR/modules/$1"
    if [[ ! -f "$mod" ]]; then
        c_err "Modul fehlt: $1"
        return 1
    fi
    source "$mod"
}

case "$MODE" in
    "Frisches Setup (alles)")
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
    "Nur Apps installieren")
        run_module "setup/00-aur-helper.sh"
        run_module "setup/10-apps.sh"
        ;;
    "Nur Theme & Widgets")
        run_module "setup/00-aur-helper.sh"
        run_module "setup/20-kde-theme.sh"
        run_module "setup/30-widgets-effects.sh"
        ;;
    "Nur Wallpaper holen")
        run_module "setup/00-aur-helper.sh"
        run_module "setup/50-wallpaper-manager.sh"
        ;;
    "Konfiguration sichern (Backup)")
        run_module "backup.sh"
        ;;
    "Konfiguration wiederherstellen (Restore)")
        run_module "restore.sh"
        ;;
    *)
        c_info "Abgebrochen."
        exit 0
        ;;
esac

print_summary
