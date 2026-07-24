#!/usr/bin/env bash
# 60-dotfiles-link.sh — link config/<package>/ into $HOME (GNU Stow)
#
# Only configs that are written *exclusively* by us (fish, fastfetch). KDE
# configs are deliberately NOT stowed: Plasma writes kwinrc & kdeglobals
# itself at runtime and replaces them while doing so — a symlink into the
# repo would either get overwritten or silently change the repo. Those are
# copied in backup.sh/restore.sh instead of linked.

c_title "Link dotfiles"

try_install stow || return 1

shopt -s nullglob
_pkgs=()
for _d in "$SENCIUM_DIR"/config/*/; do
    _name=$(basename "$_d")
    [[ "$_name" == "kde" ]] && continue   # see comment above
    _pkgs+=("$_name")
done
shopt -u nullglob

if [[ ${#_pkgs[@]} -eq 0 ]]; then
    c_info "Nothing to link (config/ is empty)"
    return 0
fi

for _pkg in "${_pkgs[@]}"; do
    _err=$(stow -t "$HOME" -d "$SENCIUM_DIR/config" "$_pkg" 2>&1) && {
        c_ok "linked: $_pkg"
        continue
    }
    # Most common case: the file already exists as a real file. On a fresh
    # install $HOME is empty so this never happens; on a re-run it means the
    # user has a real, presumably customized file there.
    if grep -q 'existing target' <<<"$_err"; then
        if [[ "${SENCIUM_FORCE_STOW:-0}" == "1" ]]; then
            # Called from restore.sh, which already asked the user up front
            # whether to overwrite $HOME with the repo version — so here we
            # actually do it, backing up the original first.
            while IFS= read -r _conf; do
                [[ -z "$_conf" ]] && continue
                [[ -e "$HOME/$_conf" ]] && mv "$HOME/$_conf" "$HOME/${_conf}.bak"
            done < <(grep -oP '(?<=existing target is neither a link nor a directory: ).*|(?<=existing target is not owned by stow: ).*' <<<"$_err")
            stow -t "$HOME" -d "$SENCIUM_DIR/config" "$_pkg" 2>/dev/null \
                && c_ok "linked: $_pkg (original saved as *.bak)" \
                || c_warn "$_pkg: linking still failed after backup"
        else
            # Normal setup run: keep whatever's already in $HOME as-is,
            # don't ask, don't overwrite — no conflict happens on a genuinely
            # fresh install anyway, and on an update you want your existing
            # data kept, not silently replaced.
            c_step "$_pkg: skipped, existing file(s) in \$HOME kept as-is"
        fi
    else
        c_warn "$_pkg: stow error — $_err"
    fi
done
