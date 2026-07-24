#!/usr/bin/env bash
# sencium — install.sh
# One command for install *and* update: just run it. Every module checks for
# itself what's already there (package installed? config present? cursor
# already set?) and skips or updates accordingly — so there's no mode menu
# for the normal case anymore.
#
#   ./install.sh            Setup (install or update, depending on state)
#   ./install.sh backup     Save the current configuration into the repo
#   ./install.sh restore    Restore the configuration from the repo

# No `set -e`: modules get sourced, and one failed optional package
# shouldn't abort the whole run. Errors are handled per step instead.
set -uo pipefail

SENCIUM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export SENCIUM_DIR

source "$SENCIUM_DIR/lib/banner.sh"
source "$SENCIUM_DIR/lib/ui.sh"

banner

# --- Preconditions ----------------------------------------------------
if [[ $EUID -eq 0 ]]; then
    c_err "Don't run as root — the script calls sudo itself where needed."
    exit 1
fi

if ! command -v pacman &>/dev/null; then
    c_err "No pacman found — this script assumes Arch/CachyOS."
    exit 1
fi

if ! grep -qi cachyos /etc/os-release 2>/dev/null; then
    c_warn "CachyOS not detected — other Arch derivatives are untested."
fi

ensure_gum || exit 1

# Grab a sudo ticket once at the start so it's not requested mid-run
sudo -v || { c_err "sudo is required."; exit 1; }
# Keep the sudo ticket alive in the background for as long as the script runs
while true; do sudo -n true; sleep 60; kill -0 "$$" 2>/dev/null || exit; done 2>/dev/null &
SUDO_KEEPALIVE_PID=$!
trap 'kill "$SUDO_KEEPALIVE_PID" 2>/dev/null' EXIT

run_module() {
    local mod="$SENCIUM_DIR/modules/$1"
    if [[ ! -f "$mod" ]]; then
        c_err "Module missing: $1"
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
        # Collect ALL interactive input first (apps, options, reboot choice),
        # so everything after this point runs unattended.
        run_module "questions.sh"

        # nullglob: without it, an empty directory would pass the glob
        # string itself through as a filename
        shopt -s nullglob
        _mods=("$SENCIUM_DIR"/modules/setup/*.sh)
        shopt -u nullglob
        if [[ ${#_mods[@]} -eq 0 ]]; then
            c_err "No setup modules found — is the repo complete?"
            exit 1
        fi
        for m in "${_mods[@]}"; do
            run_module "setup/$(basename "$m")"
        done
        c_ok "Setup complete — log out and back in once for theme/cursor changes to fully apply."
        ;;
    *)
        c_err "Unknown argument: '${1}' (valid: 'backup', 'restore', or none for setup)"
        exit 1
        ;;
esac

print_summary

# --- Reboot -----------------------------------------------------------
# The reboot choice was made up front in questions.sh (SENCIUM_DO_REBOOT), so
# the run finishes without a final prompt. Needed mainly for the SDDM
# login-screen background to take effect.
if [[ "${SENCIUM_DO_REBOOT:-0}" == "1" ]]; then
    c_info "Rebooting in 5s — Ctrl+C to cancel..."
    sleep 5
    systemctl reboot
fi
