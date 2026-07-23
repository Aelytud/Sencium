#!/usr/bin/env bash
# 10-apps.sh — kategorienweise App-Auswahl

c_title "Apps"

# Anzeigename → Paketname
declare -A CAT_BROWSER=(
    ["Firefox"]="firefox"
    ["Zen Browser"]="zen-browser-bin"
    ["Brave"]="brave-bin"
    ["LibreWolf"]="librewolf-bin"
    ["Vivaldi"]="vivaldi"
    ["Chromium"]="chromium"
)
declare -A CAT_IDE=(
    ["VS Code"]="visual-studio-code-bin"
    ["VSCodium"]="vscodium-bin"
    ["Neovim"]="neovim"
    ["JetBrains Toolbox"]="jetbrains-toolbox"
    ["Zed"]="zed"
    ["Cursor"]="cursor-bin"
)
declare -A CAT_CHAT=(
    ["Vesktop (Discord, empfohlen)"]="vesktop-bin"
    ["Discord (offiziell)"]="discord"
    ["Telegram"]="telegram-desktop"
    ["Signal"]="signal-desktop"
    ["Element (Matrix)"]="element-desktop"
    ["Slack"]="slack-desktop"
)
declare -A CAT_MUSIC=(
    ["Spotify"]="spotify"
    ["Elisa"]="elisa"
    ["Strawberry"]="strawberry"
    ["Supersonic (Navidrome)"]="supersonic-desktop-bin"
    ["Feishin (Navidrome)"]="feishin-bin"
)
declare -A CAT_MISC=(
    ["OBS Studio"]="obs-studio"
    ["GIMP"]="gimp"
    ["Krita"]="krita"
    ["LibreOffice"]="libreoffice-fresh"
    ["VLC"]="vlc"
    ["mpv"]="mpv"
    ["Steam"]="steam"
    ["KeePassXC"]="keepassxc"
)

PKGS=()

# $1 = Überschrift, $2 = Name der assoziativen Array-Variable
pick_from_category() {
    local label="$1" arrname="$2"
    local -n _catmap="$arrname"
    local -a names=()
    local n
    # Alphabetisch sortiert — assoziative Arrays haben sonst zufällige Reihenfolge
    while IFS= read -r n; do names+=("$n"); done < <(printf '%s\n' "${!_catmap[@]}" | sort)

    local picked
    picked=$(choose_many "$label — Leertaste wählt aus, Enter bestätigt (leer = überspringen)" "${names[@]}")
    while IFS= read -r n; do
        [[ -z "$n" ]] && continue
        # ${..:-} schützt vor unbekannten Keys (siehe 30-widgets-effects.sh)
        local pkg="${_catmap[$n]:-}"
        [[ -z "$pkg" ]] && { c_warn "Unbekannte Auswahl übersprungen: $n"; continue; }
        PKGS+=("$pkg")
    done <<< "$picked"
}

pick_from_category "Browser"      CAT_BROWSER
pick_from_category "IDE / Editor" CAT_IDE
pick_from_category "Chat"         CAT_CHAT
pick_from_category "Musik"        CAT_MUSIC
pick_from_category "Sonstiges"    CAT_MISC

if [[ ${#PKGS[@]} -gt 0 ]]; then
    c_info "${#PKGS[@]} Paket(e) ausgewählt"
    try_install_many "${PKGS[@]}"
else
    c_info "Keine Apps ausgewählt"
fi

# --- Standardbrowser ------------------------------------------------------
# .desktop-Namen weichen teils stark vom Binary ab (brave → brave-browser,
# zen-browser-bin → zen), deshalb explizite Zuordnung statt "$binary.desktop".
declare -A BROWSER_DESKTOP=(
    ["firefox"]="firefox.desktop"
    ["zen-browser"]="zen.desktop"
    ["brave"]="brave-browser.desktop"
    ["librewolf"]="librewolf.desktop"
    ["vivaldi-stable"]="vivaldi-stable.desktop"
    ["chromium"]="chromium.desktop"
)

found_browsers=()
for bin in firefox zen-browser brave librewolf vivaldi-stable chromium; do
    command -v "$bin" &>/dev/null && found_browsers+=("$bin")
done

if [[ ${#found_browsers[@]} -gt 1 ]] && command -v xdg-settings &>/dev/null; then
    default_browser=$(choose_one "Mehrere Browser installiert — welcher als Standard?" "${found_browsers[@]}")
    if [[ -n "$default_browser" ]]; then
        desktop_file="${BROWSER_DESKTOP[$default_browser]:-${default_browser}.desktop}"
        if xdg-settings set default-web-browser "$desktop_file" 2>/dev/null; then
            c_ok "Standardbrowser: $default_browser"
        else
            c_warn "Standardbrowser konnte nicht gesetzt werden ($desktop_file nicht gefunden) — manuell in System Settings → Default Applications"
        fi
    fi
elif [[ ${#found_browsers[@]} -eq 1 ]]; then
    c_step "Nur ein Browser installiert (${found_browsers[0]}) — keine Auswahl nötig"
fi
