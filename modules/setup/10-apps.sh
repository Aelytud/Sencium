#!/usr/bin/env bash
# 10-apps.sh — eine grosse App-Auswahl mit Kategorien-Trennern
#
# Ein einziger gum choose statt vieler einzelner Bildschirme: "── Kategorie ──"
# Zeilen sind rein optische Trenner für die Übersicht, tauchen nicht in
# APP_MAP auf und werden beim Auswerten stillschweigend übersprungen, falls
# versehentlich mitgewählt (kein Fehler, keine Warnung).

c_title "Apps"

# Anzeigename → Paketname(s). Mehrere Pakete durch Leerzeichen trennen
# (z.B. "docker docker-compose") — werden beim Sammeln aufgesplittet.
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
    ["Antigravity"]="antigravity"
)
declare -A CAT_CLI=(
    ["Claude Code"]="claude-code"
    ["ripgrep"]="ripgrep"
    ["fd"]="fd"
    ["bat"]="bat"
    ["eza"]="eza"
    ["fzf"]="fzf"
    ["zoxide"]="zoxide"
    ["starship"]="starship"
    ["lazygit"]="lazygit"
    ["GitHub CLI"]="github-cli"
    ["btop"]="btop"
    ["direnv"]="direnv"
    ["Docker"]="docker docker-compose"
    ["tmux"]="tmux"
    ["yazi"]="yazi"
    ["tealdeer (tldr)"]="tealdeer"
)
declare -A CAT_CHAT=(
    ["Vesktop (Discord, empfohlen)"]="vesktop-bin"
    ["Discord (offiziell)"]="discord"
    ["Telegram"]="telegram-desktop"
    ["Signal"]="signal-desktop"
    ["Element (Matrix)"]="element-desktop"
    ["Slack"]="slack-desktop"
    ["ZapZap (WhatsApp)"]="zapzap"
)
declare -A CAT_MUSIC=(
    ["Spotify"]="spotify"
    ["Elisa"]="elisa"
    ["Strawberry"]="strawberry"
    ["Supersonic (Navidrome)"]="supersonic-desktop-bin"
    ["Feishin (Navidrome)"]="feishin-bin"
)
declare -A CAT_CREATIVE=(
    ["GIMP"]="gimp"
    ["Krita"]="krita"
    ["Audacity"]="audacity"
    ["OBS Studio"]="obs-studio"
    ["LibreOffice"]="libreoffice-fresh"
    ["OnlyOffice"]="onlyoffice-bin"
    ["Obsidian"]="obsidian"
    ["FileZilla"]="filezilla"
)
declare -A CAT_TOOLS=(
    ["KeePassXC"]="keepassxc"
    ["Bitwarden"]="bitwarden"
    ["OpenRGB"]="openrgb"
    ["LM Studio"]="lmstudio-bin"
    ["Ultimaker Cura"]="cura-bin"
)
declare -A CAT_GAMING=(
    ["Steam"]="steam"
    ["Modrinth"]="modrinth-app"
    ["CurseForge"]="curseforge"
)
declare -A CAT_VPN=(
    ["ProtonVPN"]="proton-vpn-gtk-app"
    ["Mullvad VPN"]="mullvad-vpn-bin"
    ["NordVPN"]="nordvpn-bin"
    ["WireGuard Tools"]="wireguard-tools"
    ["OpenVPN"]="openvpn networkmanager-openvpn"
)
declare -A CAT_MAIL=(
    ["Thunderbird"]="thunderbird"
    ["Betterbird"]="betterbird-bin"
    ["Mailspring"]="mailspring"
    ["Geary"]="geary"
)
declare -A CAT_MISC=(
    ["VLC"]="vlc"
    ["mpv"]="mpv"
)

# Reihenfolge der Kategorien im kombinierten Menü ("Label:Array-Variablenname")
_cat_order=(
    "Browser:CAT_BROWSER"
    "IDE / Editor:CAT_IDE"
    "CLI-Tools:CAT_CLI"
    "Chat:CAT_CHAT"
    "Musik:CAT_MUSIC"
    "Kreativ & Produktivität:CAT_CREATIVE"
    "Tools & Hardware:CAT_TOOLS"
    "Gaming & Modding:CAT_GAMING"
    "VPN:CAT_VPN"
    "Mail:CAT_MAIL"
    "Sonstiges:CAT_MISC"
)

declare -A APP_MAP=()
_menu=()
for _entry in "${_cat_order[@]}"; do
    _label="${_entry%%:*}"
    _arrname="${_entry#*:}"
    declare -n _catmap="$_arrname"

    _menu+=("── ${_label} ──")

    # Alphabetisch sortiert — assoziative Arrays haben sonst zufällige Reihenfolge
    _names=()
    while IFS= read -r _n; do _names+=("$_n"); done < <(printf '%s\n' "${!_catmap[@]}" | sort)
    for _n in "${_names[@]}"; do
        _menu+=("$_n")
        APP_MAP["$_n"]="${_catmap[$_n]}"
    done

    unset -n _catmap
done

_picked=$(choose_many "Apps — Leertaste wählt aus, Enter bestätigt (leer = überspringen)" "${_menu[@]}")

PKGS=()
while IFS= read -r _n; do
    [[ -z "$_n" ]] && continue
    [[ "$_n" == "──"* ]] && continue
    _pkg="${APP_MAP[$_n]:-}"
    if [[ -z "$_pkg" ]]; then
        c_warn "Unbekannte Auswahl übersprungen: $_n"
        continue
    fi
    # Mehrere Pakete pro Eintrag bewusst aufsplitten (z.B. "docker docker-compose")
    read -ra _pkgs <<< "$_pkg"
    PKGS+=("${_pkgs[@]}")
done <<< "$_picked"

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
