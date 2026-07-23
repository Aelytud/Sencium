#!/usr/bin/env bash
# 60-dotfiles-link.sh — config/<paket>/ nach $HOME verlinken (GNU Stow)
#
# Nur Configs, die *nur* von uns geschrieben werden (fish, fastfetch).
# KDE-Configs werden bewusst NICHT gestowt: Plasma schreibt kwinrc &
# kdeglobals zur Laufzeit selbst und ersetzt sie dabei — ein Symlink ins
# Repo würde dabei überschrieben oder das Repo unbemerkt verändert.
# Die werden in backup.sh/restore.sh kopiert statt verlinkt.

c_title "Dotfiles verlinken"

try_install stow || return 1

shopt -s nullglob
_pkgs=()
for _d in "$SENCIUM_DIR"/config/*/; do
    _name=$(basename "$_d")
    [[ "$_name" == "kde" ]] && continue   # siehe Kommentar oben
    _pkgs+=("$_name")
done
shopt -u nullglob

if [[ ${#_pkgs[@]} -eq 0 ]]; then
    c_info "Nichts zu verlinken (config/ ist leer)"
    return 0
fi

for _pkg in "${_pkgs[@]}"; do
    _err=$(stow -t "$HOME" -d "$SENCIUM_DIR/config" "$_pkg" 2>&1) && {
        c_ok "verlinkt: $_pkg"
        continue
    }
    # Häufigster Fall: die Datei existiert bereits als echte Datei.
    # stow kennt dafür zwei Meldungen, je nachdem ob das Ziel ein Symlink
    # eines anderen Pakets ist oder eine gewöhnliche Datei.
    if grep -q 'existing target' <<<"$_err"; then
        if confirm "$_pkg: vorhandene Datei(en) in \$HOME im Weg. Sichern als *.bak und ersetzen?"; then
            while IFS= read -r _conf; do
                [[ -z "$_conf" ]] && continue
                [[ -e "$HOME/$_conf" ]] && mv "$HOME/$_conf" "$HOME/${_conf}.bak"
            done < <(grep -oP '(?<=existing target is neither a link nor a directory: ).*|(?<=existing target is not owned by stow: ).*' <<<"$_err")
            stow -t "$HOME" -d "$SENCIUM_DIR/config" "$_pkg" 2>/dev/null \
                && c_ok "verlinkt: $_pkg (Original als *.bak gesichert)" \
                || c_warn "$_pkg: Verlinken auch nach Sicherung fehlgeschlagen"
        else
            c_warn "$_pkg: übersprungen (Konflikt in \$HOME)"
        fi
    else
        c_warn "$_pkg: stow-Fehler — $_err"
    fi
done
