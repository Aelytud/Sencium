#!/usr/bin/env bash
# backup.sh — aktuelle Konfiguration ins Repo sichern

c_title "Backup"

# Pfade relativ zu $HOME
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

    # Stow-Pakete behalten ihre Struktur, alles andere landet unter kde/
    case "$_rel" in
        .config/fish/*)      _dest="$SENCIUM_DIR/config/fish/$_rel" ;;
        .config/fastfetch/*) _dest="$SENCIUM_DIR/config/fastfetch/$_rel" ;;
        *)                   _dest="$SENCIUM_DIR/config/kde/$_rel" ;;
    esac

    # Nicht auf sich selbst kopieren.
    #
    # Der naheliegende Test `[[ -L "$_src" ]]` reicht NICHT: stow nutzt
    # Directory-Folding und verlinkt bei leerem Ziel gleich das ganze
    # Verzeichnis (~/.config/fish -> Repo). Die Datei darin ist dann keine
    # Symlink, liegt aber trotzdem schon im Repo — cp würde mit
    # "are the same file" abbrechen. Deshalb die aufgelösten Pfade vergleichen.
    if [[ "$(readlink -f "$_src")" == "$(readlink -f "$_dest" 2>/dev/null)" ]]; then
        c_step "$_rel liegt bereits im Repo (verlinkt)"
        continue
    fi

    mkdir -p "$(dirname "$_dest")"
    if cp -f "$_src" "$_dest"; then
        c_ok "$_rel"
        _saved=$((_saved+1))
    else
        c_warn "$_rel konnte nicht gesichert werden"
    fi
done

c_info "$_saved gesichert, $_skipped nicht vorhanden"
[[ $_saved -gt 0 ]] && c_manual "Nicht vergessen: git add/commit/push im sencium-Repo"
