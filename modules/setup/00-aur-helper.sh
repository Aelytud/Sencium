#!/usr/bin/env bash
# 00-aur-helper.sh — provides paru

c_title "AUR helper"

if command -v paru &>/dev/null; then
    c_ok "paru present"
else
    c_info "Building paru (needs base-devel + git)..."
    sudo pacman -S --needed --noconfirm base-devel git || {
        c_err "Could not install base-devel/git"
        return 1
    }
    _tmp=$(mktemp -d)
    if git clone --quiet https://aur.archlinux.org/paru-bin.git "$_tmp/paru-bin" \
       && (cd "$_tmp/paru-bin" && makepkg -si --noconfirm); then
        c_ok "paru installed"
    else
        c_err "paru installation failed"
        rm -rf "$_tmp"
        return 1
    fi
    rm -rf "$_tmp"
fi

# Full update instead of `pacman -Sy`: a plain -Sy leads to partial upgrades
# on Arch, and with that, broken dependencies. The yes/no was asked up front
# in questions.sh (SENCIUM_DO_UPDATE); default to yes if run standalone.
if [[ "${SENCIUM_DO_UPDATE:-1}" == "1" ]]; then
    if ! paru -Syu --noconfirm; then
        # Most common cause: a CachyOS mirror has a 404 on a package whose
        # local sync index is already stale (nothing the script broke). A
        # forced full resync (-Syyu instead of -Syu) usually fixes it — try
        # once automatically instead of giving up right away.
        c_step "Update failed — forcing a full database resync and retrying..."
        paru -Syyu --noconfirm || c_warn "System update did not complete fully — possibly a temporary mirror issue, try again later"
    fi
fi
