#!/usr/bin/env bash
# questions.sh — collect ALL interactive input up front
#
# The whole point: pick everything once at the start, then walk away while the
# rest of the setup runs unattended. Every choice here is stored in a SENCIUM_*
# global that the later modules read instead of prompting again.
#
# Sourced by install.sh before the setup/*.sh loop, in setup mode only.

c_title "Setup questions"
c_info "Answer these once — the rest of the setup then runs without further prompts."

# --- 1. System update ------------------------------------------------------
if confirm "Update the system first (recommended)?"; then
    SENCIUM_DO_UPDATE=1
else
    SENCIUM_DO_UPDATE=0
fi

# --- 2. Apps ---------------------------------------------------------------
# Display name → package name(s). Separate multiple packages with a space
# (e.g. "docker docker-compose") — split apart again when collecting them.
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
    ["Vesktop (Discord, recommended)"]="vesktop-bin"
    ["Discord (official)"]="discord"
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

# Order of categories in the combined menu ("Label:ArrayVariableName")
_cat_order=(
    "Browser:CAT_BROWSER"
    "IDE / Editor:CAT_IDE"
    "CLI Tools:CAT_CLI"
    "Chat:CAT_CHAT"
    "Music:CAT_MUSIC"
    "Creative & Productivity:CAT_CREATIVE"
    "Tools & Hardware:CAT_TOOLS"
    "Gaming & Modding:CAT_GAMING"
    "VPN:CAT_VPN"
    "Mail:CAT_MAIL"
    "Other:CAT_MISC"
)

# Display name → .desktop file, for setting the default browser. The names
# sometimes differ a lot from the binary (brave → brave-browser, zen → zen).
declare -A BROWSER_DESKTOP=(
    ["Firefox"]="firefox.desktop"
    ["Zen Browser"]="zen.desktop"
    ["Brave"]="brave-browser.desktop"
    ["LibreWolf"]="librewolf.desktop"
    ["Vivaldi"]="vivaldi-stable.desktop"
    ["Chromium"]="chromium.desktop"
)

declare -A APP_MAP=()
_menu=()
for _entry in "${_cat_order[@]}"; do
    _label="${_entry%%:*}"
    _arrname="${_entry#*:}"
    declare -n _catmap="$_arrname"

    _menu+=("── ${_label} ──")

    # Sorted alphabetically — associative arrays otherwise have random order
    _names=()
    while IFS= read -r _n; do _names+=("$_n"); done < <(printf '%s\n' "${!_catmap[@]}" | sort)
    for _n in "${_names[@]}"; do
        _menu+=("$_n")
        APP_MAP["$_n"]="${_catmap[$_n]}"
    done

    unset -n _catmap
done

_picked=$(choose_many "Apps — space to select, enter to confirm (empty = skip)" "${_menu[@]}")

SENCIUM_APP_PKGS=()
_selected_browsers=()
while IFS= read -r _n; do
    [[ -z "$_n" ]] && continue
    [[ "$_n" == "──"* ]] && continue
    _pkg="${APP_MAP[$_n]:-}"
    if [[ -z "$_pkg" ]]; then
        c_warn "Unknown selection skipped: $_n"
        continue
    fi
    # Deliberately split multiple packages per entry (e.g. "docker docker-compose")
    read -ra _pkgs <<< "$_pkg"
    SENCIUM_APP_PKGS+=("${_pkgs[@]}")
    # Note browser picks for the default-browser question below
    [[ -n "${BROWSER_DESKTOP[$_n]:-}" ]] && _selected_browsers+=("$_n")
done <<< "$_picked"

# --- 3. Default browser ----------------------------------------------------
# Asked here (among the browsers just selected) so nothing prompts mid-run.
SENCIUM_DEFAULT_BROWSER_DESKTOP=""
if [[ ${#_selected_browsers[@]} -eq 1 ]]; then
    SENCIUM_DEFAULT_BROWSER_DESKTOP="${BROWSER_DESKTOP[${_selected_browsers[0]}]}"
elif [[ ${#_selected_browsers[@]} -gt 1 ]]; then
    _db=$(choose_one "Which browser as default?" "${_selected_browsers[@]}")
    [[ -n "$_db" ]] && SENCIUM_DEFAULT_BROWSER_DESKTOP="${BROWSER_DESKTOP[$_db]:-}"
fi

# --- 4. Extra optional widgets ---------------------------------------------
# KDE plasmoids beyond the always-installed core + Nothing set. Installed
# only, placement left to the user.
declare -A CAT_WIDGETS=(
    ["Arch Update Notifier"]="plasma6-applets-arch-update-notifier"
    ["Blurred Wallpaper"]="plasma6-wallpapers-blurredwallpaper"
    ["Fokus (Pomodoro)"]="plasma6-applets-fokus"
    ["KDE Control Centre"]="plasma6-kde_controlcentre"
    ["Material You Colors"]="kde-material-you-colors"
    ["Panon (Audio Visualizer)"]="plasma6-applets-panon"
    ["Wallpaper Effects"]="plasma6-applets-wallpaper-effects"
    ["Weather Widget"]="plasma6-applets-weather-widget-3-git"
)

_wnames=()
while IFS= read -r _n; do _wnames+=("$_n"); done < <(printf '%s\n' "${!CAT_WIDGETS[@]}" | sort)

_picked_w=$(choose_many "Extra KDE widgets — installed only, placement up to you (empty = none)" "${_wnames[@]}")
SENCIUM_EXTRA_WIDGET_PKGS=()
while IFS= read -r _n; do
    [[ -z "$_n" ]] && continue
    _pkg="${CAT_WIDGETS[$_n]:-}"
    [[ -z "$_pkg" ]] && { c_warn "Unknown selection skipped: $_n"; continue; }
    SENCIUM_EXTRA_WIDGET_PKGS+=("$_pkg")
done <<< "$_picked_w"

# --- 5. Reboot at the end --------------------------------------------------
# Asked now so the run can finish completely unattended.
if confirm "Reboot automatically at the end (needed for the login-screen theme to apply)?"; then
    SENCIUM_DO_REBOOT=1
else
    SENCIUM_DO_REBOOT=0
fi

c_ok "All set — sit back, the rest runs on its own."
