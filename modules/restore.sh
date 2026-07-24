#!/usr/bin/env bash
# restore.sh — restore saved configuration

c_title "Restore"

_kde_src="$SENCIUM_DIR/config/kde"

if [[ ! -d "$_kde_src" ]] && [[ ! -d "$SENCIUM_DIR/config/fish" ]]; then
    c_warn "Nothing to restore — create a backup first"
    return 0
fi

c_note "Restore overwrites the existing configuration (originals are saved as *.bak)"
confirm "Continue?" || { c_info "Cancelled"; return 0; }

# --- KDE configs: copy (not stowed, see 60-dotfiles-link.sh) ---------------
if [[ -d "$_kde_src" ]]; then
    _n=0
    while IFS= read -r _f; do
        _rel="${_f#$_kde_src/}"
        _dst="$HOME/$_rel"
        mkdir -p "$(dirname "$_dst")"
        [[ -f "$_dst" ]] && cp -f "$_dst" "${_dst}.bak"
        cp -f "$_f" "$_dst" && { c_ok "$_rel"; _n=$((_n+1)); }
    done < <(find "$_kde_src" -type f)
    c_info "$_n KDE file(s) restored"
fi

# --- Stow packages ----------------------------------------------------
# Force the overwrite here (user already confirmed above) instead of
# 60-dotfiles-link.sh's normal "keep what's in $HOME" behaviour.
SENCIUM_FORCE_STOW=1 source "$SENCIUM_DIR/modules/setup/60-dotfiles-link.sh"

c_manual "Restart Plasma for changes to take effect: systemctl --user restart plasma-plasmashell"
c_manual "KWin settings may need a re-login"
