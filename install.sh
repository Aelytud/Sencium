#!/usr/bin/env bash
# sencium — install / update script
#
# One command for both: first install and update. Every step checks for
# itself what is already there (package installed? symlink correct? config
# identical?) and skips or updates accordingly.
#
#   ./install.sh              Setup — installs or updates everything
#   ./install.sh status       Show what has drifted (changes nothing)
#   ./install.sh help         Options
#
# No `set -e`: one failed optional package shouldn't abort the whole run.
# Errors are handled per step and collected at the end.
set -uo pipefail

SENCIUM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/sencium"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/sencium"

# --- Options ----------------------------------------------------------
ASSUME_YES=0          # no prompts, take the defaults
# Everything the script might ask about is a tri-state here:
# -1 = ask at the start, 0 = no, 1 = yes. Questions are asked only in
# collect_answers(), so the rest of the run can go through unattended.
UPDATE_WIDGETS=-1     # pull widget sources from upstream first?
SYS_UPDATE=-1         # paru -Syu before installing?
SET_LOGIN_SHELL=-1    # make fish the login shell?
RESTART_PLASMA=-1     # allowed to stop and restart plasmashell?
DO_REBOOT=-1          # reboot at the end?
RGB=-1                # RGB setup (OpenRGB + effects)? -1 = ask (default: no)
DECK=-1               # Stream Deck pages (OpenDeck)? -1 = ask (default: no)
ALIGN=-1              # experimental speech recognition for lyrics? -1 = as remembered (default: no)
DECK_EXPLICIT=0       # came from --streamdeck/--no-streamdeck or interactive prompt
RGB_EXPLICIT=0        # RGB came from --rgb/--no-rgb or interactive prompt
SKIP_APPS=-1          # -1 = ask (default: install apps)
PANEL_MODE=""         # "normal" (always visible) or "oled" (auto-hide); "" = ask
RECONFIGURE=0         # ask the remembered machine settings again
SKIP_PACKAGES=0
SKIP_CONFIGS=0
SKIP_WIDGETS=0
DRY_RUN=0

# ======================================================================
# Output
# ======================================================================
if [[ -t 1 ]]; then
    B=$'\e[1m'; DIM=$'\e[2m'; R=$'\e[0m'
    RED=$'\e[31m'; GRN=$'\e[32m'; YLW=$'\e[33m'; BLU=$'\e[34m'; CYN=$'\e[36m'; GRY=$'\e[90m'
else
    B=""; DIM=""; R=""; RED=""; GRN=""; YLW=""; BLU=""; CYN=""; GRY=""
fi

WARNINGS=()
CHANGED=()          # what this run actually changed
ERRORS=0            # real errors -> exit code 1, so the run can be scripted
NEEDS_PLASMA_RESTART=0
PLASMA_STOPPED=0    # plasmashell was stopped for writing -> must come back
PREV_WALLPAPER=""   # desktop wallpaper before that stop, restored afterwards
NEEDS_RELOGIN=0
NEEDS_REBOOT=0      # e.g. after switching the login manager
STEP_NUM=0

say()   { printf '%s\n' "$*"; }
step()  {
    ((STEP_NUM++))
    local title="$*"
    local pad=$(( 44 - ${#title} ))
    (( pad < 4 )) && pad=4
    local line; printf -v line '%*s' "$pad" ''; line="${line// /─}"
    printf '\n%s[%02d]%s %s%s%s %s%s%s\n' "$CYN$B" "$STEP_NUM" "$R" "$B" "$title" "$R" "$GRY" "$line" "$R"
}
ok()    { printf '  %s✓%s %s\n' "$GRN" "$R" "$*"; }
skip()  { printf '  %s·%s %s%s%s\n' "$DIM" "$R" "$DIM" "$*" "$R"; }
info()  { printf '  %s→%s %s\n' "$CYN" "$R" "$*"; }
warn()  { printf '  %s!%s %s\n' "$YLW" "$R" "$*"; WARNINGS+=("$*"); }
err()   { printf '  %s✗%s %s\n' "$RED" "$R" "$*" >&2; WARNINGS+=("$*"); ((ERRORS++)); }
note()  { CHANGED+=("$*"); }

ask() {
    # ask "Question?" default(y|n) -> 0 = yes, 1 = no
    local prompt="$1" default="${2:-n}" reply hint
    [[ "$default" == "y" ]] && hint="[Y/n]" || hint="[y/N]"
    if (( ASSUME_YES )) || [[ ! -t 0 ]]; then
        [[ "$default" == "y" ]] && return 0 || return 1
    fi
    read -r -p "$(printf '%s?%s %s %s ' "$YLW" "$R" "$prompt" "$hint")" reply
    reply="${reply:-$default}"
    [[ "${reply,,}" == y* ]]
}

# Explanation for a question — dropped when nobody is going to be asked anyway.
explain() {
    (( ASSUME_YES )) && return 0
    [[ -t 0 ]] || return 0
    local line
    printf '\n'
    for line in "$@"; do printf '  %s%s%s\n' "$DIM" "$line" "$R"; done
}


# ======================================================================
# Machine settings
# ======================================================================
# Answers that describe the machine rather than the run (panel style, RGB,
# apps, AI key) are asked once and kept in ~/.config/sencium/install.conf —
# outside the repo, so every machine keeps its own. Flags override and update
# them; --reconfigure asks again. The file is plain key=value:
#
#   panel=normal|oled     taskbar always visible, or auto-hiding (OLED)
#   shell=yes|no          sencium shell instead of the Plasma panel; switch it
#                         with bin/sencium-shell on|off
#   rgb=yes|no            OpenRGB + effects
#   streamdeck=yes|no     OpenDeck + the sencium pages for a Stream Deck
#   lyrics_align=yes|no   experimental, never asked: speech recognition that learns word times (2 GB)
#   apps=yes|no           install the desktop applications
#   ai_shortcut=Meta+A    key for the AI overlay instead of Copilot/F23;
#                         taken away from any other action that holds it
#   mouse_scroll_factor=1.0       scroll speed multiplier for mice (default: 1.0)
#   touchpad_scroll_factor=0.35   scroll speed multiplier for touchpads (default: 0.35)
SETTINGS_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/sencium/install.conf"
declare -A SETTINGS=()

load_settings() {
    [[ -f "$SETTINGS_FILE" ]] || return 0
    local key value
    while IFS='=' read -r key value; do
        key="${key//[[:space:]]/}"
        [[ -z "$key" || "$key" == \#* ]] && continue
        value="${value#"${value%%[![:space:]]*}"}"
        value="${value%"${value##*[![:space:]]}"}"
        SETTINGS["$key"]="$value"
    done < "$SETTINGS_FILE"
}

setting() { printf '%s' "${SETTINGS[$1]:-}"; }

save_setting() {
    local key="$1" value="$2" tmp
    [[ "${SETTINGS[$key]:-}" == "$value" ]] && return 0
    SETTINGS["$key"]="$value"
    (( DRY_RUN )) && return 0
    mkdir -p "$(dirname "$SETTINGS_FILE")"
    [[ -f "$SETTINGS_FILE" ]] \
        || printf '# sencium — machine settings for install.sh (not part of the repo)\n' > "$SETTINGS_FILE"
    tmp="$(mktemp)"
    K="$key" V="$value" awk '
        { k = $0; sub(/=.*/, "", k); gsub(/[[:space:]]/, "", k) }
        k == ENVIRON["K"] { print ENVIRON["K"] "=" ENVIRON["V"]; done = 1; next }
        { print }
        END { if (!done) print ENVIRON["K"] "=" ENVIRON["V"] }
    ' "$SETTINGS_FILE" > "$tmp" && mv "$tmp" "$SETTINGS_FILE"
}

# choose "Question" default option... -> prints the picked option
choose() {
    local prompt="$1" default="$2" reply opt; shift 2
    if (( ASSUME_YES )) || [[ ! -t 0 ]]; then printf '%s' "$default"; return; fi
    while true; do
        read -r -p "$(printf '%s?%s %s [%s] ' "$YLW" "$R" "$prompt" "$(IFS=/; echo "$*")")" reply
        reply="${reply:-$default}"
        for opt in "$@"; do
            [[ "${reply,,}" == "$opt" || ( -n "$reply" && "$opt" == "${reply,,}"* ) ]] \
                && { printf '%s' "$opt"; return; }
        done
    done
}

banner() {
    # figlet font "speed" at full width (figlet -W -f speed SENCIUM).
    printf '\n%s' "$B"
    cat <<'EOF'
  _______________________   ________________________  ________  ___
  __  ___/___  ____/___  | / /__  ____/____  _/__  / / /___   |/  /
  _____ \ __  __/   __   |/ / _  /      __  /  _  / / / __  /|_/ /
  ____/ / _  /___   _  /|  /  / /___   __/ /   / /_/ /  _  /  / /
  /____/  /_____/   /_/ |_/   \____/   /___/   \____/   /_/  /_/
EOF
    printf '%s' "$R"
    printf '%s  dotfiles · CachyOS + KDE Plasma 6%s\n\n' "$DIM" "$R"
}

# ======================================================================
# Package lists
# ======================================================================

# Tools this setup needs itself (terminal, editor, shell, fonts, and
# everything the shipped configs rely on). wl-clipboard: Claude Code reads
# pasted images through wl-paste on Wayland.
PKGS_CORE=(
    alacritty micro fastfetch fish konsole
    eza bat hwinfo expac wl-clipboard python-dbus python-gobject python-numpy libpulse
    git jq rsync ripgrep wget unzip openssh
    kde-gtk-config xsettingsd kdeplasma-addons
    ttf-meslo-nerd otf-geist noto-fonts noto-fonts-emoji ttf-liberation
    plasma-browser-integration kdeconnect spectacle
)

# Theming: icons and cursors come from the AUR instead of a 100 MB blob in the
# repo. volantes-cursors is missing here on purpose: its AUR build renders the
# cursors with Inkscape and dies without a D-Bus session on a
# Gio::DBus::Error. It happens to be the active cursor, so it ships
# pre-rendered in the repo (2.8 MB).
# plasma6-wallpapers-smart-video-wallpaper-reborn plays the video wallpapers
# that bin/sencium-wallpaper picks.
PKGS_THEME=(
    tela-icon-theme
    miku-cursor-theme
    plasma6-wallpapers-smart-video-wallpaper-reborn
    wallpaper-engine-kde-plugin-new-fork  # interactive Scene and Web wallpapers
    quickshell ffmpeg         # wallpaper switcher + its video thumbnails
    pacman-contrib            # checkupdates, paccache, pacdiff (bin/sencium-update)
    gst-plugin-pipewire gst-plugins-base # adaptive visualizer text
    steamdepotdownloader-bin  # Wallpaper Engine Workshop downloader (bin/sencium-workshop)
)

# Login screen: SDDM with the custom Sencium Noir Qt6 theme (Wayland + KWin).
PKGS_LOGIN=(
    sddm
    qt6-multimedia qt6-multimedia-ffmpeg
)

# Stream Deck: OpenDeck, plus what bin/sencium-deck draws the keys with and
# what the live keys run on. Only with DECK=1.
PKGS_DECK=(
    opendeck librsvg nodejs gpu-screen-recorder
)

# RGB: OpenRGB server + key presses for sencium-rgbd. Only with RGB=1 —
# a machine without RGB hardware gets neither the packages nor the services.
PKGS_RGB=(
    openrgb python-evdev
)

# Apps installed by hand on top of this setup.
PKGS_APPS=(
    firefox helium-browser-bin thunderbird
    vim zed visual-studio-code-electron-bin claude-code
    antigravity-ide antigravity-cli
    obsidian onlyoffice-bin bitwarden
    discord element zapzap
    spotify audacity obs-studio krita pulsemeeter
    steam modrinth-app
    nuvio-desktop-bin filezilla
    nordvpn-bin nordvpn-gui-bin
)

# ======================================================================
# Config manifest — single source of truth
# ======================================================================

# App configs: symlink repo -> ~/.config. Changes land directly in the repo
# and show up in `git status`.
# Format: "<path-in-repo>|<target-relative-to-$HOME>"
# The shell comes as a single file instead of the whole directory:
# ~/.config/fish also holds fish_variables and everything fisher installs
# there — a symlink to the repo directory would swallow all of that.
LINKS=(
    "config/alacritty|.config/alacritty"
    "config/micro|.config/micro"
    "config/fastfetch|.config/fastfetch"
    "config/fish/config.fish|.config/fish/config.fish"
    # The whole directory instead of settings.json alone: Zed saves via
    # temp+rename, so a symlink to the file would be gone afterwards. Inside a
    # linked directory that doesn't matter — and keymap.json, tasks.json & co.
    # end up in the repo automatically later.
    "config/zed|.config/zed"
    # Fix Chromium/Helium Wayland touchpad scroll overspeed.
    "config/helium/helium-browser-flags.conf|.config/helium-browser-flags.conf"
    # Map hardware Copilot key (XF86Assistant, unknown to Qt6) -> F23 for KGlobalAccel.
    "config/xkb/rules/evdev|.config/xkb/rules/evdev"
    "config/xkb/symbols/sencium|.config/xkb/symbols/sencium"
)

# KDE and GTK configs: copy, don't link. Plasma and kde-gtk-config rewrite
# these files via temp+rename — a symlink would be gone afterwards.
COPIES=(
    "config/kde/kdeglobals|.config/kdeglobals"
    "config/kde/kdedefaults/kdeglobals|.config/kdedefaults/kdeglobals"
    "config/kde/breezerc|.config/breezerc"
    "config/kde/ksmserverrc|.config/ksmserverrc"
    "config/kde/kwinrc|.config/kwinrc"
    "config/kde/plasmarc|.config/plasmarc"
    "config/kde/plasmashellrc|.config/plasmashellrc"
    "config/kde/ksplashrc|.config/ksplashrc"
    "config/kde/kcminputrc|.config/kcminputrc"
    "config/kde/krunnerrc|.config/krunnerrc"
    "config/kde/plasma-org.kde.plasma.desktop-appletsrc|.config/plasma-org.kde.plasma.desktop-appletsrc"
    "config/kde/dolphinrc|.config/dolphinrc"
    "config/kde/konsolerc|.config/konsolerc"
    "config/kde/kglobalshortcutsrc|.config/kglobalshortcutsrc"
    "config/kde/spectaclerc|.config/spectaclerc"
    "config/gtk/gtk-3.0/settings.ini|.config/gtk-3.0/settings.ini"
    "config/gtk/gtk-4.0/settings.ini|.config/gtk-4.0/settings.ini"
    "config/gtk/xsettingsd/xsettingsd.conf|.config/xsettingsd/xsettingsd.conf"
    "config/environment.d/10-bitwarden-ssh-agent.conf|.config/environment.d/10-bitwarden-ssh-agent.conf"
    # Wallpaper, workshop, theme & AI switchers (Quickshell) — Meta+Shift+W / T / Copilot.
    "config/applications/sencium-wallpaper-switcher.desktop|.local/share/applications/sencium-wallpaper-switcher.desktop"
    "config/applications/sencium-wallpaper-switcher-private.desktop|.local/share/applications/sencium-wallpaper-switcher-private.desktop"
    "config/applications/sencium-wallpaper-workshop.desktop|.local/share/applications/sencium-wallpaper-workshop.desktop"
    "config/applications/sencium-theme-switcher.desktop|.local/share/applications/sencium-theme-switcher.desktop"
    "config/applications/sencium-ai-ask.desktop|.local/share/applications/sencium-ai-ask.desktop"
    "config/applications/sencium-settings.desktop|.local/share/applications/sencium-settings.desktop"
    # Music island + floating lyrics (Quickshell), started with the session.
    "config/autostart/sencium-music.desktop|.config/autostart/sencium-music.desktop"
    "config/autostart/sencium-wallpaper-audio.desktop|.config/autostart/sencium-wallpaper-audio.desktop"
    # Audio channels for Pulsemeeter (bin/sencium-mixer)
    "config/autostart/sencium-mixer.desktop|.config/autostart/sencium-mixer.desktop"
    # Helium's own icon fills the whole 256 px, the Tela icons around it in the
    # panel only about 208 — this copy has the same margin. Tela has no Helium
    # icon, so the lookup falls through to hicolor, and ~/.local comes first.
    "icons/helium-browser.png|.local/share/icons/hicolor/256x256/apps/helium-browser.png"
)

# RGB presets for the app menu/KRunner ("rgb") — only deployed with RGB=1,
# a launcher without the lights behind it would be useless.
RGB_COPIES=(
    "config/applications/sencium-rgb-magma.desktop|.local/share/applications/sencium-rgb-magma.desktop"
    "config/applications/sencium-rgb-off.desktop|.local/share/applications/sencium-rgb-off.desktop"
)

# Starts OpenDeck in the background — only deployed with DECK=1.
DECK_COPIES=(
    "config/autostart/sencium-deck.desktop|.config/autostart/sencium-deck.desktop"
    # Lets Quickshell record a screen (bin/sencium-record)
    "config/applications/sencium-shell.desktop|.local/share/applications/sencium-shell.desktop"
)

# Bitwarden Desktop ships its own SSH agent. The socket path is fixed, but
# the agent has to be switched on in the app (GUI, see below).
BW_SSH_SOCK="$HOME/.bitwarden-ssh-agent.sock"

# Files that contain the repo path (wallpapers, launchers). The repo holds the
# placeholder __SENCIUM_DIR__ instead, replaced on deploy — so the repo also
# works under a different path or user name.
TEMPLATED=(
    ".config/plasma-org.kde.plasma.desktop-appletsrc"
    ".local/share/applications/sencium-wallpaper-switcher.desktop"
    ".local/share/applications/sencium-wallpaper-switcher-private.desktop"
    ".local/share/applications/sencium-wallpaper-workshop.desktop"
    ".local/share/applications/sencium-theme-switcher.desktop"
    ".local/share/applications/sencium-ai-ask.desktop"
    ".config/autostart/sencium-music.desktop"
    ".config/autostart/sencium-wallpaper-audio.desktop"
    ".config/autostart/sencium-mixer.desktop"
    ".local/share/applications/sencium-settings.desktop"
    ".local/share/applications/sencium-rgb-magma.desktop"
    ".local/share/applications/sencium-rgb-off.desktop"
)

# Themes: repo directory -> target under ~/.local/share
THEME_ASSETS=(
    "themes/aurorae/MoeDark|.local/share/aurorae/themes/MoeDark"
    "themes/look-and-feel/quarkssplashdarkerp6|.local/share/plasma/look-and-feel/quarkssplashdarkerp6"
    "themes/look-and-feel/sencium.noir.desktop|.local/share/plasma/look-and-feel/sencium.noir.desktop"
    "themes/plasma/SenciumGlass|.local/share/plasma/desktoptheme/SenciumGlass"
    "themes/kwin/tabbox/sencium-switcher|.local/share/kwin/tabbox/sencium-switcher"
    "themes/cursors/volantes_light_cursors|.icons/volantes_light_cursors"
)

# Widget sources: "<repo-directory>|<glob of the plasmoid folders>"
WIDGET_SOURCES=(
    "widgets/nothing-kde-widgets|packages/*"
    "widgets/poor-nothing-kde-widgets|widgets/*"
    "widgets|sencium-panel-delay"
)

# ======================================================================
# Helpers
# ======================================================================

is_templated() {
    local target="$1" t
    for t in "${TEMPLATED[@]}"; do [[ "$t" == "$target" ]] && return 0; done
    return 1
}

# Replace a placeholder — deliberately with bash string substitution instead
# of sed: the repo path is arbitrary text and would break as a sed pattern or
# replacement on characters like & . * [ |. The `printf x` suffix protects the
# trailing newlines that $( ) would otherwise strip.
substitute() {
    local file="$1" from="$2" to="$3" content
    content="$(cat "$file"; printf x)"; content="${content%x}"
    printf '%s' "${content//"$from"/$to}"
}

# The desktop containments in the appletsrc are tied to the ID of the active
# Plasma activity. That ID is rolled anew on every install — a hard-coded ID
# never matches on a fresh machine, Plasma then ignores the desktops from the
# repo and creates empty new ones. So the repo holds __SENCIUM_ACTIVITY__,
# and the real ID goes in on deploy.
CACHED_ACTIVITY=""
CACHED_ACTIVITY_SET=0

current_activity() {
    if (( CACHED_ACTIVITY_SET )); then
        printf '%s' "$CACHED_ACTIVITY"
        return
    fi
    local raw
    raw="$(gdbus call --session --dest org.kde.ActivityManager \
             --object-path /ActivityManager/Activities \
             --method org.kde.ActivityManager.Activities.CurrentActivity 2>/dev/null)" || raw=""
    raw="${raw#\(\'}"; raw="${raw%\',\)}"
    # Without a running session: first activity from the config.
    [[ -n "$raw" ]] || raw="$(sed -n '/^\[activities\]/,/^\[/{s/^\([0-9a-f-]\{36\}\)=.*/\1/p}' \
                                  "$HOME/.config/kactivitymanagerdrc" 2>/dev/null | head -1)"
    CACHED_ACTIVITY="$raw"
    CACHED_ACTIVITY_SET=1
    printf '%s' "$raw"
}

# Print wanted package names not currently installed (single pacman -Qq call).
find_missing_packages() {
    local -A installed=()
    local p
    while IFS= read -r p; do
        installed["$p"]=1
    done < <(pacman -Qq 2>/dev/null)
    for p in "$@"; do
        [[ -n "${installed[$p]:-}" ]] || printf '%s\n' "$p"
    done
}

# No widgets from the repo belong on the desktop — what you put there is up to
# each machine. So `save` leaves out every applet of the desktop containments
# (plugin org.kde.plasma.folder or org.kde.desktop) and their positions; the
# panel stays untouched.
# Same for the desktops' wallpaper settings: which video is playing is picked
# by hand with bin/sencium-wallpaper — in the repo it would just be noise in
# the diff.
# Two passes over the same input: first collect the desktop IDs, then filter.
strip_desktop_state() {
    local in; in="$(cat; printf x)"; in="${in%x}"
    printf '%s' "$in" | awk -v src="$in" '
        BEGIN {
            n = split(src, lines, "\n")
            for (i = 1; i <= n; i++) {
                if (match(lines[i], /^\[Containments\]\[[0-9]+\]$/)) cur = lines[i]
                else if (lines[i] ~ /^\[/) cur = ""
                else if (cur != "" && lines[i] ~ /^plugin=org\.kde\.(plasma\.folder|desktop)$/) {
                    id = cur; gsub(/[^0-9]/, "", id); desk[id] = 1
                }
            }
        }
        /^\[/ {
            drop = 0; indesk = 0
            if (match($0, /^\[Containments\]\[[0-9]+\]/)) {
                id = substr($0, 1, RLENGTH); gsub(/[^0-9]/, "", id)
                if (id in desk) {
                    if ($0 ~ /^\[Containments\]\[[0-9]+\]\[(Applets|Wallpaper)\]/) drop = 1
                    else if ($0 ~ /^\[Containments\]\[[0-9]+\]$/) indesk = 1
                }
            }
        }
        drop { next }
        indesk && /^ItemGeometries/ { sub(/=.*/, "=") }
        { print }
    '
}

# Print the repo version of a file the way it should land on the system.
rendered() {
    local repo_file="$1" target="$2" tmp activity shortcut
    if is_templated "$target"; then
        activity="$(current_activity)"
        tmp="$(substitute "$repo_file" "__SENCIUM_DIR__" "$SENCIUM_DIR"; printf x)"; tmp="${tmp%x}"
        [[ -n "$activity" ]] && tmp="${tmp//__SENCIUM_ACTIVITY__/$activity}"
    else
        # Binary files (icons) can't pass through a variable — bash drops NUL bytes.
        case "$target" in
            .config/plasma-org.kde.plasma.desktop-appletsrc|.config/plasmashellrc|.config/kglobalshortcutsrc) ;;
            *) cat "$repo_file"; return ;;
        esac
        tmp="$(cat "$repo_file"; printf x)"; tmp="${tmp%x}"
    fi
    shortcut="$(setting ai_shortcut)"
    case "$target" in
        .config/plasma-org.kde.plasma.desktop-appletsrc)
            [[ "$PANEL_MODE" == normal ]] && { printf '%s' "$tmp" | panel_without_autohide; return; } ;;
        .config/plasmashellrc)
            [[ "$PANEL_MODE" == normal ]] && { printf '%s' "$tmp" | sed 's/^panelVisibility=.*/panelVisibility=0/'; return; } ;;
        .config/kglobalshortcutsrc)
            [[ -n "$shortcut" ]] && { printf '%s' "$tmp" | rebind_ai_shortcut "$shortcut"; return; } ;;
        .local/share/applications/sencium-ai-ask.desktop)
            [[ -n "$shortcut" ]] && { printf '%s' "$tmp" | SC="$shortcut" awk '
                /^X-KDE-Shortcuts=/ { print "X-KDE-Shortcuts=" ENVIRON["SC"]; next } { print }'; return; } ;;
    esac
    printf '%s' "$tmp"
}

# The repo panel is the OLED one: it auto-hides, and the sencium-panel-delay
# applet keeps it up for a while after the pointer leaves. The normal panel
# is the same without both — drop the applet (its sections and its place in
# AppletOrder); plasmashellrc gets panelVisibility=0 separately.
panel_without_autohide() {
    local in; in="$(cat; printf x)"; in="${in%x}"
    printf '%s' "$in" | awk -v src="$in" '
        BEGIN {
            n = split(src, lines, "\n")
            for (i = 1; i <= n; i++) {
                if (match(lines[i], /^\[Containments\]\[[0-9]+\]\[Applets\]\[[0-9]+\]$/)) cur = lines[i]
                else if (lines[i] ~ /^\[/) cur = ""
                else if (cur != "" && lines[i] == "plugin=sencium-panel-delay") {
                    id = cur; sub(/.*\[/, "", id); sub(/\]/, "", id); drop_id[id] = 1
                    drop_hdr[cur] = 1
                }
            }
        }
        /^\[/ {
            skip = 0
            for (h in drop_hdr) if (index($0, h) == 1) skip = 1
        }
        skip { next }
        /^AppletOrder=/ {
            k = split(substr($0, 13), ids, ";"); out = ""
            for (j = 1; j <= k; j++) if (!(ids[j] in drop_id)) out = out (out == "" ? "" : ";") ids[j]
            print "AppletOrder=" out; next
        }
        { print }
    '
}

# ai_shortcut from install.conf: the AI overlay gets that key instead of
# Copilot/F23, and every other action that holds it lets go — otherwise
# kglobalaccel keeps the first owner and the overlay gets nothing.
# Plain actions are "name=active,default,description" (active keys are
# tab-separated), [services] launchers are "_launch=keys".
rebind_ai_shortcut() {
    SC="$1" awk '
        function strip(list,   n, parts, i, out) {
            n = split(list, parts, "\t"); out = ""
            for (i = 1; i <= n; i++) if (parts[i] != ENVIRON["SC"]) out = out (out == "" ? "" : "\t") parts[i]
            return out
        }
        /^\[/ { sect = $0; if (sect == "[services][sencium-ai-ask.desktop]") seen = 1; print; next }
        sect == "[services][sencium-ai-ask.desktop]" && /^_launch=/ { print "_launch=" ENVIRON["SC"]; next }
        /^[^=]+=/ {
            key = $0; sub(/=.*/, "", key); val = substr($0, length(key) + 2)
            if (sect ~ /^\[services\]/) {
                val = strip(val); if (val == "") val = "none"
            } else if (index(val, ",")) {
                act = substr(val, 1, index(val, ",") - 1); rest = substr(val, index(val, ","))
                act = strip(act); if (act == "") act = "none"; val = act rest
            }
            print key "=" val; next
        }
        { print }
        END { if (!seen) printf "\n[services][sencium-ai-ask.desktop]\n_launch=%s\n", ENVIRON["SC"] }
    '
}

widgets_dirty() {
    git -C "$SENCIUM_DIR" rev-parse --git-dir &>/dev/null || return 1
    [[ -n "$(git -C "$SENCIUM_DIR" status --porcelain -- widgets 2>/dev/null)" ]]
}

login_shell_is_fish() {
    command -v fish &>/dev/null || return 0   # without fish there is nothing to set
    [[ "$(getent passwd "$(id -un)" | cut -d: -f7)" == *fish ]]
}

plasmashell_running() {
    [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && pgrep -x plasmashell &>/dev/null
}

# plasmashell keeps its panels in memory and writes them back on exit.
# KConfig doesn't replace the file then, it merges its own entries in —
# swap the appletsrc under a running plasmashell and you end up with the new
# panel *and* the old ones next to it. So stop it first, then write, then
# start it again (restart_plasma).
stop_plasmashell() {
    (( PLASMA_STOPPED || DRY_RUN )) && return 0
    plasmashell_running || return 0

    # The new appletsrc carries no wallpaper (strip_desktop_state), so remember
    # what is playing now; apply_wallpaper puts it back afterwards.
    PREV_WALLPAPER="$("$SENCIUM_DIR/bin/sencium-wallpaper" current 2>/dev/null)" || PREV_WALLPAPER=""
    info "stopping plasmashell before writing the panel config"
    kquitapp6 plasmashell &>/dev/null || killall plasmashell &>/dev/null
    # Only once the process is gone is its last write done as well — writing
    # earlier would mean writing against it.
    local i
    for i in {1..20}; do
        pgrep -x plasmashell &>/dev/null || break
        sleep 0.5
    done
    if pgrep -x plasmashell &>/dev/null; then
        warn "plasmashell doesn't respond to kquitapp6 — killing it"
        killall -9 plasmashell &>/dev/null
        sleep 1
    fi
    PLASMA_STOPPED=1
}

start_plasmashell() {
    # plasmashell passes its environment on to everything launched from the
    # panel and menu. If the script is run from a different shell, all future
    # terminals would otherwise get that shell's $SHELL instead of the login
    # shell. So set it explicitly.
    local login_shell attempt
    login_shell="$(getent passwd "$(id -un)" | cut -d: -f7)"
    [[ -x "$login_shell" ]] || login_shell="$SHELL"

    # Being left without panels is the worst outcome of this script, so check
    # and, if need be, start a second time.
    for attempt in 1 2; do
        (SHELL="$login_shell" setsid plasmashell &>/dev/null &)
        sleep 2
        if pgrep -x plasmashell &>/dev/null; then
            PLASMA_STOPPED=0
            (( attempt == 1 )) && ok "plasmashell is running again" \
                               || ok "plasmashell is running again (second attempt)"
            return 0
        fi
        sleep 3
    done
    err "plasmashell is not running — start it by hand: plasmashell &"
    return 1
}

# ======================================================================
# Step 0 — Preflight
# ======================================================================
preflight() {
    step "Preflight"

    if [[ $EUID -eq 0 ]]; then
        err "Don't run as root — the script calls sudo itself where needed."
        exit 1
    fi
    if ! command -v pacman &>/dev/null; then
        err "No pacman found — the script requires Arch/CachyOS."
        exit 1
    fi
    grep -qi cachyos /etc/os-release 2>/dev/null \
        || warn "CachyOS not detected — other Arch derivatives are untested."
    ok "Arch-based system, repo at $SENCIUM_DIR"

    if ! command -v paru &>/dev/null; then
        info "paru missing — building it from the AUR"
        if (( DRY_RUN )); then skip "dry-run: paru build skipped"; return; fi
        sudo pacman -S --needed --noconfirm base-devel git || { err "base-devel/git failed"; exit 1; }
        local tmp; tmp="$(mktemp -d)"
        if git clone --depth 1 https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin" \
           && (cd "$tmp/paru-bin" && makepkg -si --noconfirm); then
            ok "paru installed"; note "paru installed"
        else
            err "paru installation failed"; exit 1
        fi
        rm -rf "$tmp"
    else
        ok "paru $(paru --version | head -1 | awk '{print $2}')"
    fi
}

# ======================================================================
# Step 1 — Packages
# ======================================================================
install_packages() {
    step "Packages"

    local -a wanted=("${PKGS_CORE[@]}" "${PKGS_THEME[@]}" "${PKGS_LOGIN[@]}")
    (( SKIP_APPS )) || wanted+=("${PKGS_APPS[@]}")
    (( RGB == 1 )) && wanted+=("${PKGS_RGB[@]}")
    (( DECK == 1 )) && wanted+=("${PKGS_DECK[@]}")

    local -a missing=()
    local p
    mapfile -t missing < <(find_missing_packages "${wanted[@]}")

    # Update first, then install. The other way round, pacman resolves against
    # a stale local DB and asks for file versions that are long gone from the
    # mirrors — which ends in a 404 instead of an install.
    if (( ${#missing[@]} && SYS_UPDATE && ! DRY_RUN )); then
        paru -Syu --noconfirm && note "System updated"
    fi

    if (( ${#missing[@]} == 0 )); then
        skip "all ${#wanted[@]} packages already installed"
    elif (( DRY_RUN )); then
        info "${#missing[@]} missing: ${missing[*]}"
        skip "dry-run: no install"
    else
        info "${#missing[@]} missing: ${missing[*]}"
        if paru -S --needed --noconfirm "${missing[@]}"; then
            ok "${#missing[@]} packages installed"
            note "${#missing[@]} packages installed"
        else
            # One at a time, so a broken AUR package doesn't block the rest.
            warn "batch install failed — trying package by package"
            local failed=()
            for p in "${missing[@]}"; do
                paru -S --needed --noconfirm "$p" &>/dev/null || failed+=("$p")
            done
            if (( ${#failed[@]} )); then
                warn "not installed: ${failed[*]}"
                warn "on a 404 while downloading: 'paru -Syu', then run this script again"
            else
                ok "package by package went through"; note "${#missing[@]} packages installed"
            fi
        fi
    fi

    # fish as login shell — the config in the repo builds on it.
    # id -un instead of $USER: the variable isn't set everywhere, and with
    # `set -u` it then silently yields an empty comparison.
    if ! login_shell_is_fish; then
        # chsh asks for the password itself — through sudo it goes through on
        # the ticket from above, otherwise there would be a prompt here after all.
        if (( SET_LOGIN_SHELL && ! DRY_RUN )); then
            if sudo chsh -s "$(command -v fish)" "$(id -un)"; then
                ok "login shell = fish"; note "Login shell set to fish"; NEEDS_RELOGIN=1
            else
                warn "chsh failed"
            fi
        fi
    else
        skip "login shell already fish"
    fi
}

# ======================================================================
# Step 1b — Force Bitwarden & SponsorBlock extensions in Helium
# ======================================================================
# Chromium's own mechanism instead of manual clicking in the browser: Helium
# isn't rebranded as far as policies go — like Chromium it reads
# /etc/chromium/policies/managed/*.json on startup and installs everything in
# ExtensionInstallForcelist automatically, without the user ever visiting
# the Chrome Web Store. An installed Chromium would read the same file, which
# doesn't hurt here.
#
# Catch: for privacy, Helium leaves out the prodversion parameter in its
# update check against Google. Without it the server answers "noupdate" and
# the extension never arrives (chrome://policy: failure_reason 25,
# no_update_info). If prodversion is already in the base URL, Helium only
# appends its own parameters and Google delivers. The value is Helium's
# Chromium major version, so each extension's minimum_chrome_version fits —
# after a major Helium update the next run rewrites the policy accordingly.
BW_EXT_ID="nngceckbapebfimnlniiiahkandclblb"
HELIUM_EXT_IDS=(
    "$BW_EXT_ID"                         # Bitwarden Password Manager
    "mnjggcdmjocbbbhaepdhchncahnbgone"   # SponsorBlock for YouTube
)
HELIUM_EXT_UPDATE_URL="https://clients2.google.com/service/update2/crx"
HELIUM_POLICY="/etc/chromium/policies/managed/sencium-extensions.json"
HELIUM_LEGACY_POLICY="/etc/chromium/policies/managed/sencium-bitwarden.json"

helium_policy_json() {
    local major ver entries=() id
    major="$(helium-browser --version 2>/dev/null | sed -n 's/.*Chromium \([0-9]\+\)\..*/\1/p')"
    ver="${major:-156}"
    for id in "${HELIUM_EXT_IDS[@]}"; do
        entries+=("\"${id};${HELIUM_EXT_UPDATE_URL}?prodversion=${ver}.0\"")
    done
    local IFS=","
    printf '{"ExtensionInstallForcelist": [%s]}' "${entries[*]}"
}

install_helium_extensions() {
    step "Helium extensions (Bitwarden, SponsorBlock)"

    if ! command -v helium-browser &>/dev/null; then
        skip "Helium not installed"
        return
    fi

    local want; want="$(helium_policy_json)"
    if [[ "$(cat "$HELIUM_POLICY" 2>/dev/null)" == "$want" && ! -e "$HELIUM_LEGACY_POLICY" ]]; then
        skip "$HELIUM_POLICY set"
    elif (( DRY_RUN )); then
        info "dry-run: $HELIUM_POLICY would force Bitwarden + SponsorBlock"
    elif sudo mkdir -p "$(dirname "$HELIUM_POLICY")" \
         && printf '%s\n' "$want" | sudo tee "$HELIUM_POLICY" >/dev/null \
         && sudo rm -f "$HELIUM_LEGACY_POLICY"; then
        ok "$HELIUM_POLICY"; note "Bitwarden & SponsorBlock extensions forced for Helium"
        info "takes effect the next time Helium starts"
    else
        err "$HELIUM_POLICY could not be written"
    fi
}

# ======================================================================
# Step 1c — Default applications (browser, mail)
# ======================================================================
# xdg-settings only knows the browser; the mail client (and the browser a
# second time, for programs that bypass xdg-settings and read the MIME types
# from mimeapps.list directly) is set via xdg-mime.
set_default_apps() {
    step "Default applications"

    if command -v helium-browser &>/dev/null; then
        if [[ "$(xdg-settings get default-web-browser 2>/dev/null)" == "helium.desktop" ]]; then
            skip "Helium is already the default browser"
        elif (( DRY_RUN )); then
            info "dry-run: Helium would become the default browser"
        else
            xdg-settings set default-web-browser helium.desktop
            xdg-mime default helium.desktop text/html x-scheme-handler/http x-scheme-handler/https
            ok "Helium set as default browser"; note "Helium set as default browser"
        fi
    else
        skip "Helium not installed"
    fi

    if command -v thunderbird &>/dev/null; then
        if [[ "$(xdg-mime query default x-scheme-handler/mailto 2>/dev/null)" == "thunderbird.desktop" ]]; then
            skip "Thunderbird is already the default mail client"
        elif (( DRY_RUN )); then
            info "dry-run: Thunderbird would become the default mail client"
        else
            xdg-mime default thunderbird.desktop x-scheme-handler/mailto message/rfc822
            ok "Thunderbird set as default mail client"; note "Thunderbird set as default mail client"
        fi
    else
        skip "Thunderbird not installed"
    fi
}

# ======================================================================
# Step 1d — NordVPN daemon & group
# ======================================================================
# nordvpn-bin ships a sysusers entry for the nordvpn group and a systemd
# service/socket, but leaves enabling nordvpnd and adding the user to the
# nordvpn group to the user — otherwise the NordVPN GUI prompts to run those
# commands manually on first launch.
setup_nordvpn() {
    step "NordVPN (daemon & group)"

    if ! command -v nordvpn &>/dev/null; then
        skip "NordVPN not installed"
        return
    fi

    if ! getent group nordvpn &>/dev/null; then
        if (( DRY_RUN )); then
            info "dry-run: groupadd -r nordvpn"
        elif sudo groupadd -r nordvpn; then
            ok "nordvpn group created"; note "Created nordvpn group"
        else
            err "nordvpn group could not be created"
            return
        fi
    fi

    if id -nG "$USER" 2>/dev/null | tr ' ' '\n' | grep -qx nordvpn; then
        skip "$USER already in nordvpn group"
    elif (( DRY_RUN )); then
        info "dry-run: usermod -aG nordvpn $USER"
    elif sudo usermod -aG nordvpn "$USER"; then
        ok "added $USER to nordvpn group"; note "Added $USER to nordvpn group"
        NEEDS_RELOGIN=1
    else
        err "could not add $USER to nordvpn group"
    fi

    if systemctl is-enabled --quiet nordvpnd.service && systemctl is-active --quiet nordvpnd.service; then
        skip "nordvpnd.service already enabled and running"
    elif (( DRY_RUN )); then
        info "dry-run: systemctl enable --now nordvpnd.service"
    elif sudo systemctl enable --now nordvpnd.service &>/dev/null; then
        ok "nordvpnd.service enabled"; note "Enabled nordvpnd.service"
    else
        err "nordvpnd.service could not be started — see: journalctl -u nordvpnd"
    fi
}

# ======================================================================
# Step 2 — Update widgets from upstream (optional)
# ======================================================================
refresh_widgets_from_upstream() {
    local manifest="$SENCIUM_DIR/widgets/upstream.tsv"
    [[ -f "$manifest" ]] || { warn "widgets/upstream.tsv missing — skipping upstream update"; return; }

    step "Update widgets from upstream"

    for t in git rsync; do
        command -v "$t" &>/dev/null || { err "$t missing — upstream update not possible"; return; }
    done
    mkdir -p "$CACHE_DIR" || { err "cannot create cache directory: $CACHE_DIR"; return; }

    # The sync overwrites the sources hard. Your own uncommitted changes would
    # be gone afterwards — so check first.
    # Safety net — this is already asked in collect_answers before the run
    # starts. Ending up here would mean files were about to be lost.
    if widgets_dirty; then
        err "widgets/ has uncommitted changes — sync aborted"
        return
    fi

    local name url dest
    while IFS=$'\t' read -r name url; do
        [[ -z "${name:-}" || "$name" == \#* ]] && continue
        # The manifest is our own file, but a typo with / or .. would point
        # rsync --delete outside of widgets/.
        if [[ -z "${url:-}" || "$name" == */* || "$name" == *..* ]]; then
            err "unusable line in upstream.tsv: '$name'"
            continue
        fi
        dest="$SENCIUM_DIR/widgets/$name"
        info "$name ← $url"
        if (( DRY_RUN )); then skip "dry-run"; continue; fi

        rm -rf "${CACHE_DIR:?}/$name"
        if ! git clone --depth 1 --quiet "$url" "$CACHE_DIR/$name"; then
            err "clone failed: $url (keeping the version in the repo)"
            continue
        fi
        rm -rf "$CACHE_DIR/$name/.git"
        # --delete, so files removed upstream disappear here too.
        if rsync -a --delete "$CACHE_DIR/$name/" "$dest/"; then
            ok "$name at upstream state"
            note "Widget sources updated: $name"
        else
            err "rsync failed: $name"
        fi
        rm -rf "${CACHE_DIR:?}/$name"
    done < "$manifest"

    say ""
    info "Changes to the widget sources are now in the working tree —"
    info "check them with ${B}git status${R} and commit if they look right."
}

# ======================================================================
# Step 3 — Install plasmoids
# ======================================================================
install_widgets() {
    step "Plasma widgets"

    local tool_missing=0
    for t in kpackagetool6 jq; do
        command -v "$t" &>/dev/null || { warn "$t not found — widgets skipped"; tool_missing=1; }
    done
    (( tool_missing )) && return

    local entry dir glob pkg id action out installed count=0 found
    for entry in "${WIDGET_SOURCES[@]}"; do
        dir="${entry%%|*}"; glob="${entry##*|}"
        [[ -d "$SENCIUM_DIR/$dir" ]] || { warn "$dir missing from the repo"; continue; }
        found=0

        # shellcheck disable=SC2086  # $glob is meant to expand
        for pkg in "$SENCIUM_DIR/$dir"/$glob; do
            [[ -f "$pkg/metadata.json" ]] || continue
            found=1
            id="$(jq -r '.KPlugin.Id // empty' "$pkg/metadata.json" 2>/dev/null)"
            [[ -n "$id" ]] || { err "no plugin id in ${pkg#"$SENCIUM_DIR"/}/metadata.json"; continue; }

            # kpackagetool6 copies the package directory unchanged. If it's
            # already identical, skip the call — otherwise every run would ask
            # for a Plasma restart even though nothing is new.
            installed="$HOME/.local/share/plasma/plasmoids/$id"
            if [[ -d "$installed" ]]; then
                if diff -rq "$pkg" "$installed" &>/dev/null; then
                    skip "$id up to date"
                    continue
                fi
                action="-u"
            else
                action="-i"
            fi

            if (( DRY_RUN )); then
                skip "dry-run: $id ($([[ $action == -i ]] && echo new || echo update))"
                continue
            fi

            if out="$(kpackagetool6 --type=Plasma/Applet "$action" "$pkg" 2>&1)"; then
                if [[ "$action" == "-i" ]]; then
                    ok "$id installed"; note "Widget installed: $id"
                else
                    ok "$id updated"; note "Widget updated: $id"
                fi
                NEEDS_PLASMA_RESTART=1
                ((count++))
            else
                # Pass on the tool's message, otherwise debugging is guesswork.
                err "$id failed: $(printf '%s' "$out" | tail -1)"
            fi
        done

        # An empty source directory usually means: the vendor sync went wrong.
        (( found )) || err "$dir/$glob contains no plasmoids — sources incomplete?"
    done
    (( count || DRY_RUN )) || skip "no widgets processed"
}

# ======================================================================
# Step 4 — Themes
# ======================================================================
install_themes() {
    step "Themes (window decoration, splash, colour schemes)"

    local entry src dst
    for entry in "${THEME_ASSETS[@]}"; do
        src="$SENCIUM_DIR/${entry%%|*}"; dst="$HOME/${entry##*|}"
        [[ -d "$src" ]] || { warn "${entry%%|*} missing from the repo"; continue; }
        if [[ -d "$dst" ]] && diff -rq "$src" "$dst" &>/dev/null; then
            skip "$(basename "$dst") up to date"
            continue
        fi
        if (( DRY_RUN )); then info "dry-run: $(basename "$dst") would be updated"; continue; fi
        mkdir -p "$(dirname "$dst")"
        if rsync -a --delete "$src/" "$dst/"; then
            ok "$(basename "$dst")"; note "Theme updated: $(basename "$dst")"
            if [[ "$dst" == */plasma/desktoptheme/* ]]; then
                rm -f "$HOME"/.cache/plasma_theme_*.kcache "$HOME"/.cache/plasma-svgelements-*
                NEEDS_PLASMA_RESTART=1
            fi
        else
            err "$(basename "$dst") failed"
        fi
    done

    # Colour schemes (Plasma) and Konsole schemes are single files.
    local f dstdir
    for f in "$SENCIUM_DIR"/themes/color-schemes/*.colors; do
        [[ -f "$f" ]] || continue
        dstdir="$HOME/.local/share/color-schemes"
        if cmp -s "$f" "$dstdir/$(basename "$f")"; then skip "$(basename "$f") up to date"; continue; fi
        (( DRY_RUN )) && { info "dry-run: $(basename "$f")"; continue; }
        mkdir -p "$dstdir"
        if cp -f "$f" "$dstdir/"; then
            ok "$(basename "$f")"; note "Colour scheme: $(basename "$f")"
        else
            err "$(basename "$f") failed"
        fi
    done
    # Not just *.colorscheme: Konsole never shows a colour scheme on its own:
    # it needs a profile that selects it (Sencium.profile), and konsolerc
    # setting that profile as default. Both live here.
    for f in "$SENCIUM_DIR"/themes/konsole/*; do
        [[ -f "$f" ]] || continue
        dstdir="$HOME/.local/share/konsole"
        if cmp -s "$f" "$dstdir/$(basename "$f")"; then skip "$(basename "$f") up to date"; continue; fi
        (( DRY_RUN )) && { info "dry-run: $(basename "$f")"; continue; }
        mkdir -p "$dstdir"
        if cp -f "$f" "$dstdir/"; then
            ok "$(basename "$f")"; note "Konsole scheme: $(basename "$f")"
        else
            err "$(basename "$f") failed"
        fi
    done

    # Plasma 6.1+ loads lockscreen & logout QML from Plasma/Shell (org.kde.plasma.desktop)
    # rather than LookAndFeel. Mirror system shell entries via symlinks and override
    # contents/lockscreen + contents/logout with Sencium's unified OLED screens.
    local sys_shell="/usr/share/plasma/shells/org.kde.plasma.desktop"
    local usr_shell="$HOME/.local/share/plasma/shells/org.kde.plasma.desktop"
    local lnf_src="$SENCIUM_DIR/themes/look-and-feel/sencium.noir.desktop/contents"
    if [[ -d "$sys_shell/contents" && -d "$lnf_src/lockscreen" ]]; then
        local shell_ok=1
        [[ -L "$usr_shell/metadata.json" ]] || shell_ok=0
        # Preserve an explicit symlink to Breeze lockscreen (set via Theme Switcher)
        if [[ ! -L "$usr_shell/contents/lockscreen" ]]; then
            [[ -d "$usr_shell/contents/lockscreen" ]] && diff -rq --exclude=StyleConfig.js "$lnf_src/lockscreen" "$usr_shell/contents/lockscreen" &>/dev/null || shell_ok=0
        fi
        if [[ -d "$lnf_src/logout" ]]; then
            [[ -d "$usr_shell/contents/logout" ]] && diff -rq "$lnf_src/logout" "$usr_shell/contents/logout" &>/dev/null || shell_ok=0
        fi
        if (( shell_ok )); then
            skip "Plasma shell lockscreen & logout up to date"
        elif (( DRY_RUN )); then
            info "dry-run: Plasma shell lockscreen & logout overrides → $usr_shell"
        else
            mkdir -p "$usr_shell/contents"
            ln -sfn "$sys_shell/metadata.json" "$usr_shell/metadata.json"
            local item base
            for item in "$sys_shell/contents"/*; do
                base="$(basename "$item")"
                [[ "$base" == "lockscreen" || "$base" == "logout" ]] && continue
                ln -sfn "$item" "$usr_shell/contents/$base"
            done
            if [[ ! -L "$usr_shell/contents/lockscreen" ]]; then
                local existing_style=""
                [[ -f "$usr_shell/contents/lockscreen/StyleConfig.js" ]] && existing_style="$(cat "$usr_shell/contents/lockscreen/StyleConfig.js")"
                rsync -a --delete "$lnf_src/lockscreen/" "$usr_shell/contents/lockscreen/"
                [[ -n "$existing_style" ]] && printf '%s\n' "$existing_style" > "$usr_shell/contents/lockscreen/StyleConfig.js"
            fi
            [[ -d "$lnf_src/logout" ]] && rsync -a --delete "$lnf_src/logout/" "$usr_shell/contents/logout/"
            ok "Plasma shell lockscreen & logout → Sencium"
            note "Plasma shell lockscreen & logout updated"
        fi
    fi

    # Suppress Smart Video Wallpaper's brief frame-0 "No video source" popup on lockscreen,
    # and prevent DBusSignalMonitor from spawning gdbus_get_signal.sh on the lockscreen.
    local sys_svw="/usr/share/plasma/wallpapers/luisbocanegra.smart.video.wallpaper.reborn"
    local usr_svw="$HOME/.local/share/plasma/wallpapers/luisbocanegra.smart.video.wallpaper.reborn"
    if [[ -f "$sys_svw/contents/ui/main.qml" ]]; then
        local svw_ok=1
        [[ -f "$usr_svw/contents/ui/main.qml" ]] \
            && diff -q <(sed 's/visible: !main\.hasVideos$/visible: !main.hasVideos \&\& !main.isLoading/' "$sys_svw/contents/ui/main.qml") \
                       "$usr_svw/contents/ui/main.qml" &>/dev/null || svw_ok=0
        if [[ -f "$sys_svw/contents/ui/DBusSignalMonitor.qml" ]]; then
            grep -q 'if (root\.enabled && root\.instanceId)' "$usr_svw/contents/ui/DBusSignalMonitor.qml" 2>/dev/null || svw_ok=0
        fi
        if (( svw_ok )); then
            skip "video wallpaper lockscreen patches up to date"
        elif (( DRY_RUN )); then
            info "dry-run: patch smart.video.wallpaper.reborn for lockscreen"
        else
            mkdir -p "$usr_svw"
            rsync -a --delete "$sys_svw/" "$usr_svw/"
            sed -i 's/visible: !main\.hasVideos$/visible: !main.hasVideos \&\& !main.isLoading/' "$usr_svw/contents/ui/main.qml"
            if [[ -f "$usr_svw/contents/ui/DBusSignalMonitor.qml" ]]; then
                sed -i 's|^\([[:space:]]*\)runCommand\.exec(root\.monitorCmd);|\1if (root.enabled \&\& root.instanceId) { runCommand.exec(root.monitorCmd); }|' \
                    "$usr_svw/contents/ui/DBusSignalMonitor.qml"
            fi
            ok "video wallpaper lockscreen patches applied"
            note "Video wallpaper lockscreen patches applied"
        fi
    fi
}

# ======================================================================
# Step 5 — Deploy configs
# ======================================================================
deploy_links() {
    step "App configs (symlinks into the repo)"

    local entry src dst
    for entry in "${LINKS[@]}"; do
        src="$SENCIUM_DIR/${entry%%|*}"; dst="$HOME/${entry##*|}"
        [[ -e "$src" ]] || { warn "${entry%%|*} missing from the repo"; continue; }

        if [[ -L "$dst" && "$(readlink -f "$dst")" == "$(readlink -f "$src")" ]]; then
            skip "${entry##*|} already linked"
            continue
        fi
        # A symlink replaces the whole directory. If the live version has
        # files the repo doesn't, linking would delete them — that's exactly
        # how micro's 146 syntax/ files once vanished here. So leave such a
        # directory alone and name the files instead.
        if [[ -d "$dst" && ! -L "$dst" && -d "$src" ]]; then
            local rel; local -a extra=()
            while IFS= read -r rel; do
                [[ -e "$src/$rel" ]] || extra+=("$rel")
            done < <(cd "$dst" && find . -type f -printf '%P\n' 2>/dev/null)
            if (( ${#extra[@]} )); then
                warn "${entry##*|} not linked: ${#extra[@]} file(s) only on the system, not in the repo"
                warn "  e.g. ${extra[*]:0:3}"
                warn "  → copy them into ${entry%%|*} (or delete them), then run again"
                continue
            fi
        fi

        if (( DRY_RUN )); then info "dry-run: ${entry##*|} → symlink"; continue; fi

        [[ -e "$dst" || -L "$dst" ]] && rm -rf "$dst"
        mkdir -p "$(dirname "$dst")"
        if ln -s "$src" "$dst"; then
            ok "${entry##*|} → ${entry%%|*}"; note "Linked: ${entry##*|}"
        else
            err "symlink failed: $dst"
        fi
    done
}

deploy_copies() {
    step "KDE/GTK configs (copies)"

    local entry src dst target tmp need_kglobalaccel=0 need_krunner=0
    for entry in "${COPIES[@]}"; do
        src="$SENCIUM_DIR/${entry%%|*}"; target="${entry##*|}"; dst="$HOME/$target"
        [[ -f "$src" ]] || { warn "${entry%%|*} missing from the repo"; continue; }

        tmp="$(mktemp)"
        rendered "$src" "$target" > "$tmp"
        if grep -q __SENCIUM_ACTIVITY__ "$tmp"; then
            warn "$target skipped — no Plasma activity found, run again from the desktop"
            rm -f "$tmp"; continue
        fi

        local same=0
        if [[ "$target" == .config/plasma-org.kde.plasma.desktop-appletsrc && -f "$dst" ]]; then
            cmp -s "$tmp" <(strip_desktop_state < "$dst" 2>/dev/null) && same=1
        elif cmp -s "$tmp" "$dst"; then
            same=1
        fi
        if (( same )); then
            # Ensure .desktop files stay world-readable for kbuildsycoca6.
            [[ "$target" == *.desktop ]] && chmod 644 "$dst" 2>/dev/null || true
            skip "$target identical"
            rm -f "$tmp"; continue
        fi
        # These three belong to the running plasmashell — see stop_plasmashell.
        case "$target" in
            .config/plasma-org.kde.plasma.desktop-appletsrc|.config/plasmashellrc|.config/plasmarc)
                if (( ! RESTART_PLASMA )) && plasmashell_running; then
                    warn "$target skipped — without a Plasma restart the old"
                    warn "  panels would end up next to the new ones"
                    rm -f "$tmp"; continue
                fi
                NEEDS_PLASMA_RESTART=1
                stop_plasmashell ;;
        esac

        if (( DRY_RUN )); then
            info "dry-run: $target would be overwritten"
            rm -f "$tmp"; continue
        fi

        local mode=600
        if [[ "$target" == *.desktop ]]; then
            mode=644
        elif [[ -f "$dst" ]]; then
            # Keep the existing file's permissions instead of bending them.
            mode="$(stat -c '%a' "$dst" 2>/dev/null)" || mode=600
        fi
        mkdir -p "$(dirname "$dst")"
        # Delete the panel files explicitly instead of just overwriting:
        # plasmashell is already stopped (stop_plasmashell above), the old
        # panel should really be gone and not merely overwritten by install.
        case "$target" in
            .config/plasma-org.kde.plasma.desktop-appletsrc|.config/plasmashellrc|.config/plasmarc)
                rm -f "$dst" ;;
        esac
        if install -m "$mode" "$tmp" "$dst"; then
            ok "$target"; note "Config set: $target"
            case "$(basename "$target")" in
                kdeglobals|kwinrc|kcminputrc) NEEDS_RELOGIN=1 ;;
                krunnerrc) need_krunner=1 ;;
                helium-browser.png)
                    # Plasma would keep drawing the old one from its icon cache.
                    rm -f "$HOME/.cache/icon-cache.kcache"
                    NEEDS_PLASMA_RESTART=1 ;;
                kglobalshortcutsrc|*.desktop)
                    need_kglobalaccel=1 ;;
            esac
        else
            err "$target failed"
        fi
        rm -f "$tmp"
    done

    if (( need_kglobalaccel && ! DRY_RUN )); then
        command -v kbuildsycoca6 &>/dev/null && kbuildsycoca6 --noincremental &>/dev/null || true
        # Plasma 5 ran kglobalaccel as its own service; Plasma 6 runs it inside
        # KWin, which only reads the file at login.
        systemctl --user try-restart plasma-kglobalaccel.service &>/dev/null || true
        NEEDS_RELOGIN=1
    fi
    (( DRY_RUN )) || apply_ai_shortcut_live
    if (( need_krunner && ! DRY_RUN )); then
        systemctl --user try-restart plasma-krunner.service &>/dev/null || true
    fi

    # Clean up old autostart & session-restore entries if still present on the system.
    local stale
    for stale in "$HOME/.config/autostart/bitwarden.desktop" \
                 "$HOME/.config/autostart/sencium-wallpaper.desktop" \
                 "$HOME/.config/autostart/teams-for-linux.desktop"; do
        [[ -e "$stale" || -L "$stale" ]] || continue
        if (( DRY_RUN )); then
            info "dry-run: remove stale autostart $(basename "$stale")"
        elif rm -f "$stale"; then
            ok "removed autostart $(basename "$stale")"
            note "Removed autostart: $(basename "$stale")"
        fi
    done
    local sr_state="$HOME/.local/state/plasmasessionrestorestaterc"
    if [[ -f "$sr_state" ]] && grep -q "teams-for-linux" "$sr_state" 2>/dev/null; then
        if (( DRY_RUN )); then
            info "dry-run: clear teams-for-linux from Plasma session restore"
        else
            : > "$sr_state"
            ok "removed MS Teams from Plasma session restore"
        fi
    fi
}

# KDE key name ("Meta+Shift+A", "Menu", "F13") -> Qt key code, or nothing for
# names this short table doesn't know.
qt_key_code() {
    local combo="$1" code=0 part key
    IFS='+' read -ra parts <<< "$combo"
    key="${parts[-1]}"
    for part in "${parts[@]:0:${#parts[@]}-1}"; do
        case "$part" in
            Meta)  (( code |= 0x10000000 )) ;;
            Ctrl)  (( code |= 0x04000000 )) ;;
            Alt)   (( code |= 0x08000000 )) ;;
            Shift) (( code |= 0x02000000 )) ;;
            *) return 1 ;;
        esac
    done
    case "$key" in
        [A-Z0-9]) (( code |= $(printf '%d' "'$key") )) ;;
        F[0-9]|F[1-3][0-9]) (( code |= 0x01000030 + ${key#F} - 1 )) ;;
        Menu)   (( code |= 0x01000055 )) ;;
        Space)  (( code |= 0x20 )) ;;
        Print)  (( code |= 0x01000009 )) ;;
        Pause)  (( code |= 0x01000008 )) ;;
        "Scroll Lock") (( code |= 0x01000026 )) ;;
        *) return 1 ;;
    esac
    printf '%d' "$code"
}

# KWin only reads kglobalshortcutsrc at login, so hand the AI key to the
# running kglobalaccel as well — then it works right away.
apply_ai_shortcut_live() {
    local sc code
    sc="$(setting ai_shortcut)"
    [[ -n "$sc" ]] || return 0
    command -v gdbus &>/dev/null || return 0
    if ! code="$(qt_key_code "$sc")"; then
        info "AI key $sc takes effect after logging in again"
        return 0
    fi
    gdbus call --session --dest org.kde.kglobalaccel --object-path /kglobalaccel \
        --method org.kde.KGlobalAccel.setForeignShortcut \
        "['sencium-ai-ask.desktop','_launch','Ask AI (Antigravity)','Launch Ask AI (Antigravity)']" \
        "[$code]" &>/dev/null \
        && ok "AI overlay on $sc"
}

# The configs above bring the Plasma panel and its keys back. Whoever uses the
# sencium shell instead gets it switched on again.
apply_shell() {
    [[ "$(setting shell)" == yes ]] || return 0
    if (( DRY_RUN )); then info "dry-run: sencium shell instead of the Plasma panel"; return 0; fi
    if ! plasmashell_running; then
        warn "sencium shell: run bin/sencium-shell on from the desktop"
    elif "$SENCIUM_DIR/bin/sencium-shell" on; then
        ok "sencium shell"; note "sencium shell on"
    else
        warn "sencium shell could not be switched on"
    fi
}

# ======================================================================
# Step 5b — Login screen (SDDM + Sencium Noir)
# ======================================================================
LOGIN_BG="themes/sddm/sencium/backgrounds/smoky.jpg"
SDDM_THEME_SRC="themes/sddm/sencium"
SDDM_THEME_DST="/usr/share/sddm/themes/sencium"
SDDM_CONF="/etc/sddm.conf.d/10-sencium.conf"
LOGIN_HELPER="/usr/local/lib/sencium/sencium-login-wallpaper"
LOGIN_POLICY="/usr/share/polkit-1/actions/org.sencium.login-wallpaper.policy"
LOGIN_THEME_HELPER="/usr/local/lib/sencium/sencium-login-theme"
LOGIN_THEME_POLICY="/usr/share/polkit-1/actions/org.sencium.login-theme.policy"
PAM_SYSTEM_AUTH="/etc/pam.d/system-auth"

# cursorTheme from kcminputrc, or empty.
cursor_theme() {
    kreadconfig6 --file "$HOME/.config/kcminputrc" --group Mouse --key cursorTheme 2>/dev/null
}

sddm_conf_content() {
    local cursor current_theme
    cursor="$(cursor_theme)"
    current_theme="$(sed -n '/^\[Theme\]/,/^\[/{s/^Current=//p}' "$SDDM_CONF" 2>/dev/null | head -1)"
    [[ -n "$current_theme" && -d "/usr/share/sddm/themes/$current_theme" ]] || current_theme="sencium"
    cat <<EOF
[General]
DisplayServer=wayland
GreeterEnvironment=QT_WAYLAND_SHELL_INTEGRATION=layer-shell,QT_ENABLE_HIGHDPI_SCALING=1
Numlock=on

[Wayland]
CompositorCommand=kwin_wayland --drm --no-lockscreen --no-global-shortcuts --locale1

[Theme]
Current=${current_theme}
CursorTheme=${cursor:-volantes_light_cursors}
EOF
}

install_login_screen() {
    step "Login screen (SDDM · Sencium Noir)"

    if ! command -v sddm &>/dev/null; then
        warn "sddm not installed — login screen skipped"
        return
    fi

    local src dst pair f d

    # --- Sencium Noir SDDM theme ---
    src="$SENCIUM_DIR/$SDDM_THEME_SRC"
    if [[ ! -d "$src" ]]; then
        warn "$SDDM_THEME_SRC missing from the repo"
    elif [[ -d "$SDDM_THEME_DST" ]] \
         && diff -rq --exclude=theme.conf.user --exclude=backgrounds "$src" "$SDDM_THEME_DST" &>/dev/null \
         && cmp -s "$src/backgrounds/smoky.jpg" "$SDDM_THEME_DST/backgrounds/smoky.jpg"; then
        skip "SDDM theme up to date"
    elif (( DRY_RUN )); then
        info "dry-run: $SDDM_THEME_SRC → $SDDM_THEME_DST"
    elif sudo mkdir -p "$SDDM_THEME_DST" \
         && sudo rsync -a --no-owner --no-group --chmod=Du=rwx,Dg=rx,Do=rx,Fu=rw,Fg=r,Fo=r \
                --exclude='theme.conf.user' --exclude='backgrounds/*' "$src/" "$SDDM_THEME_DST/" \
         && sudo install -D -m 644 -o root -g root "$src/backgrounds/smoky.jpg" "$SDDM_THEME_DST/backgrounds/smoky.jpg"; then
        ok "theme → $SDDM_THEME_DST"; note "SDDM theme updated"
    else
        err "$SDDM_THEME_DST could not be installed"
    fi

    # --- /etc/sddm.conf.d/10-sencium.conf ---
    local want; want="$(sddm_conf_content)"
    if [[ "$(cat "$SDDM_CONF" 2>/dev/null)" == "$want" ]]; then
        skip "$SDDM_CONF up to date"
    elif (( DRY_RUN )); then
        info "dry-run: write $SDDM_CONF"
    elif sudo mkdir -p "$(dirname "$SDDM_CONF")" && printf '%s\n' "$want" | sudo tee "$SDDM_CONF" >/dev/null; then
        ok "$SDDM_CONF"; note "SDDM config updated"
    else
        err "$SDDM_CONF could not be written"
    fi

    # --- Helpers for the wallpaper & theme switchers ---
    for pair in "login/sencium-login-wallpaper|$LOGIN_HELPER|755" \
                "login/org.sencium.login-wallpaper.policy|$LOGIN_POLICY|644" \
                "login/sencium-login-theme|$LOGIN_THEME_HELPER|755" \
                "login/org.sencium.login-theme.policy|$LOGIN_THEME_POLICY|644" \
                "login/system-auth|$PAM_SYSTEM_AUTH|644"; do
        IFS='|' read -r src dst f <<< "$pair"
        if cmp -s "$SENCIUM_DIR/$src" "$dst"; then
            skip "$(basename "$dst") up to date"
        elif (( DRY_RUN )); then
            info "dry-run: $(basename "$dst") → $dst"
        elif sudo install -D -m "$f" -o root -g root "$SENCIUM_DIR/$src" "$dst"; then
            ok "$(basename "$dst") → $dst"; note "$(basename "$dst") updated"
        else
            err "$dst could not be written"
        fi
    done

    # --- Cursor system-wide ---
    local cursor; cursor="$(cursor_theme)"
    if [[ -n "$cursor" && ! -d "/usr/share/icons/$cursor" ]]; then
        src=""
        for d in "$HOME/.icons/$cursor" "$HOME/.local/share/icons/$cursor"; do
            [[ -d "$d/cursors" ]] && { src="$d"; break; }
        done
        if [[ -z "$src" ]]; then
            skip "cursor $cursor not found locally"
        elif (( DRY_RUN )); then
            info "dry-run: cursor $cursor → /usr/share/icons"
        elif sudo rsync -a "$src/" "/usr/share/icons/$cursor/"; then
            ok "cursor $cursor → /usr/share/icons"
        else
            warn "cursor could not be installed system-wide"
        fi
    fi

    # --- Switch the display manager to SDDM ---
    local current_dm=""
    [[ -L /etc/systemd/system/display-manager.service ]] \
        && current_dm="$(basename "$(readlink -f /etc/systemd/system/display-manager.service)")"
    if [[ "$current_dm" == "sddm.service" ]]; then
        skip "SDDM is already the login manager"
    elif (( DRY_RUN )); then
        info "dry-run: switch from ${current_dm:-?} to sddm.service"
    else
        [[ -n "$current_dm" ]] && sudo systemctl disable "$current_dm" &>/dev/null
        if sudo systemctl enable sddm.service &>/dev/null; then
            ok "SDDM enabled — takes effect on the next reboot"
            note "Login manager switched to SDDM"
            NEEDS_REBOOT=1
        else
            err "sddm could not be enabled — restoring ${current_dm:-the old login manager}"
            [[ -n "$current_dm" ]] && sudo systemctl enable "$current_dm" &>/dev/null
        fi
    fi
}

# ======================================================================
# Step 5b'' — Stream Deck (OpenDeck)
# ======================================================================
# bin/sencium-deck installs the plugins and writes the pages; everything lives
# in ~/.config/opendeck, so this needs no root.
DECK_DIR="${XDG_CONFIG_HOME:-$HOME/.config}/opendeck/plugins"
DECK_PLUGIN="dev.sencium.deck.sdPlugin"

deck_leftovers() {
    local f
    for f in "$DECK_DIR/$DECK_PLUGIN" "$HOME/.config/autostart/sencium-deck.desktop"; do
        [[ -e "$f" ]] && printf '%s\n' "$f"
    done
    return 0
}

# The pages, the other plugins and OpenDeck itself stay: they may hold keys
# the user set up.
remove_deck() {
    local -a left; mapfile -t left < <(deck_leftovers)
    if (( ${#left[@]} == 0 )); then
        skip "no Stream Deck setup on this machine"; return
    fi
    if (( DRY_RUN )); then
        info "dry-run: would remove: ${left[*]}"; return
    fi
    rm -rf -- "${left[@]}" && ok "Stream Deck setup removed"
    note "Stream Deck setup removed"
    info "OpenDeck and its pages stay — if unused: paru -Rns opendeck"
}

install_deck() {
    step "Stream Deck (OpenDeck)"
    if (( DECK == 0 )); then
        if (( DECK_EXPLICIT )); then
            remove_deck
        else
            skip "Stream Deck disabled — skipped (enable with --streamdeck)"
        fi
        return
    fi
    if ! command -v opendeck &>/dev/null; then
        skip "OpenDeck not installed"; return
    fi
    if (( DRY_RUN )); then
        info "dry-run: bin/sencium-deck setup"; return
    fi
    if "$SENCIUM_DIR/bin/sencium-deck" setup; then
        ok "plugins and pages in place"
    else
        err "Stream Deck setup incomplete — run bin/sencium-deck setup again"
    fi
}

# ======================================================================
# Step 5b''' — Exact lyrics timing (bin/sencium-align)
# ======================================================================
install_align() {
    step "Exact lyrics timing (experimental)"
    if (( ALIGN == 0 )); then
        if (( ${ALIGN_REMOVE:-0} && ! DRY_RUN )); then
            "$SENCIUM_DIR/bin/sencium-align" remove && ok "speech recognition removed"
        else
            skip "not installed (add it with --lyrics-align)"
        fi
        return
    fi
    if (( DRY_RUN )); then
        info "dry-run: bin/sencium-align install"; return
    fi
    if "$SENCIUM_DIR/bin/sencium-align" install; then
        ok "speech recognition in place"
    else
        err "speech recognition incomplete — run bin/sencium-align install again"
    fi
}

# ======================================================================
# Step 5b' — RGB (OpenRGB + sencium-rgbd)
# ======================================================================
# OpenRGB's own system service runs the SDK server as root and owns the
# devices. On top of it, sencium-rgbd renders the effects (rgb/sencium-rgbd).
# It runs from a root-owned copy under /usr/local/lib, not from the repo: the
# service may read keyboards, so nothing in the user's home may be able to
# change its code.
RGB_LIB="/usr/local/lib/sencium/rgb"
RGB_UNIT="/etc/systemd/system/sencium-rgbd.service"
RGB_FILES=(sencium-rgbd openrgb_sdk.py)
# See the comment in the rules file: keeps keystrokes away from the session.
RGB_UDEV="/etc/udev/rules.d/72-sencium-keyboard-privacy.rules"
# See the comment in the unit: sets the devices up again after suspend.
RGB_RESUME_UNIT="/etc/systemd/system/sencium-rgb-resume.service"

# Everything install_rgb puts on the system, as far as it is there.
rgb_leftovers() {
    local f
    for f in "$RGB_UNIT" "$RGB_RESUME_UNIT" "$RGB_UDEV" "$RGB_LIB" \
             "${RGB_COPIES[@]/#*|/$HOME/}"; do
        [[ -e "$f" ]] && printf '%s\n' "$f"
    done
}

# --no-rgb on a machine that had the RGB setup: switch the services off and
# remove sencium's own files. The packages (openrgb, python-evdev) stay —
# remove them with paru -Rns if they're not needed for anything else.
remove_rgb() {
    local -a left; mapfile -t left < <(rgb_leftovers)
    if (( ${#left[@]} == 0 )); then
        skip "no RGB setup on this machine"; return
    fi
    if (( DRY_RUN )); then
        info "dry-run: would disable the RGB services and remove: ${left[*]}"; return
    fi
    local unit
    for unit in sencium-rgbd.service sencium-rgb-resume.service openrgb.service; do
        systemctl is-enabled --quiet "$unit" 2>/dev/null || systemctl is-active --quiet "$unit" || continue
        sudo systemctl disable --now "$unit" &>/dev/null && ok "$unit disabled"
    done
    local f
    for f in "${left[@]}"; do
        if [[ "$f" == "$HOME"/* ]]; then rm -rf "$f"; else sudo rm -rf "$f"; fi \
            && ok "removed $f"
    done
    sudo systemctl daemon-reload
    sudo udevadm control --reload &>/dev/null
    note "RGB setup removed"
    info "packages stay installed — if unused: paru -Rns ${PKGS_RGB[*]}"
}

install_rgb() {
    step "RGB (OpenRGB + sencium-rgbd)"

    if (( RGB == 0 )); then
        if (( RGB_EXPLICIT )); then
            remove_rgb
        else
            skip "RGB disabled — skipped (enable with --rgb)"
            [[ -n "$(rgb_leftovers)" ]] \
                && warn "RGB setup from an earlier run is still there — remove it with --no-rgb"
        fi
        return
    fi

    if ! command -v openrgb &>/dev/null; then
        skip "OpenRGB not installed"; return
    fi

    # With --skip-packages there is no sudo ticket yet; sudo can still ask,
    # but only with a terminal to ask on.
    if ! (( DRY_RUN )) && ! sudo -n true 2>/dev/null && ! [[ -t 0 ]]; then
        warn "RGB needs sudo — run ./install.sh from a terminal"; return
    fi

    local f changed=0
    for f in "${RGB_FILES[@]}"; do
        cmp -s "$SENCIUM_DIR/rgb/$f" "$RGB_LIB/$f" && continue
        if (( DRY_RUN )); then info "dry-run: $f → $RGB_LIB"; continue; fi
        local mode=644; [[ "$f" == sencium-rgbd ]] && mode=755
        if sudo install -D -m "$mode" -o root -g root "$SENCIUM_DIR/rgb/$f" "$RGB_LIB/$f"; then
            ok "$f → $RGB_LIB"; changed=1
        else
            err "$f could not be installed"; return
        fi
    done
    if ! cmp -s "$SENCIUM_DIR/rgb/sencium-rgbd.service" "$RGB_UNIT"; then
        if (( DRY_RUN )); then
            info "dry-run: sencium-rgbd.service → $RGB_UNIT"
        elif sudo install -m 644 "$SENCIUM_DIR/rgb/sencium-rgbd.service" "$RGB_UNIT"; then
            ok "sencium-rgbd.service"; changed=1
            sudo systemctl daemon-reload
        else
            err "$RGB_UNIT could not be written"; return
        fi
    fi
    if ! cmp -s "$SENCIUM_DIR/rgb/$(basename "$RGB_RESUME_UNIT")" "$RGB_RESUME_UNIT"; then
        if (( DRY_RUN )); then
            info "dry-run: $(basename "$RGB_RESUME_UNIT") → $RGB_RESUME_UNIT"
        elif sudo install -m 644 "$SENCIUM_DIR/rgb/$(basename "$RGB_RESUME_UNIT")" "$RGB_RESUME_UNIT"; then
            ok "$(basename "$RGB_RESUME_UNIT")"; changed=1
            sudo systemctl daemon-reload
        else
            err "$RGB_RESUME_UNIT could not be written"; return
        fi
    fi
    if ! cmp -s "$SENCIUM_DIR/rgb/$(basename "$RGB_UDEV")" "$RGB_UDEV"; then
        if (( DRY_RUN )); then
            info "dry-run: $(basename "$RGB_UDEV") → /etc/udev/rules.d"
        elif sudo install -m 644 "$SENCIUM_DIR/rgb/$(basename "$RGB_UDEV")" "$RGB_UDEV"; then
            sudo udevadm control --reload
            sudo udevadm trigger --subsystem-match=input --action=change
            ok "keyboards no longer readable from the desktop session"; changed=1
        else
            err "$RGB_UDEV could not be written"
        fi
    fi
    (( changed )) && note "RGB effects installed"
    (( DRY_RUN )) && return

    local unit
    for unit in openrgb.service sencium-rgbd.service; do
        if systemctl is-enabled --quiet "$unit" && systemctl is-active --quiet "$unit"; then
            continue
        fi
        if sudo systemctl enable --now "$unit" &>/dev/null; then
            ok "$unit enabled"; note "Enabled $unit"
        else
            err "$unit could not be started — see: journalctl -u $unit"
        fi
    done
    # Only enable, no --now: starting it would just restart OpenRGB right away.
    if ! systemctl is-enabled --quiet sencium-rgb-resume.service; then
        if sudo systemctl enable sencium-rgb-resume.service &>/dev/null; then
            ok "sencium-rgb-resume.service enabled"; note "Enabled sencium-rgb-resume.service"
        else
            err "sencium-rgb-resume.service could not be enabled"
        fi
    fi
    if (( changed )) && systemctl is-active --quiet sencium-rgbd.service; then
        sudo systemctl restart sencium-rgbd.service && ok "sencium-rgbd restarted with the new version"
    fi
    systemctl is-active --quiet sencium-rgbd.service \
        && skip "presets: type \"rgb\" in KRunner, or: bin/sencium-rgb magma|off"
}

# ======================================================================
# Step 5c — Pointer acceleration, scroll speed & direction
# ======================================================================
# The pointer should follow the hand, not the speed: profile "flat" instead
# of "adaptive". Touchpads scroll naturally (content follows the fingers, like
# on a phone) at ScrollFactor 0.35, while mice keep KDE's default ScrollFactor
# 1.0 (both can be overridden per machine via touchpad_scroll_factor and
# mouse_scroll_factor in install.conf). KDE has no global switch for this — on
# Wayland the setting is tied to vendor ID, product ID and device name. A
# device list in the repo would only be right for exactly this machine, so we
# ask KWin at runtime for the pointers actually connected.
#
# Written twice on purpose: kwriteconfig6 for the file, D-Bus for the running
# session. KWin does write kcminputrc itself, but only when the value changes
# — after deploying the repo version the entry can be missing even though KWin
# already applies it, and it would be gone after logging out.
kwin_input_prop() {
    # <sysname> <property> -> bare value, without gdbus' "(<x>,)" wrapping
    local raw
    raw="$(gdbus call --session --dest org.kde.KWin \
             --object-path "/org/kde/KWin/InputDevice/$1" \
             --method org.freedesktop.DBus.Properties.Get \
             org.kde.KWin.InputDevice "$2" 2>/dev/null)" || return 1
    raw="${raw#\(<}"; raw="${raw%>,\)}"
    raw="${raw#uint32 }"; raw="${raw#\'}"; raw="${raw%\'}"
    printf '%s' "$raw"
}

kwin_is_touchpad() {
    local dev="$1" name="$2"
    [[ "$(kwin_input_prop "$dev" touchpad)" == true ]] && return 0
    [[ "$name" == *[Tt]ouch[Pp]ad* && "$(kwin_input_prop "$dev" supportsNaturalScroll)" == true ]]
}

expected_scroll_factor() {
    local is_touchpad="$1" val def
    if (( is_touchpad )); then
        def="0.35"
        val="$(setting touchpad_scroll_factor)"
    else
        def="1.0"
        val="$(setting mouse_scroll_factor)"
    fi
    [[ "$val" =~ ^[0-9]+([.][0-9]+)?$ ]] && printf '%s' "$val" || printf '%s' "$def"
}

apply_pointer_settings() {
    step "Pointer acceleration, scroll speed & direction"

    if [[ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
        skip "no running session — applies on the next run from the desktop"
        return
    fi
    local t
    for t in gdbus kwriteconfig6; do
        command -v "$t" &>/dev/null || { warn "$t not found — pointer unchanged"; return; }
    done

    local list
    list="$(gdbus call --session --dest org.kde.KWin \
              --object-path /org/kde/KWin/InputDevice \
              --method org.kde.KWin.InputDeviceManager.ListPointers 2>/dev/null)" \
        || { warn "KWin not reachable — pointer acceleration unchanged"; return; }

    local -a devs=()
    mapfile -t devs < <(printf '%s' "$list" | grep -o "'[^']*'" | tr -d "'")
    (( ${#devs[@]} )) || { warn "KWin reports no pointer devices"; return; }

    local dev name vendor product target_sf want_sf cur_sf touched=0 seen=0
    for dev in "${devs[@]}"; do
        # Keyboards and consumer-control devices are on the pointer list too,
        # but can't accelerate at all.
        [[ "$(kwin_input_prop "$dev" supportsPointerAccelerationProfileFlat)" == true ]] || continue
        name="$(kwin_input_prop "$dev" name)"
        ((seen++))

        # Touchpad only — on a mouse the wheel would otherwise run backwards,
        # nobody here wants that.
        local is_touchpad=0
        kwin_is_touchpad "$dev" "$name" && is_touchpad=1
        target_sf="$(expected_scroll_factor "$is_touchpad")"
        want_sf="$(LC_NUMERIC=C printf '%.2f' "$target_sf" 2>/dev/null)"
        cur_sf="$(LC_NUMERIC=C printf '%.2f' "$(kwin_input_prop "$dev" scrollFactor)" 2>/dev/null)"

        if (( DRY_RUN )); then
            if [[ "$(kwin_input_prop "$dev" pointerAccelerationProfileFlat)" == true ]]; then
                skip "$name: already without acceleration"
            else
                info "dry-run: $name → no acceleration"
            fi
            if [[ "$cur_sf" == "$want_sf" ]]; then
                skip "$name: scroll factor already $target_sf"
            else
                info "dry-run: $name → scroll factor $target_sf"
            fi
            if (( is_touchpad )); then
                if [[ "$(kwin_input_prop "$dev" naturalScroll)" == true ]]; then
                    skip "$name: already scrolls naturally"
                else
                    info "dry-run: $name → natural scrolling"
                fi
            fi
            continue
        fi

        vendor="$(kwin_input_prop "$dev" vendor)"
        product="$(kwin_input_prop "$dev" product)"
        kwriteconfig6 --file kcminputrc \
            --group Libinput --group "$vendor" --group "$product" --group "$name" \
            --key PointerAccelerationProfile 1

        if [[ "$(kwin_input_prop "$dev" pointerAccelerationProfileFlat)" == true ]]; then
            skip "$name: already without acceleration"
        elif gdbus call --session --dest org.kde.KWin \
             --object-path "/org/kde/KWin/InputDevice/$dev" \
             --method org.freedesktop.DBus.Properties.Set \
             org.kde.KWin.InputDevice pointerAccelerationProfileFlat "<true>" &>/dev/null; then
            ok "$name: acceleration off"
            note "Pointer acceleration off: $name"
            ((touched++))
        else
            err "$name: acceleration could not be turned off"
        fi

        if [[ "$cur_sf" == "$want_sf" ]]; then
            skip "$name: scroll factor already $target_sf"
        elif gdbus call --session --dest org.kde.KWin \
             --object-path "/org/kde/KWin/InputDevice/$dev" \
             --method org.freedesktop.DBus.Properties.Set \
             org.kde.KWin.InputDevice scrollFactor "<double $target_sf>" &>/dev/null; then
            ok "$name: scroll factor $target_sf"
            note "Scroll factor $target_sf: $name"
            ((touched++))
        else
            err "$name: scroll factor could not be set"
        fi

        # Persist after the D-Bus call so deleting default 1.0 isn't undone if
        # KWin writes ScrollFactor=1 into kcminputrc on value change.
        if [[ "$want_sf" == "1.00" ]]; then
            kwriteconfig6 --file kcminputrc \
                --group Libinput --group "$vendor" --group "$product" --group "$name" \
                --key ScrollFactor --delete
        else
            kwriteconfig6 --file kcminputrc \
                --group Libinput --group "$vendor" --group "$product" --group "$name" \
                --key ScrollFactor "$target_sf"
        fi

        (( is_touchpad )) || continue
        kwriteconfig6 --file kcminputrc \
            --group Libinput --group "$vendor" --group "$product" --group "$name" \
            --key NaturalScroll true
        if [[ "$(kwin_input_prop "$dev" naturalScroll)" == true ]]; then
            skip "$name: already scrolls naturally"
        elif gdbus call --session --dest org.kde.KWin \
             --object-path "/org/kde/KWin/InputDevice/$dev" \
             --method org.freedesktop.DBus.Properties.Set \
             org.kde.KWin.InputDevice naturalScroll "<true>" &>/dev/null; then
            ok "$name: natural scrolling"
            note "Natural scrolling: $name"
            ((touched++))
        else
            err "$name: scroll direction could not be changed"
        fi
    done

    (( seen )) || skip "no pointer device that supports acceleration"
    if (( touched )); then
        info "The device entries are now saved in ~/.config/kcminputrc."
    fi
}

# ======================================================================
# Step 5c' — Dolphin side panels
# ======================================================================
# Without a saved state, Dolphin here opens all four docks at once — folder
# tree, places, info and terminal. Only places is wanted. Which docks are open
# is stored as a binary Qt blob (QMainWindow::saveState) in
# ~/.local/state/dolphinstaterc, along with window sizes Dolphin keeps
# rewriting. So no copying like the KDE configs, just a one-time default: if
# there is no state yet, it comes from the repo. After that the file belongs
# to Dolphin — show a dock and it stays.
setup_dolphin_layout() {
    step "Dolphin side panels"

    local file="$HOME/.local/state/dolphinstaterc" blob
    blob="$(sed -n 's/^State=//p' "$SENCIUM_DIR/config/kde/dolphinstaterc" 2>/dev/null)"
    [[ -n "$blob" ]] || { warn "config/kde/dolphinstaterc missing from the repo"; return; }

    if grep -q '^State=' "$file" 2>/dev/null; then
        skip "Dolphin already has its own state"
    elif (( DRY_RUN )); then
        info "dry-run: default to the places panel only"
    elif pgrep -x dolphin &>/dev/null; then
        warn "Dolphin is running — side panels unchanged. Close Dolphin, then run ./install.sh again"
    elif kwriteconfig6 --file "$file" --group State --key State "$blob"; then
        ok "places panel only"; note "Dolphin: places panel only"
    else
        err "dolphinstaterc could not be written"
    fi
}

# ======================================================================
# Step 5d — Restart Plasma
# ======================================================================
restart_plasma() {
    (( PLASMA_STOPPED || NEEDS_PLASMA_RESTART )) || return 0
    step "Restart Plasma"

    if (( DRY_RUN )); then
        info "dry-run: plasmashell would be stopped, then started again"
        return
    fi

    # Widgets bring their own fonts (ndot, ntype82) — refresh before the start,
    # otherwise the fresh shell still draws with the old set.
    command -v fc-cache &>/dev/null && fc-cache -f &>/dev/null && ok "font cache refreshed"

    # If plasmashell was stopped to write the panel config, there's no way
    # around it: without a start the desktop stays empty.
    if (( ! PLASMA_STOPPED )); then
        if ! plasmashell_running; then
            skip "no running Plasma session"
            return
        fi
        if (( ! RESTART_PLASMA )); then
            info "New widgets take effect after: kquitapp6 plasmashell && (plasmashell &)"
            return
        fi
        stop_plasmashell
    fi

    (( PLASMA_STOPPED )) && start_plasmashell
}

# ======================================================================
# Step 6 — Wallpaper
# ======================================================================
apply_wallpaper() {
    step "Wallpaper"

    # Initialize Wallpaper Workshop config & restore tracked Workshop wallpapers (wallpapers/workshop.json)
    if [[ -x "$SENCIUM_DIR/bin/sencium-workshop" ]]; then
        if (( DRY_RUN )); then
            info "dry-run: initialize Wallpaper Workshop config"
            "$SENCIUM_DIR/bin/sencium-workshop" sync --dry-run 2>/dev/null | while IFS= read -r line; do
                [[ -n "$line" ]] && info "dry-run: $line"
            done
        else
            local ws_out sync_line
            ws_out="$("$SENCIUM_DIR/bin/sencium-workshop" init 2>/dev/null)" || ws_out=""
            [[ -n "$ws_out" ]] && ok "workshop: $ws_out"
            if [[ -f "$SENCIUM_DIR/wallpapers/workshop.json" ]]; then
                if (( ! ASSUME_YES )) && [[ -t 0 ]]; then
                    "$SENCIUM_DIR/bin/sencium-workshop" sync --interactive --allow-unauthed || true
                else
                    while IFS= read -r sync_line; do
                        [[ -z "$sync_line" ]] && continue
                        if [[ "$sync_line" == *"pending Steam sign-in"* ]]; then
                            warn "workshop sync: $sync_line"
                        else
                            ok "workshop sync: $sync_line"
                        fi
                    done < <("$SENCIUM_DIR/bin/sencium-workshop" sync --allow-unauthed 2>/dev/null || true)
                fi
            fi
        fi
    fi

    # Which wallpaper plays is deliberately not in the repo (see
    # strip_desktop_state): bin/sencium-wallpaper picks a video from
    # wallpapers/Dynamic/ for every screen, or an image from
    # wallpapers/Static/ if there are no videos. Here and in the autostart
    # --keep only sets something if the desktops have nothing, so only
    # the Quickshell switcher (Meta+Shift+W) changes what is playing.
    local tool="$SENCIUM_DIR/bin/sencium-wallpaper" out line
    [[ -x "$tool" ]] || { warn "bin/sencium-wallpaper missing from the repo"; return; }

    # Lock screen: same background as the login screen — but only as long as
    # nothing else was picked (switcher), otherwise every run would undo it.
    # The file belongs to the switcher from then on, so it's not in COPIES.
    local lockplugin
    lockplugin="$(kreadconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin 2>/dev/null)" || lockplugin=""
    if [[ -n "$lockplugin" ]] && [[ -n "$(kreadconfig6 --file kscreenlockerrc --group Greeter \
            --group Wallpaper --group "$lockplugin" --group General --key Image 2>/dev/null)$(kreadconfig6 \
            --file kscreenlockerrc --group Greeter --group Wallpaper --group "$lockplugin" \
            --group General --key VideoUrls 2>/dev/null)" ]]; then
        skip "lock screen: keeping the picked wallpaper"
    elif (( DRY_RUN )); then
        info "dry-run: lock screen → $(basename "$LOGIN_BG")"
    elif "$tool" set "$SENCIUM_DIR/$LOGIN_BG" --lock &>/dev/null; then
        ok "lock screen → $(basename "$LOGIN_BG")"; note "Lock screen background set"
    else
        warn "lock screen background could not be set"
    fi

    if ! plasmashell_running; then
        skip "no running Plasma session — run bin/sencium-wallpaper --keep once logged in"
        return
    fi
    if (( DRY_RUN )); then
        "$tool" --keep --dry-run 2>&1 | while IFS= read -r out; do info "dry-run: $out"; done
        return
    fi
    # Put back what was playing before plasmashell was stopped for the panel
    # config — otherwise --keep below would find empty desktops and pick one.
    if [[ -n "${PREV_WALLPAPER:-}" && -f "$PREV_WALLPAPER" ]]; then
        local try restored=0
        for try in {1..20}; do
            "$tool" set "$PREV_WALLPAPER" --desktop &>/dev/null && { restored=1; break; }
            sleep 0.5
        done
        if (( restored )); then
            ok "desktop: kept $(basename "$PREV_WALLPAPER")"
            PREV_WALLPAPER=""
        else
            warn "could not restore $(basename "$PREV_WALLPAPER")"
        fi
    fi

    # --wait: plasmashell may still be starting up right after restart_plasma.
    if out="$("$tool" --keep --wait 2>&1)"; then
        while IFS= read -r line; do ok "$line"; done <<< "$out"
    else
        warn "wallpaper not set: $(printf '%s' "$out" | tail -1)"
    fi

    # Keep SDDM login screen wallpaper in sync if none has been written yet.
    if [[ -d "$SDDM_THEME_DST" && ! -f "$SDDM_THEME_DST/theme.conf.user" ]]; then
        local cur_wp=""
        cur_wp="$("$tool" current 2>/dev/null)" || cur_wp=""
        if [[ -n "$cur_wp" && -f "$cur_wp" ]]; then
            "$tool" set "$cur_wp" --login &>/dev/null && ok "login screen → $(basename "$cur_wp")" || true
        fi
    fi
}

# ======================================================================
# Step 7 — Bitwarden's SSH agent
# ======================================================================
# Two places, because neither is enough on its own:
#   config/environment.d/…  -> systemd user session, i.e. all GUI programs
#   ~/.ssh/config           -> also works where the variable doesn't arrive
# The shell itself stays untouched on purpose; ssh reads IdentityAgent from
# its config, so SSH_AUTH_SOCK isn't needed in the terminal.
# The agent itself is switched on in the Bitwarden app, which only works via
# the GUI — data.json is the encrypted vault and isn't touched here.
setup_ssh_agent() {
    step "SSH agent (Bitwarden)"

    local cfg="$HOME/.ssh/config"
    local begin="# >>> sencium: bitwarden ssh agent >>>"
    local end="# <<< sencium: bitwarden ssh agent <<<"
    local block tmp
    block="$begin
# SSH keys live in the Bitwarden vault. The block sits at the end on purpose:
# ssh takes the first match per option, so more specific Host entries further
# up still win.
Host *
    IdentityAgent $BW_SSH_SOCK
$end"

    if (( DRY_RUN )); then
        info "dry-run: IdentityAgent block in ~/.ssh/config"
    else
        mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
        [[ -f "$cfg" ]] || { : > "$cfg"; chmod 600 "$cfg"; }

        if grep -qF "$begin" "$cfg"; then
            # The block is already there — renew the content between the
            # markers, everything else in the file stays untouched.
            tmp="$(mktemp)"
            awk -v b="$begin" -v e="$end" -v blk="$block" '
                $0 == b { inblk = 1; print blk; next }
                $0 == e { inblk = 0; next }
                !inblk  { print }
            ' "$cfg" > "$tmp"
            if cmp -s "$tmp" "$cfg"; then
                skip "~/.ssh/config already set up"
            else
                cat "$tmp" > "$cfg"
                ok "~/.ssh/config updated"; note "SSH agent in ~/.ssh/config"
            fi
            rm -f "$tmp"
        else
            [[ -s "$cfg" ]] && printf '\n' >> "$cfg"
            printf '%s\n' "$block" >> "$cfg"
            chmod 600 "$cfg"
            ok "IdentityAgent added to ~/.ssh/config"; note "SSH agent in ~/.ssh/config"
        fi
    fi

    if [[ -S "$BW_SSH_SOCK" ]]; then
        ok "agent socket reachable"
    else
        skip "Bitwarden SSH agent socket inactive (enable in Bitwarden Settings → SSH agent)"
    fi
}

# ======================================================================
# Step 7b — Helium: autofill shortcut & background
# ======================================================================
# Both live in the profile rather than a config file. Helium rewrites
# Preferences completely on exit — a change under the running browser would
# be gone right away, so only while Helium is closed.
# Bitwarden suggests Ctrl+Shift+L for autofill, but Helium doesn't take the
# suggestion and leaves the key empty. On Linux Chromium doesn't protect
# these entries with a MAC (Secure Preferences), so setting them directly
# works.
HELIUM_PROFILE="$HOME/.config/net.imput.helium/Default"
HELIUM_BG="wallpapers/Static/crashed-spaceship-dark.jpeg"
HELIUM_AUTOFILL_KEY="linux:Ctrl+Shift+L"

helium_prefs_ok() {
    jq -e --arg id "$BW_EXT_ID" --arg key "$HELIUM_AUTOFILL_KEY" '
        .ntp.custom_background_local_to_device == true
        and (.extensions.commands[$key] // {} | .command_name == "autofill_login" and .extension == $id)
        and ([.extensions.commands // {} | .[] | select(.extension == $id and .command_name == "autofill_login")] | length == 1)
    ' "$HELIUM_PROFILE/Preferences" &>/dev/null
}

# Print Preferences the way they should look after this step: a possibly
# differently bound autofill key goes out, Ctrl+Shift+L goes in.
helium_prefs_filter() {
    jq -c --arg id "$BW_EXT_ID" --arg key "$HELIUM_AUTOFILL_KEY" '
        .ntp.custom_background_local_to_device = true
        | .extensions.commands = ((.extensions.commands // {})
            | with_entries(select(.value.extension != $id or .value.command_name != "autofill_login"))
            | .[$key] = {command_name: "autofill_login", extension: $id, global: false})
    ' "$HELIUM_PROFILE/Preferences"
}

setup_helium_profile() {
    step "Helium (autofill shortcut, background)"

    if ! command -v helium-browser &>/dev/null; then
        skip "Helium not installed"; return
    fi
    if [[ ! -f "$HELIUM_PROFILE/Preferences" ]]; then
        skip "no Helium profile yet — start Helium once, then run ./install.sh again"
        return
    fi
    command -v jq &>/dev/null || { warn "jq missing — Helium profile unchanged"; return; }

    local src="$SENCIUM_DIR/$HELIUM_BG" bg_ok=1 prefs_ok=1 tmp
    [[ -f "$src" ]] || src="$SENCIUM_DIR/$LOGIN_BG"
    if [[ -f "$src" ]]; then
        cmp -s "$src" "$HELIUM_PROFILE/background.jpg" || bg_ok=0
    fi
    helium_prefs_ok || prefs_ok=0

    if (( bg_ok && prefs_ok )); then
        skip "Ctrl+Shift+L and background already set"; return
    fi
    if (( DRY_RUN )); then
        (( bg_ok ))    || info "dry-run: background would be set"
        (( prefs_ok )) || info "dry-run: Ctrl+Shift+L → Bitwarden autofill"
        return
    fi
    if pgrep -x helium &>/dev/null; then
        skip "Helium is open — close it once and re-run to sync background & autofill"
        return
    fi

    if (( ! bg_ok )); then
        if install -m 600 "$src" "$HELIUM_PROFILE/background.jpg"; then
            ok "background set"; note "Helium background set"
        else
            err "Helium background could not be copied"
        fi
    fi
    if (( ! prefs_ok )); then
        tmp="$(mktemp)"
        if helium_prefs_filter > "$tmp" && [[ -s "$tmp" ]] \
           && install -m 600 "$tmp" "$HELIUM_PROFILE/Preferences"; then
            ok "Ctrl+Shift+L → Bitwarden autofill"; note "Helium: Ctrl+Shift+L for Bitwarden autofill"
        else
            err "Helium Preferences could not be written"
        fi
        rm -f "$tmp"
    fi
}

# ======================================================================
# Step 8 — Wrap-up
# ======================================================================
finish() {
    step "Wrap-up"

    # --- Custom Box-Drawn Sencium Summary Card ---
    printf '\n'
    printf '  %s╭─ %sSencium Summary%s %s──────────────────────────────╮%s\n' "$GRY" "$B$CYN" "$R" "$GRY" "$R"
    printf '  %s│%s  %s✓ Changed:%s %-4d  %s! Warnings:%s %-4d  %s✗ Errors:%s %-3d%s│%s\n' \
        "$GRY" "$R" "$GRN" "$R" "${#CHANGED[@]}" "$YLW" "$R" "${#WARNINGS[@]}" "$RED" "$R" "$ERRORS" "$GRY" "$R"
    printf '  %s╰────────────────────────────────────────────────╯%s\n\n' "$GRY" "$R"

    if (( ${#CHANGED[@]} == 0 )); then
        ok "Nothing to do — the system already matched the repo."
    else
        say "  ${B}Applied changes:${R}"
        local c
        for c in "${CHANGED[@]}"; do printf '    %s•%s %s\n' "$GRN" "$R" "$c"; done
    fi

    if (( ${#WARNINGS[@]} )); then
        printf '\n%sWarnings (%d):%s\n' "$YLW" "${#WARNINGS[@]}" "$R"
        local w
        for w in "${WARNINGS[@]}"; do printf '  %s!%s %s\n' "$YLW" "$R" "$w"; done
    fi

    if (( NEEDS_RELOGIN )); then
        printf '\n'
        info "Log out and back in once for colour scheme, cursor, window decoration and group changes."
    fi
    if (( NEEDS_REBOOT )); then
        printf '\n'
        info "The new login screen only appears after a reboot."
    fi

    offer_reboot
}

# At the very end, so everything is printed first. The question was asked at
# the start (collect_answers); here only the countdown runs, so the reboot
# doesn't run over anyone who changed their mind in the meantime.
offer_reboot() {
    (( DRY_RUN || ! DO_REBOOT )) && return
    (( ${#CHANGED[@]} )) || { info "Nothing changed — no reboot needed."; return; }

    printf '\n'
    info "Rebooting in 10s — Ctrl+C aborts."
    sleep 10
    systemctl reboot
}

# ======================================================================
# Mode: status
# ======================================================================
mode_status() {
    banner
    DRY_RUN=1

    resolve_rgb
    resolve_deck
    resolve_panel
    (( RGB == 1 )) && COPIES+=("${RGB_COPIES[@]}")
    (( DECK == 1 )) && COPIES+=("${DECK_COPIES[@]}")

    step "Machine settings"
    if [[ -f "$SETTINGS_FILE" ]]; then
        local k
        for k in panel rgb streamdeck apps ai_shortcut mouse_scroll_factor touchpad_scroll_factor; do
            [[ -n "$(setting "$k")" ]] && ok "$k = $(setting "$k")"
        done
    else
        info "none remembered yet — ./install.sh asks and saves them to $SETTINGS_FILE"
    fi

    step "Packages"
    local -a wanted=("${PKGS_CORE[@]}" "${PKGS_THEME[@]}" "${PKGS_LOGIN[@]}" "${PKGS_APPS[@]}")
    (( RGB == 1 )) && wanted+=("${PKGS_RGB[@]}")
    (( DECK == 1 )) && wanted+=("${PKGS_DECK[@]}")
    local p entry src dst target tmp dir glob pkg id want
    local -a missing=()
    mapfile -t missing < <(find_missing_packages "${wanted[@]}")
    if (( ${#missing[@]} )); then
        warn "missing (${#missing[@]}): ${missing[*]}"
    else
        ok "all ${#wanted[@]} packages installed"
    fi

    step "Symlinks"
    for entry in "${LINKS[@]}"; do
        src="$SENCIUM_DIR/${entry%%|*}"; dst="$HOME/${entry##*|}"
        if [[ -L "$dst" && "$(readlink -f "$dst")" == "$(readlink -f "$src")" ]]; then
            ok "${entry##*|}"
        else
            warn "${entry##*|} not linked"
        fi
    done

    step "KDE/GTK configs"
    for entry in "${COPIES[@]}"; do
        src="$SENCIUM_DIR/${entry%%|*}"; target="${entry##*|}"; dst="$HOME/$target"
        [[ -f "$src" ]] || { warn "${entry%%|*} missing from the repo"; continue; }
        tmp="$(mktemp)"; rendered "$src" "$target" > "$tmp"
        # Desktop widgets and wallpapers are machine-local (see
        # strip_desktop_state) — compare with them filtered out, otherwise
        # every shuffled wallpaper would show up as drift.
        if [[ "$target" == .config/plasma-org.kde.plasma.desktop-appletsrc ]]; then
            if cmp -s "$tmp" <(strip_desktop_state < "$dst" 2>/dev/null); then
                ok "$target"; else warn "$target differs"; fi
        elif cmp -s "$tmp" "$dst"; then ok "$target"; else warn "$target differs"; fi
        rm -f "$tmp"
    done

    step "Themes"
    local tsrc tdst
    for entry in "${THEME_ASSETS[@]}"; do
        tsrc="$SENCIUM_DIR/${entry%%|*}"; tdst="$HOME/${entry##*|}"
        if [[ -d "$tdst" ]] && diff -rq "$tsrc" "$tdst" &>/dev/null; then
            ok "$(basename "$tdst")"
        elif [[ -d "$tdst" ]]; then
            warn "$(basename "$tdst") differs"
        else
            warn "$(basename "$tdst") not installed"
        fi
    done
    for entry in "$SENCIUM_DIR"/themes/color-schemes/*.colors \
                 "$SENCIUM_DIR"/themes/konsole/*; do
        [[ -f "$entry" ]] || continue
        case "$entry" in
            *.colors) tdst="$HOME/.local/share/color-schemes/$(basename "$entry")" ;;
            *)        tdst="$HOME/.local/share/konsole/$(basename "$entry")" ;;
        esac
        cmp -s "$entry" "$tdst" && ok "$(basename "$entry")" || warn "$(basename "$entry") differs / missing"
    done

    step "Pointer acceleration"
    if [[ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] || ! command -v gdbus &>/dev/null; then
        skip "no running session — can't check"
    else
        local -a devs=()
        mapfile -t devs < <(gdbus call --session --dest org.kde.KWin \
              --object-path /org/kde/KWin/InputDevice \
              --method org.kde.KWin.InputDeviceManager.ListPointers 2>/dev/null \
            | grep -o "'[^']*'" | tr -d "'")
        local dev name found=0 is_touchpad target_sf want_sf cur_sf
        for dev in "${devs[@]}"; do
            [[ "$(kwin_input_prop "$dev" supportsPointerAccelerationProfileFlat)" == true ]] || continue
            found=1
            name="$(kwin_input_prop "$dev" name)"
            is_touchpad=0
            kwin_is_touchpad "$dev" "$name" && is_touchpad=1
            target_sf="$(expected_scroll_factor "$is_touchpad")"
            want_sf="$(LC_NUMERIC=C printf '%.2f' "$target_sf" 2>/dev/null)"
            cur_sf="$(LC_NUMERIC=C printf '%.2f' "$(kwin_input_prop "$dev" scrollFactor)" 2>/dev/null)"
            if [[ "$(kwin_input_prop "$dev" pointerAccelerationProfileFlat)" != true ]]; then
                warn "$name: acceleration still on"
            elif [[ "$cur_sf" != "$want_sf" ]]; then
                warn "$name: scroll factor $cur_sf (expected $want_sf)"
            else
                ok "$name (scroll $target_sf)"
            fi
        done
        (( found )) || skip "no pointer device that supports acceleration"
    fi

    step "Login screen (SDDM · Sencium Noir)"
    if ! command -v sddm &>/dev/null; then
        warn "sddm not installed"
    else
        [[ -f "$SDDM_THEME_DST/Main.qml" ]] \
            && ok "Sencium Noir theme installed" || warn "Sencium Noir theme not installed in $SDDM_THEME_DST"
        [[ "$(cat "$SDDM_CONF" 2>/dev/null)" == "$(sddm_conf_content)" ]] \
            && ok "$SDDM_CONF matches" || warn "$SDDM_CONF missing / differs"
        cmp -s "$SENCIUM_DIR/login/sencium-login-wallpaper" "$LOGIN_HELPER" \
            && cmp -s "$SENCIUM_DIR/login/org.sencium.login-wallpaper.policy" "$LOGIN_POLICY" \
            && ok "switcher may set the login background" \
            || warn "login wallpaper helper missing / differs"
        cmp -s "$SENCIUM_DIR/login/sencium-login-theme" "$LOGIN_THEME_HELPER" \
            && cmp -s "$SENCIUM_DIR/login/org.sencium.login-theme.policy" "$LOGIN_THEME_POLICY" \
            && ok "switcher may switch SDDM theme & cursor" \
            || warn "login theme helper missing / differs"
        cmp -s "$SENCIUM_DIR/login/system-auth" "$PAM_SYSTEM_AUTH" \
            && ok "progressive login lockout (30s → 1m → 10m) configured" \
            || warn "$PAM_SYSTEM_AUTH differs (no progressive lockout)"
        local cursor; cursor="$(cursor_theme)"
        [[ -z "$cursor" || -d "/usr/share/icons/$cursor" ]] \
            && ok "cursor available to the greeter" || warn "cursor $cursor not in /usr/share/icons"
    fi
    if [[ -L /etc/systemd/system/display-manager.service ]] \
       && [[ "$(basename "$(readlink -f /etc/systemd/system/display-manager.service)")" == "sddm.service" ]]; then
        ok "SDDM is the login manager"
    else
        warn "login manager is not SDDM"
    fi

    step "Helium extensions (Bitwarden, SponsorBlock)"
    if ! command -v helium-browser &>/dev/null; then
        skip "Helium not installed"
    else
        want="$(helium_policy_json)"
        [[ "$(cat "$HELIUM_POLICY" 2>/dev/null)" == "$want" && ! -e "$HELIUM_LEGACY_POLICY" ]] \
            && ok "forced" || warn "policy missing / differs"
    fi

    step "NordVPN"
    if ! command -v nordvpn &>/dev/null; then
        skip "NordVPN not installed"
    else
        if id -nG "$USER" 2>/dev/null | tr ' ' '\n' | grep -qx nordvpn; then
            ok "$USER in nordvpn group"
        else
            warn "$USER not in nordvpn group"
        fi
        if systemctl is-enabled --quiet nordvpnd.service && systemctl is-active --quiet nordvpnd.service; then
            ok "nordvpnd.service enabled and running"
        else
            warn "nordvpnd.service not enabled / running"
        fi
    fi

    step "Wallpaper Workshop"
    if [[ -x "$SENCIUM_DIR/bin/sencium-workshop" && -f "$SENCIUM_DIR/wallpapers/workshop.json" ]]; then
        local ws_json ws_total ws_pending
        ws_json="$("$SENCIUM_DIR/bin/sencium-workshop" status 2>/dev/null)" || ws_json=""
        ws_total="$(printf '%s' "$ws_json" | jq -r '.manifest_count // 0' 2>/dev/null || echo 0)"
        ws_pending="$(printf '%s' "$ws_json" | jq -r '.pending_sync_count // 0' 2>/dev/null || echo 0)"
        if (( ws_total == 0 )); then
            skip "no Workshop wallpapers tracked in wallpapers/workshop.json"
        elif (( ws_pending == 0 )); then
            ok "all $ws_total tracked Workshop wallpaper(s) installed"
        else
            warn "$ws_pending of $ws_total tracked Workshop wallpaper(s) missing — run bin/sencium-workshop sync"
        fi
    else
        skip "no wallpapers/workshop.json manifest"
    fi

    step "RGB"
    if (( RGB == 0 )); then
        skip "RGB off on this machine"
        [[ -n "$(rgb_leftovers)" ]] && warn "RGB setup still installed — ./install.sh --no-rgb removes it"
    elif ! command -v openrgb &>/dev/null; then
        warn "OpenRGB not installed"
    else
        local f
        for f in "${RGB_FILES[@]}" ; do
            cmp -s "$SENCIUM_DIR/rgb/$f" "$RGB_LIB/$f" && ok "$f installed" || warn "$f missing / differs in $RGB_LIB"
        done
        cmp -s "$SENCIUM_DIR/rgb/sencium-rgbd.service" "$RGB_UNIT" \
            && ok "unit installed" || warn "sencium-rgbd.service missing / differs"
        cmp -s "$SENCIUM_DIR/rgb/$(basename "$RGB_UDEV")" "$RGB_UDEV" \
            && ok "keyboard privacy rule installed" || warn "$(basename "$RGB_UDEV") missing / differs"
        cmp -s "$SENCIUM_DIR/rgb/$(basename "$RGB_RESUME_UNIT")" "$RGB_RESUME_UNIT" \
            && systemctl is-enabled --quiet sencium-rgb-resume.service \
            && ok "restart after suspend set up" || warn "sencium-rgb-resume.service missing / not enabled"
        for f in openrgb.service sencium-rgbd.service; do
            systemctl is-active --quiet "$f" && ok "$f running" || warn "$f not running"
        done
    fi

    step "Stream Deck"
    if (( DECK == 0 )); then
        skip "Stream Deck off on this machine"
        [[ -n "$(deck_leftovers)" ]] && warn "Stream Deck setup still installed — ./install.sh --no-streamdeck removes it"
    elif ! command -v opendeck &>/dev/null; then
        warn "OpenDeck not installed"
    else
        for f in "$SENCIUM_DIR/streamdeck/$DECK_PLUGIN"/{manifest.json,plugin.mjs}; do
            cmp -s "$f" "$DECK_DIR/$DECK_PLUGIN/$(basename "$f")" && ok "$(basename "$f") installed" \
                || warn "$(basename "$f") missing / differs — run bin/sencium-deck setup"
        done
    fi

    step "Helium"
    if ! command -v helium-browser &>/dev/null; then
        skip "Helium not installed"
    elif [[ ! -f "$HELIUM_PROFILE/Preferences" ]]; then
        warn "no Helium profile yet"
    else
        helium_prefs_ok && ok "Ctrl+Shift+L → Bitwarden autofill" \
            || warn "Ctrl+Shift+L not bound to Bitwarden autofill"
        local hbg="$SENCIUM_DIR/$HELIUM_BG"
        [[ -f "$hbg" ]] || hbg="$SENCIUM_DIR/$LOGIN_BG"
        if [[ -f "$hbg" ]]; then
            cmp -s "$hbg" "$HELIUM_PROFILE/background.jpg" \
                && ok "background matches the repo" || warn "background differs"
        fi
    fi

    step "SSH agent (Bitwarden)"
    if grep -qF "IdentityAgent $BW_SSH_SOCK" "$HOME/.ssh/config" 2>/dev/null; then
        ok "~/.ssh/config points to the Bitwarden agent"
    else
        warn "~/.ssh/config without IdentityAgent entry"
    fi
    if [[ -S "$BW_SSH_SOCK" ]]; then
        ok "agent socket reachable"
    else
        warn "agent socket missing — enable it in Bitwarden under Settings → SSH agent"
    fi

    step "Widgets"
    for entry in "${WIDGET_SOURCES[@]}"; do
        dir="${entry%%|*}"; glob="${entry##*|}"
        # shellcheck disable=SC2086
        for pkg in "$SENCIUM_DIR/$dir"/$glob; do
            [[ -f "$pkg/metadata.json" ]] || continue
            id="$(jq -r '.KPlugin.Id // empty' "$pkg/metadata.json" 2>/dev/null)"
            if [[ -d "$HOME/.local/share/plasma/plasmoids/$id" ]]; then ok "$id"; else warn "$id not installed"; fi
        done
    done

    printf '\n'
    if (( ${#WARNINGS[@]} )); then
        say "${YLW}${#WARNINGS[@]} difference(s) — ./install.sh brings the system in line.${R}"
        # Like `git diff --exit-code`: difference -> exit code 1, so the call
        # can be hooked into your own scripts.
        ERRORS=1
    else
        say "${GRN}System and repo match.${R}"
    fi
}

# ======================================================================
# Mode: setup (default)
# ======================================================================
# Used by status mode (defaults to off unless --rgb is explicitly passed).
resolve_rgb() {
    (( RGB != -1 )) && return
    [[ "$(setting rgb)" == yes ]] && RGB=1 || RGB=0
}

resolve_deck() {
    (( DECK != -1 )) && return
    [[ "$(setting streamdeck)" == yes ]] && DECK=1 || DECK=0
}

# Status mode never asks: without a remembered choice it compares against the
# repo panel as-is (the auto-hiding one).
resolve_panel() {
    [[ -n "$PANEL_MODE" ]] && return
    PANEL_MODE="$(setting panel)"
    [[ "$PANEL_MODE" == normal ]] || PANEL_MODE=oled
}

collect_answers() {
    step "Setup options"

    (( RECONFIGURE )) && unset 'SETTINGS[panel]' 'SETTINGS[rgb]' 'SETTINGS[streamdeck]' 'SETTINGS[apps]'

    if (( SKIP_PACKAGES )); then
        SYS_UPDATE=0
        SKIP_APPS=1
    else
        if (( SYS_UPDATE == -1 )); then
            if ask "Run system update (paru -Syu) first?" y; then
                SYS_UPDATE=1
            else
                SYS_UPDATE=0
            fi
        fi

        if (( SKIP_APPS == -1 )); then
            case "$(setting apps)" in
                yes) SKIP_APPS=0 ;;
                no)  SKIP_APPS=1 ;;
                *)   if ask "Install desktop applications (Helium, Zed, Discord, Spotify, etc.)?" y; then
                         SKIP_APPS=0
                     else
                         SKIP_APPS=1
                     fi ;;
            esac
        fi
        (( SKIP_APPS )) && save_setting apps no || save_setting apps yes
    fi

    if (( RGB == -1 )); then
        case "$(setting rgb)" in
            yes) RGB=1 ;;
            no)  RGB=0 ;;
            *)   if ask "Set up RGB lighting (OpenRGB + effects)?" n; then
                     RGB=1
                 else
                     RGB=0
                 fi
                 RGB_EXPLICIT=1 ;;
        esac
    fi
    (( RGB == 1 )) && save_setting rgb yes || save_setting rgb no
    (( RGB == 1 )) && COPIES+=("${RGB_COPIES[@]}")

    if (( DECK == -1 )); then
        case "$(setting streamdeck)" in
            yes) DECK=1 ;;
            no)  DECK=0 ;;
            *)   if ask "Set up a Stream Deck (OpenDeck + sencium pages)?" n; then
                     DECK=1
                 else
                     DECK=0
                 fi
                 DECK_EXPLICIT=1 ;;
        esac
    fi
    (( DECK == 1 )) && save_setting streamdeck yes || save_setting streamdeck no
    (( DECK == 1 )) && COPIES+=("${DECK_COPIES[@]}")

    # Experimental: never asked, only with --lyrics-align
    case "$ALIGN" in
        1) save_setting lyrics_align yes ;;
        0) save_setting lyrics_align no ;;
        *) [[ "$(setting lyrics_align)" == yes ]] && ALIGN=1 || ALIGN=0 ;;
    esac

    if [[ -z "$PANEL_MODE" ]]; then
        PANEL_MODE="$(setting panel)"
        if [[ "$PANEL_MODE" != normal && "$PANEL_MODE" != oled ]]; then
            explain "normal: the taskbar is always visible at the bottom." \
                    "oled:   it hides itself 2 s after the pointer leaves, so it can't burn in."
            PANEL_MODE="$(choose "Taskbar style" normal normal oled)"
        fi
    fi
    save_setting panel "$PANEL_MODE"

    if (( SKIP_WIDGETS )); then
        UPDATE_WIDGETS=0
    elif (( UPDATE_WIDGETS == -1 )); then
        if widgets_dirty; then
            UPDATE_WIDGETS=0
        elif ask "Pull widget sources from upstream first?" n; then
            UPDATE_WIDGETS=1
        else
            UPDATE_WIDGETS=0
        fi
    elif (( UPDATE_WIDGETS == 1 )) && widgets_dirty; then
        warn "widgets/ has uncommitted changes — upstream sync skipped"
        UPDATE_WIDGETS=0
    fi

    if (( SET_LOGIN_SHELL == -1 )); then
        if (( SKIP_PACKAGES )) || login_shell_is_fish; then
            SET_LOGIN_SHELL=0
        elif ask "Make fish the default login shell?" y; then
            SET_LOGIN_SHELL=1
        else
            SET_LOGIN_SHELL=0
        fi
    fi

    if (( RESTART_PLASMA == -1 )); then
        if (( SKIP_CONFIGS )) || ! plasmashell_running; then
            RESTART_PLASMA=1
        elif ask "Restart plasmashell to apply panel & taskbar configs?" y; then
            RESTART_PLASMA=1
        else
            RESTART_PLASMA=0
        fi
    fi

    if (( DO_REBOOT == -1 )); then
        explain "The SDDM login screen and a changed login shell take effect" \
                "after a reboot. A 10s countdown runs before rebooting."
        if ask "Reboot at the end?" n; then
            DO_REBOOT=1
        else
            DO_REBOOT=0
        fi
    fi
}

mode_setup() {
    banner
    preflight
    collect_answers

    # Get the sudo ticket once up front and keep it warm for the run.
    # Without the package step no root is needed at all — so don't ask then.
    if ! (( DRY_RUN || SKIP_PACKAGES )); then
        sudo -v || { err "sudo is required."; exit 1; }
        while true; do sudo -n true; sleep 60; kill -0 "$$" 2>/dev/null || exit; done 2>/dev/null &
        SUDO_KEEPALIVE=$!
        trap 'kill "$SUDO_KEEPALIVE" 2>/dev/null' EXIT
    fi

    (( SKIP_PACKAGES )) || install_packages
    (( SKIP_PACKAGES || SKIP_APPS )) || install_helium_extensions
    (( SKIP_PACKAGES || SKIP_APPS )) || set_default_apps
    (( SKIP_PACKAGES || SKIP_APPS )) || setup_nordvpn
    (( UPDATE_WIDGETS == 1 )) && refresh_widgets_from_upstream
    (( SKIP_WIDGETS )) || install_widgets
    if ! (( SKIP_CONFIGS )); then
        install_themes
        deploy_links
        deploy_copies
        apply_pointer_settings
        setup_dolphin_layout
    fi
    # Must come before everything that needs plasmashell (the wallpaper talks
    # to it via D-Bus): deploy_copies stops it when panels are involved.
    restart_plasma
    if ! (( SKIP_CONFIGS )); then
        # These need root. Without the package step there's no sudo ticket:
        # the login screen is left out then, RGB asks for the password itself.
        (( SKIP_PACKAGES )) || install_login_screen
        install_rgb
        install_deck
        install_align
        apply_wallpaper
        setup_ssh_agent
        setup_helium_profile
        apply_shell
    fi
    finish
}

usage() {
    cat <<EOF
sencium — install / update

  ./install.sh                Installs or updates everything (prompts up front)
  ./install.sh status         Shows differences, changes nothing
  ./install.sh help           This overview

All prompts are asked once up front and can be pre-answered with flags:

  -y, --yes                   Take all defaults without prompting (RGB, Stream Deck: off, reboot: off)
      --update-widgets        Pull widget sources from upstream first
      --no-update-widgets     Use the repo state (default)
      --sys-update            Run 'paru -Syu' first (default)
      --no-sys-update         Install without a system update
      --login-shell           Make fish the login shell (default)
      --no-login-shell        Leave the login shell alone
      --restart-plasma        Restart plasmashell during the run (default)
      --no-restart-plasma     Don't touch plasmashell; the panel config is
                              left out then
      --reboot                Reboot at the end
      --no-reboot             Don't reboot, without asking
      --rgb                   Set up OpenRGB + the effects
      --no-rgb                No RGB (default); removes an existing RGB setup
      --streamdeck            Set up OpenDeck + the Stream Deck pages
      --no-streamdeck         No Stream Deck (default); removes the autostart and
                              the sencium plugin again
      --lyrics-align          Experimental: exact lyrics with speech recognition (2 GB)
      --no-lyrics-align       No speech recognition (default); removes it if installed
      --panel normal|oled     Taskbar always visible, or auto-hiding (OLED)
      --reconfigure           Ask the remembered machine settings again

Machine settings (taskbar, RGB, Stream Deck, apps, AI key) are asked once and remembered
in $SETTINGS_FILE — flags update them.

More options:
      --skip-apps             Core + theming only, no applications
      --skip-packages         Skip the package step; then runs entirely
                              without sudo, but also leaves out the login screen
      --skip-configs          Don't deploy configs/themes
      --skip-widgets          Don't install plasmoids
  -n, --dry-run               Only show what would happen

Updating: just 'git pull && ./install.sh'. Every step is idempotent —
packages via --needed, plasmoids via kpackagetool6 -u, configs only when
different.

Exit code: 0 if everything went fine, 1 on errors. 'status' returns 1 as
soon as repo and system differ — handy for your own scripts.
EOF
}

# ======================================================================
# Arguments
# ======================================================================
MODE="setup"
while (( $# )); do
    case "$1" in
        status)               MODE="status" ;;
        help|-h|--help)       usage; exit 0 ;;
        -y|--yes)             ASSUME_YES=1 ;;
        --update-widgets)     UPDATE_WIDGETS=1 ;;
        --no-update-widgets)  UPDATE_WIDGETS=0 ;;
        --sys-update)         SYS_UPDATE=1 ;;
        --no-sys-update)      SYS_UPDATE=0 ;;
        --login-shell)        SET_LOGIN_SHELL=1 ;;
        --no-login-shell)     SET_LOGIN_SHELL=0 ;;
        --restart-plasma)     RESTART_PLASMA=1 ;;
        --no-restart-plasma)  RESTART_PLASMA=0 ;;
        --reboot)             DO_REBOOT=1 ;;
        --no-reboot)          DO_REBOOT=0 ;;
        --rgb)                RGB=1; RGB_EXPLICIT=1 ;;
        --no-rgb)             RGB=0; RGB_EXPLICIT=1 ;;
        --streamdeck)         DECK=1; DECK_EXPLICIT=1 ;;
        --no-streamdeck)      DECK=0; DECK_EXPLICIT=1 ;;
        --lyrics-align)       ALIGN=1 ;;
        --no-lyrics-align)    ALIGN=0; ALIGN_REMOVE=1 ;;
        --panel)              PANEL_MODE="${2:-}"; shift ;;
        --panel=*)            PANEL_MODE="${1#--panel=}" ;;
        --reconfigure)        RECONFIGURE=1 ;;
        --skip-apps)          SKIP_APPS=1 ;;
        --skip-packages)      SKIP_PACKAGES=1 ;;
        --skip-configs)       SKIP_CONFIGS=1 ;;
        --skip-widgets)       SKIP_WIDGETS=1 ;;
        -n|--dry-run)         DRY_RUN=1 ;;
        *) err "Unknown argument: $1"; say ""; usage; exit 1 ;;
    esac
    shift
done

if [[ -n "$PANEL_MODE" && "$PANEL_MODE" != normal && "$PANEL_MODE" != oled ]]; then
    err "--panel takes normal or oled, not: $PANEL_MODE"; exit 1
fi
load_settings

case "$MODE" in
    status) mode_status ;;
    *)      mode_setup ;;
esac

# Exit code 1 if something went wrong (for `status`: if repo and system
# differ). Plain warnings don't count.
(( ERRORS )) && exit 1
exit 0
