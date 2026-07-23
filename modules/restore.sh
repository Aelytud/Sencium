#!/usr/bin/env bash
# restore.sh — gesicherte Konfiguration zurückspielen

c_title "Restore"

_kde_src="$SENCIUM_DIR/config/kde"

if [[ ! -d "$_kde_src" ]] && [[ ! -d "$SENCIUM_DIR/config/fish" ]]; then
    c_warn "Nichts zum Wiederherstellen — erst ein Backup anlegen"
    return 0
fi

c_note "Restore überschreibt bestehende Konfiguration (Originale werden als *.bak gesichert)"
confirm "Fortfahren?" || { c_info "Abgebrochen"; return 0; }

# --- KDE-Configs: kopieren (nicht stowen, s. 60-dotfiles-link.sh) ---------
if [[ -d "$_kde_src" ]]; then
    _n=0
    while IFS= read -r _f; do
        _rel="${_f#$_kde_src/}"
        _dst="$HOME/$_rel"
        mkdir -p "$(dirname "$_dst")"
        [[ -f "$_dst" ]] && cp -f "$_dst" "${_dst}.bak"
        cp -f "$_f" "$_dst" && { c_ok "$_rel"; _n=$((_n+1)); }
    done < <(find "$_kde_src" -type f)
    c_info "$_n KDE-Datei(en) wiederhergestellt"
fi

# --- Stow-Pakete ----------------------------------------------------------
source "$SENCIUM_DIR/modules/setup/60-dotfiles-link.sh"

c_info "Plasma neu starten, damit die Änderungen greifen:"
c_info "  systemctl --user restart plasma-plasmashell"
c_info "  (KWin-Einstellungen brauchen ggf. eine Neuanmeldung)"
