#!/usr/bin/env bash
# backup.sh — save the current configuration into the repo

c_title "Backup"

# Paths relative to $HOME
_targets=(
    ".config/fish/config.fish"
    ".config/fastfetch/config.jsonc"
    ".config/kwinrc"
    ".config/kdeglobals"
    ".config/plasmarc"
    ".config/plasmashellrc"
    ".config/plasma-org.kde.plasma.desktop-appletsrc"
    ".config/kglobalshortcutsrc"
    ".local/share/color-schemes/NothingApprox.colors"
)

_saved=0 _skipped=0
for _rel in "${_targets[@]}"; do
    _src="$HOME/$_rel"
    if [[ ! -f "$_src" ]]; then
        _skipped=$((_skipped+1))
        continue
    fi

    # Stow packages keep their structure, everything else lands under kde/
    case "$_rel" in
        .config/fish/*)      _dest="$SENCIUM_DIR/config/fish/$_rel" ;;
        .config/fastfetch/*) _dest="$SENCIUM_DIR/config/fastfetch/$_rel" ;;
        *)                   _dest="$SENCIUM_DIR/config/kde/$_rel" ;;
    esac

    # Don't copy onto itself.
    #
    # The obvious test `[[ -L "$_src" ]]` is NOT enough: stow uses directory
    # folding and, if the target is empty, links the whole directory
    # (~/.config/fish -> repo). The file inside it is then not a symlink
    # itself, yet already lives in the repo — cp would fail with "are the
    # same file". So compare the resolved paths instead.
    if [[ "$(readlink -f "$_src")" == "$(readlink -f "$_dest" 2>/dev/null)" ]]; then
        c_step "$_rel is already in the repo (linked)"
        continue
    fi

    mkdir -p "$(dirname "$_dest")"
    if cp -f "$_src" "$_dest"; then
        c_ok "$_rel"
        _saved=$((_saved+1))
    else
        c_warn "Could not back up $_rel"
    fi
done

c_info "$_saved saved, $_skipped not present"
[[ $_saved -gt 0 ]] && c_manual "Don't forget: git add/commit/push in the sencium repo"
