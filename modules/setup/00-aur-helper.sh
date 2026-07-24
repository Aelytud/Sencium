#!/usr/bin/env bash
# 00-aur-helper.sh — stellt paru bereit

c_title "AUR-Helper"

if command -v paru &>/dev/null; then
    c_ok "paru vorhanden"
else
    c_info "paru wird gebaut (base-devel + git nötig)..."
    sudo pacman -S --needed --noconfirm base-devel git || {
        c_err "base-devel/git konnten nicht installiert werden"
        return 1
    }
    _tmp=$(mktemp -d)
    if git clone --quiet https://aur.archlinux.org/paru-bin.git "$_tmp/paru-bin" \
       && (cd "$_tmp/paru-bin" && makepkg -si --noconfirm); then
        c_ok "paru installiert"
    else
        c_err "paru-Installation fehlgeschlagen"
        rm -rf "$_tmp"
        return 1
    fi
    rm -rf "$_tmp"
fi

# Vollständiges Update statt `pacman -Sy`: ein reines -Sy führt auf Arch zu
# Partial Upgrades und damit zu kaputten Abhängigkeiten.
if confirm "System jetzt aktualisieren (empfohlen vor der Installation)?"; then
    if ! paru -Syu --noconfirm; then
        # Häufigste Ursache: ein CachyOS-Mirror hat einen 404 auf ein Paket,
        # dessen lokaler Sync-Index schon veraltet ist (nichts, was das Skript
        # kaputt gemacht hätte). Ein erzwungener Voll-Resync (-Syyu statt -Syu)
        # behebt das meistens — einmal automatisch nachversuchen, statt gleich
        # aufzugeben.
        c_step "Update fehlgeschlagen — erzwinge vollen Datenbank-Resync und versuche erneut..."
        paru -Syyu --noconfirm || c_warn "Systemupdate nicht vollständig durchgelaufen — evtl. vorübergehendes Mirror-Problem, später erneut versuchen"
    fi
fi
