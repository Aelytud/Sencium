#!/usr/bin/env bash
# 10-apps.sh — install the apps selected up front in questions.sh
#
# The selection itself (the big category picker) lives in questions.sh so all
# prompts happen before anything is installed. This module just installs what
# was chosen and sets the default browser.

c_title "Apps"

if [[ ${#SENCIUM_APP_PKGS[@]} -gt 0 ]]; then
    c_info "${#SENCIUM_APP_PKGS[@]} package(s) selected"
    try_install_many "${SENCIUM_APP_PKGS[@]}"
else
    c_info "No apps selected"
fi

# --- Default browser --------------------------------------------------
# Chosen in questions.sh among the selected browsers; applied here after the
# packages (and thus their .desktop files) are actually installed.
if [[ -n "${SENCIUM_DEFAULT_BROWSER_DESKTOP:-}" ]] && command -v xdg-settings &>/dev/null; then
    if xdg-settings set default-web-browser "$SENCIUM_DEFAULT_BROWSER_DESKTOP" 2>/dev/null; then
        c_ok "Default browser: $SENCIUM_DEFAULT_BROWSER_DESKTOP"
    else
        c_warn "Could not set default browser ($SENCIUM_DEFAULT_BROWSER_DESKTOP) — set manually in System Settings → Default Applications"
    fi
fi
