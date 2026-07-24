#!/usr/bin/env bash
# 50-wallpaper-manager.sh — Wallpaper vom Nextcloud-Share holen

c_title "Wallpaper"

NEXTCLOUD_SHARE_URL="https://cloud.na-network.com/s/moATsIRMvcXyTiS"
WALLPAPER_DIR="$HOME/Pictures/wallpapers"

require_cmd curl
require_cmd unzip
require_cmd file

mkdir -p "$WALLPAPER_DIR"

c_info "Lade von $NEXTCLOUD_SHARE_URL ..."
_dl=$(mktemp)

# -f: HTTP-Fehler als Exit-Code, -L: Redirects folgen (Nextcloud leitet um)
if curl -fL --connect-timeout 15 --retry 2 -o "$_dl" "${NEXTCLOUD_SHARE_URL}/download" 2>/dev/null; then
    # Ein Ordner-Share liefert ein Zip, ein Datei-Share die Datei selbst.
    # Deshalb den tatsächlichen Typ prüfen statt Zip anzunehmen.
    _type=$(file -b --mime-type "$_dl" 2>/dev/null || echo unknown)
    case "$_type" in
        application/zip)
            if unzip -oq "$_dl" -d "$WALLPAPER_DIR" 2>/dev/null; then
                _n=$(find "$WALLPAPER_DIR" -type f \
                     \( -iname '*.jpg' -o -iname '*.jpeg' -o -iname '*.png' \
                        -o -iname '*.webp' -o -iname '*.avif' \) | wc -l)
                c_ok "$_n Bild(er) in $WALLPAPER_DIR"
            else
                c_warn "Zip konnte nicht entpackt werden — Datei beschädigt?"
            fi
            ;;
        image/*)
            cp "$_dl" "$WALLPAPER_DIR/wallpaper_$(date +%s).${_type##*/}"
            c_ok "Einzelbild nach $WALLPAPER_DIR gelegt"
            ;;
        text/html)
            c_warn "Share lieferte HTML statt Datei — Link evtl. passwortgeschützt oder abgelaufen"
            ;;
        *)
            c_warn "Unerwarteter Dateityp vom Share ($_type) — bitte Link prüfen"
            ;;
    esac
else
    c_warn "Download fehlgeschlagen — Share-Link/Netzwerk prüfen ($NEXTCLOUD_SHARE_URL)"
fi
rm -f "$_dl"

# --- Wallpaper-Manager ----------------------------------------------------
_wp_mode=$(choose_one "Wallpaper-Verwaltung?" \
    "Variety (automatische Rotation)" \
    "Plasma-Diashow (nativ, kein Extra-Tool)" \
    "Nichts weiter")

case "$_wp_mode" in
    "Variety"*)
        if try_install variety; then
            # Varietys Config ist umfangreich und wird von der App selbst
            # geschrieben. Sie hier zu überschreiben würde die App-Einstellungen
            # zerlegen — deshalb nur den Ordner nennen, nicht reinschreiben.
            c_manual "In Variety: Preferences → Images → Folder hinzufügen → $WALLPAPER_DIR"
        fi
        ;;
    "Plasma-Diashow"*)
        c_manual "Rechtsklick Desktop → Desktop konfigurieren → Wallpaper-Typ 'Diashow' → $WALLPAPER_DIR"
        ;;
    *)
        c_step "übersprungen"
        ;;
esac
