#!/usr/bin/env bash
# 50-wallpaper-manager.sh — Wallpaper holen + automatisch als Diashow setzen
#
# TEMPORÄR: der ursprüngliche Nextcloud-Share ist aktuell offline. Bis er
# wieder erreichbar ist, dient dieses kleine, MIT-artig lizenzierte Repo als
# Platzhalterquelle (nur ~4 MB, 34 Bilder @1920x1080):
# https://github.com/LagrangianLad/arch-minimal-wallpapers
# Sobald der eigene Share wieder läuft, hier zurückwechseln.

c_title "Wallpaper"

WALLPAPER_REPO="https://github.com/LagrangianLad/arch-minimal-wallpapers.git"
WALLPAPER_DIR="$HOME/Pictures/wallpapers"

mkdir -p "$WALLPAPER_DIR"

if find "$WALLPAPER_DIR" -maxdepth 1 -iname '*.png' -print -quit 2>/dev/null | grep -q .; then
    c_step "Wallpaper bereits vorhanden in $WALLPAPER_DIR"
else
    c_info "Hole Wallpaper (Platzhalter-Repo, siehe Kommentar oben)..."
    _tmp=$(mktemp -d)
    if git clone --quiet --depth 1 "$WALLPAPER_REPO" "$_tmp" 2>/dev/null; then
        _n=0
        while IFS= read -r _img; do
            cp -f "$_img" "$WALLPAPER_DIR/" && _n=$((_n+1))
        done < <(find "$_tmp/wallpapers/full-hd" -maxdepth 1 -iname '*.png' 2>/dev/null)

        if [[ $_n -gt 0 ]]; then
            c_ok "$_n Bild(er) nach $WALLPAPER_DIR"
        else
            c_warn "Wallpaper-Repo enthielt keine Bilder — Struktur geändert? ($WALLPAPER_REPO)"
        fi
    else
        c_warn "Wallpaper-Repo nicht erreichbar ($WALLPAPER_REPO)"
    fi
    rm -rf "$_tmp"
fi

# --- Automatisch als Diashow setzen ----------------------------------------
# Nur wenn noch das Standard-Hintergrundbild (org.kde.image) aktiv ist — sonst
# würde ein bereits eingerichtetes Wallpaper-Setup (z.B. ein Video-Wallpaper-
# Plugin) überschrieben. In dem Fall bleiben die Bilder einfach im Ordner
# bereit, für das vorhandene Tool von Hand nachzutragen.
if ! command -v qdbus6 &>/dev/null || ! pgrep -x plasmashell &>/dev/null; then
    c_info "Keine laufende Plasma-Session gefunden — Bilder liegen bereit in $WALLPAPER_DIR"
else
    _script=$(cat <<JS
var ds = desktops();
var changed = 0;
for (var i = 0; i < ds.length; i++) {
    if (ds[i].wallpaperPlugin == "org.kde.image") {
        ds[i].wallpaperPlugin = "org.kde.slideshow";
        ds[i].currentConfigGroup = ["Wallpaper", "org.kde.slideshow", "General"];
        ds[i].writeConfig("SlidePaths", "$WALLPAPER_DIR");
        ds[i].writeConfig("SlideInterval", 1800);
        changed++;
    }
}
print(changed);
JS
)
    _changed=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$_script" 2>/dev/null)
    if [[ "${_changed:-0}" =~ ^[0-9]+$ ]] && [[ "$_changed" -gt 0 ]]; then
        c_ok "Plasma-Diashow eingerichtet ($_changed Bildschirm(e), $WALLPAPER_DIR, alle 30 Min.)"
    else
        c_info "Wallpaper-Plugin ist bereits individuell gesetzt — nicht überschrieben. Bilder liegen bereit in $WALLPAPER_DIR"
    fi
fi

# --- Sperrbildschirm ---------------------------------------------------
# Ohne eigenes Bild zeigt Plasma den Standard-Breeze-Hintergrund. Nur setzen,
# wenn noch nichts Eigenes hinterlegt ist (kein Überschreiben einer schon
# angepassten Sperrbildschirm-Konfiguration).
_lock_img=$(kreadconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper \
    --group org.kde.image --group General --key Image 2>/dev/null)
if [[ -z "$_lock_img" ]]; then
    _first_wp=$(find "$WALLPAPER_DIR" -maxdepth 1 -iname '*.png' 2>/dev/null | sort | head -1)
    if [[ -n "$_first_wp" ]]; then
        kwriteconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin org.kde.image
        kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper \
            --group org.kde.image --group General --key Image "$_first_wp" \
            && c_ok "Sperrbildschirm-Hintergrund gesetzt ($(basename "$_first_wp"))" \
            || c_manual "Sperrbildschirm-Hintergrund manuell setzen: System Settings → Screen Locking"
    fi
else
    c_step "Sperrbildschirm hat bereits ein eigenes Hintergrundbild — nicht überschrieben"
fi
