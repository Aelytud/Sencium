#!/usr/bin/env bash
# sencium — install / update script
#
# One command for both: first install and update. Every step checks for
# itself what is already there (package installed? symlink correct? config
# identical?) and skips or updates accordingly.
#
#   ./install.sh              Setup — installs or updates everything
#   ./install.sh save         Pull the current system state back into the repo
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
SKIP_APPS=0
SKIP_PACKAGES=0
SKIP_CONFIGS=0
SKIP_WIDGETS=0
DRY_RUN=0

# ======================================================================
# Output
# ======================================================================
if [[ -t 1 ]]; then
    B=$'\e[1m'; DIM=$'\e[2m'; R=$'\e[0m'
    RED=$'\e[31m'; GRN=$'\e[32m'; YLW=$'\e[33m'; BLU=$'\e[34m'
else
    B=""; DIM=""; R=""; RED=""; GRN=""; YLW=""; BLU=""
fi

WARNINGS=()
CHANGED=()          # what this run actually changed
ERRORS=0            # real errors -> exit code 1, so the run can be scripted
NEEDS_PLASMA_RESTART=0
PLASMA_STOPPED=0    # plasmashell was stopped for writing -> must come back
NEEDS_RELOGIN=0
NEEDS_REBOOT=0      # e.g. after switching the login manager

say()   { printf '%s\n' "$*"; }
step()  { printf '\n%s==>%s %s%s%s\n' "$BLU" "$R" "$B" "$*" "$R"; }
ok()    { printf '  %s✓%s %s\n' "$GRN" "$R" "$*"; }
skip()  { printf '  %s·%s %s\n' "$DIM" "$R" "$*"; }
info()  { printf '  %s→%s %s\n' "$BLU" "$R" "$*"; }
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
    eza bat hwinfo expac wl-clipboard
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
)

# Login screen: SDDM plus what SilentSDDM itself lists as dependencies
# (virtual keyboard, image formats, multimedia backend for the background).
# Plasma 6.7 does ship plasma-login-manager, but that one knows no SDDM
# themes — hence the switch.
PKGS_LOGIN=(
    sddm
    qt6-svg qt6-virtualkeyboard qt6-multimedia qt6-multimedia-ffmpeg
    qt6-imageformats
)

# Directory name under themes/sddm/ and value for Current= in the SDDM config.
SDDM_THEME="silent"

# Apps installed by hand on top of this setup.
PKGS_APPS=(
    firefox helium-browser-bin thunderbird
    vim zed visual-studio-code-electron-bin claude-code
    antigravity-ide antigravity-cli
    obsidian onlyoffice-bin bitwarden
    discord element zapzap
    spotify audacity obs-studio krita
    openrgb python-evdev      # RGB: OpenRGB server + key presses for sencium-rgbd
    steam modrinth-app
    nuvio-desktop-bin filezilla
    nordvpn-bin nordvpn-gui-bin
)

# ======================================================================
# Config manifest — single source of truth for install *and* save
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
)

# KDE and GTK configs: copy, don't link. Plasma and kde-gtk-config rewrite
# these files via temp+rename — a symlink would be gone afterwards.
# Way back: `./install.sh save`.
COPIES=(
    "config/kde/kdeglobals|.config/kdeglobals"
    "config/kde/kdedefaults/kdeglobals|.config/kdedefaults/kdeglobals"
    "config/kde/kwinrc|.config/kwinrc"
    "config/kde/plasmarc|.config/plasmarc"
    "config/kde/plasmashellrc|.config/plasmashellrc"
    "config/kde/ksplashrc|.config/ksplashrc"
    "config/kde/kcminputrc|.config/kcminputrc"
    "config/kde/plasma-org.kde.plasma.desktop-appletsrc|.config/plasma-org.kde.plasma.desktop-appletsrc"
    "config/kde/dolphinrc|.config/dolphinrc"
    "config/kde/konsolerc|.config/konsolerc"
    "config/kde/kglobalshortcutsrc|.config/kglobalshortcutsrc"
    "config/kde/kscreenlockerrc|.config/kscreenlockerrc"
    "config/gtk/gtk-3.0/settings.ini|.config/gtk-3.0/settings.ini"
    "config/gtk/gtk-4.0/settings.ini|.config/gtk-4.0/settings.ini"
    "config/gtk/xsettingsd/xsettingsd.conf|.config/xsettingsd/xsettingsd.conf"
    "config/environment.d/10-bitwarden-ssh-agent.conf|.config/environment.d/10-bitwarden-ssh-agent.conf"
    # Autostart, not a config in the strict sense: Bitwarden rewrites this
    # file itself when its "start on login" switch is toggled — so copy it
    # like the KDE files, giving `save` a way back.
    "config/autostart/bitwarden.desktop|.config/autostart/bitwarden.desktop"
    # Random wallpaper: launcher for the app menu/KRunner ("wp", "wallpaper")
    # and autostart at login. Exec needs the absolute repo path —
    # ~/.local/bin is not on the Plasma session's PATH.
    "config/applications/sencium-wallpaper.desktop|.local/share/applications/sencium-wallpaper.desktop"
    "config/autostart/sencium-wallpaper.desktop|.config/autostart/sencium-wallpaper.desktop"
    # RGB presets for the app menu/KRunner ("rgb").
    "config/applications/sencium-rgb-magma.desktop|.local/share/applications/sencium-rgb-magma.desktop"
    "config/applications/sencium-rgb-off.desktop|.local/share/applications/sencium-rgb-off.desktop"
    # Helium's own icon fills the whole 256 px, the Tela icons around it in the
    # panel only about 208 — this copy has the same margin. Tela has no Helium
    # icon, so the lookup falls through to hicolor, and ~/.local comes first.
    "icons/helium-browser.png|.local/share/icons/hicolor/256x256/apps/helium-browser.png"
)

# Bitwarden Desktop ships its own SSH agent. The socket path is fixed, but
# the agent has to be switched on in the app (GUI, see below).
BW_SSH_SOCK="$HOME/.bitwarden-ssh-agent.sock"

# Files that contain the repo path (wallpapers, launchers). The repo holds the
# placeholder __SENCIUM_DIR__ instead, replaced on deploy — so the repo also
# works under a different path or user name.
TEMPLATED=(
    ".config/plasmarc"
    ".config/plasma-org.kde.plasma.desktop-appletsrc"
    ".config/kscreenlockerrc"
    ".local/share/applications/sencium-wallpaper.desktop"
    ".config/autostart/sencium-wallpaper.desktop"
    ".local/share/applications/sencium-rgb-magma.desktop"
    ".local/share/applications/sencium-rgb-off.desktop"
)

# Themes: repo directory -> target under ~/.local/share
THEME_ASSETS=(
    "themes/aurorae/MoeDark|.local/share/aurorae/themes/MoeDark"
    "themes/look-and-feel/quarkssplashdarkerp6|.local/share/plasma/look-and-feel/quarkssplashdarkerp6"
    "themes/cursors/volantes_light_cursors|.icons/volantes_light_cursors"
)

# Widget sources: "<repo-directory>|<glob of the plasmoid folders>"
WIDGET_SOURCES=(
    "widgets/nothing-kde-widgets|packages/*"
    "widgets/plasmusic-toolbar|src"
    "widgets/poor-nothing-kde-widgets|widgets/*"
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
current_activity() {
    local raw
    raw="$(gdbus call --session --dest org.kde.ActivityManager \
             --object-path /ActivityManager/Activities \
             --method org.kde.ActivityManager.Activities.CurrentActivity 2>/dev/null)" || raw=""
    raw="${raw#\(\'}"; raw="${raw%\',\)}"
    # Without a running session: first activity from the config.
    [[ -n "$raw" ]] || raw="$(sed -n '/^\[activities\]/,/^\[/{s/^\([0-9a-f-]\{36\}\)=.*/\1/p}' \
                                  "$HOME/.config/kactivitymanagerdrc" 2>/dev/null | head -1)"
    printf '%s' "$raw"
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
    local repo_file="$1" target="$2" tmp activity
    if is_templated "$target"; then
        activity="$(current_activity)"
        tmp="$(substitute "$repo_file" "__SENCIUM_DIR__" "$SENCIUM_DIR"; printf x)"; tmp="${tmp%x}"
        [[ -n "$activity" ]] && tmp="${tmp//__SENCIUM_ACTIVITY__/$activity}"
        printf '%s' "$tmp"
    else
        cat "$repo_file"
    fi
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

    local -a missing=()
    local p
    for p in "${wanted[@]}"; do
        pacman -Qq "$p" &>/dev/null || missing+=("$p")
    done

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
# Step 1b — Force the Bitwarden extension in Helium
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
# Chromium major version, so the extension's minimum_chrome_version fits —
# after a major Helium update the next run rewrites the policy accordingly.
BW_EXT_ID="nngceckbapebfimnlniiiahkandclblb"
BW_EXT_UPDATE_URL="https://clients2.google.com/service/update2/crx"
BW_POLICY="/etc/chromium/policies/managed/sencium-bitwarden.json"

bw_policy_json() {
    local major
    major="$(helium-browser --version 2>/dev/null | sed -n 's/.*Chromium \([0-9]\+\)\..*/\1/p')"
    printf '{"ExtensionInstallForcelist": ["%s;%s?prodversion=%s.0"]}' \
        "$BW_EXT_ID" "$BW_EXT_UPDATE_URL" "${major:-156}"
}

install_helium_bitwarden_extension() {
    step "Bitwarden extension (Helium)"

    if ! command -v helium-browser &>/dev/null; then
        skip "Helium not installed"
        return
    fi

    local want; want="$(bw_policy_json)"
    if [[ "$(cat "$BW_POLICY" 2>/dev/null)" == "$want" ]]; then
        skip "$BW_POLICY set"
    elif (( DRY_RUN )); then
        info "dry-run: $BW_POLICY would force the Bitwarden extension"
    elif sudo mkdir -p "$(dirname "$BW_POLICY")" && printf '%s\n' "$want" | sudo tee "$BW_POLICY" >/dev/null; then
        ok "$BW_POLICY"; note "Bitwarden extension forced for Helium"
        info "takes effect the next time Helium starts"
    else
        err "$BW_POLICY could not be written"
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
                    ok "$id updated"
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

    local entry src dst target tmp
    for entry in "${COPIES[@]}"; do
        src="$SENCIUM_DIR/${entry%%|*}"; target="${entry##*|}"; dst="$HOME/$target"
        [[ -f "$src" ]] || { warn "${entry%%|*} missing from the repo"; continue; }

        tmp="$(mktemp)"
        rendered "$src" "$target" > "$tmp"
        if grep -q __SENCIUM_ACTIVITY__ "$tmp"; then
            warn "$target skipped — no Plasma activity found, run again from the desktop"
            rm -f "$tmp"; continue
        fi

        if cmp -s "$tmp" "$dst"; then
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
        if [[ -f "$dst" ]]; then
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
                helium-browser.png)
                    # Plasma would keep drawing the old one from its icon cache.
                    rm -f "$HOME/.cache/icon-cache.kcache"
                    NEEDS_PLASMA_RESTART=1 ;;
                kglobalshortcutsrc)
                    # kglobalaccel keeps shortcuts in memory the way plasmashell
                    # keeps panels — without a restart e.g. Meta+V (clipboard
                    # history) stays on the old state. try-restart is a no-op
                    # if the service isn't running.
                    systemctl --user try-restart plasma-kglobalaccel.service &>/dev/null
                    NEEDS_RELOGIN=1 ;;
            esac
        else
            err "$target failed"
        fi
        rm -f "$tmp"
    done
}

# ======================================================================
# Step 5b — Login screen (SDDM)
# ======================================================================
# Steps outside $HOME: theme to /usr/share/sddm/themes, selection to
# /etc/sddm.conf.d, and the switch away from plasma-login-manager.
install_sddm_theme() {
    step "Login screen (SDDM)"

    local src="$SENCIUM_DIR/themes/sddm/$SDDM_THEME"
    [[ -d "$src" ]] || { warn "themes/sddm/$SDDM_THEME missing from the repo"; return; }

    if ! command -v sddm &>/dev/null; then
        warn "sddm not installed — login theme skipped"
        return
    fi

    # --- Theme files ---
    # Read without sudo, otherwise even a dry-run would ask for the password.
    local dst="/usr/share/sddm/themes/$SDDM_THEME"
    if diff -rq "$src" "$dst" &>/dev/null; then
        skip "$SDDM_THEME up to date"
    elif (( DRY_RUN )); then
        info "dry-run: $SDDM_THEME → $dst"
    elif sudo rsync -a --delete "$src/" "$dst/"; then
        ok "$SDDM_THEME → $dst"; note "SDDM theme installed: $SDDM_THEME"
    else
        err "copying to $dst failed"
        return
    fi

    # --- Fonts ---
    # SilentSDDM doesn't load "RedHatDisplay" relative to the theme folder but
    # by font family — so it has to be installed system-wide. SDDM runs
    # without a user session and can't reach ~/.local/share/fonts.
    local fdst="/usr/share/fonts/sencium-sddm"
    if diff -rq "$src/fonts" "$fdst" &>/dev/null; then
        skip "font up to date"
    elif (( DRY_RUN )); then
        info "dry-run: font → $fdst"
    elif sudo rsync -a --delete "$src/fonts/" "$fdst/" && sudo fc-cache -f "$fdst" &>/dev/null; then
        ok "font → $fdst"; note "SDDM font installed"
    else
        warn "font install failed — the theme will show a fallback font"
    fi

    # --- Select the theme ---
    # InputMethod/GreeterEnvironment aren't a nice-to-have: without them Qt
    # Virtual Keyboard can't find its style under components/, see
    # SilentSDDM's own install.sh (apply_theme).
    local conf="/etc/sddm.conf.d/10-sencium.conf"
    local want="[Theme]
Current=$SDDM_THEME

[General]
Numlock=on
InputMethod=qtvirtualkeyboard
GreeterEnvironment=QML2_IMPORT_PATH=$dst/components/,QT_IM_MODULE=qtvirtualkeyboard"
    if [[ "$(cat "$conf" 2>/dev/null)" == "$want" ]]; then
        skip "$conf set"
    elif (( DRY_RUN )); then
        info "dry-run: $conf would be set to $SDDM_THEME"
    elif sudo mkdir -p /etc/sddm.conf.d && printf '%s\n' "$want" | sudo tee "$conf" >/dev/null; then
        ok "$conf"; note "SDDM theme activated: $SDDM_THEME"
    else
        err "$conf could not be written"
    fi

    # --- NumLock on the login screen ---
    # Numlock=on above only reaches an X11 greeter. Here the greeter runs on
    # kwin_wayland (cachyos-kde-settings), and KWin takes NumLock from the
    # kcminputrc of whoever runs it — for the greeter that's the sddm user.
    local numrc="/var/lib/sddm/.config/kcminputrc"
    if (( DRY_RUN )); then
        info "dry-run: NumLock on at the login screen"
    elif sudo grep -qx "NumLock=0" "$numrc" 2>/dev/null; then
        skip "NumLock at the login screen already on"
    elif sudo install -d -o sddm -g sddm "$(dirname "$numrc")" \
         && sudo kwriteconfig6 --file "$numrc" --group Keyboard --key NumLock 0 \
         && sudo chown sddm:sddm "$numrc"; then
        ok "NumLock on at the login screen"; note "NumLock on at the login screen"
    else
        warn "NumLock at the login screen could not be set"
    fi

    # --- Switch the display manager ---
    local current_dm=""
    [[ -L /etc/systemd/system/display-manager.service ]] \
        && current_dm="$(basename "$(readlink -f /etc/systemd/system/display-manager.service)")"

    # Without SDDM as login manager the theme would have no effect — so no
    # question asked. The way back is the command printed below.
    if [[ "$current_dm" == "sddm.service" ]]; then
        skip "SDDM is already the login manager"
    elif (( DRY_RUN )); then
        info "dry-run: switch from ${current_dm:-?} to sddm.service"
    else
        sudo systemctl disable plasmalogin.service &>/dev/null
        if sudo systemctl enable sddm.service &>/dev/null; then
            ok "SDDM enabled — takes effect on the next reboot"
            info "way back: sudo systemctl disable sddm && sudo systemctl enable plasmalogin"
            note "Login manager switched to SDDM"
            NEEDS_REBOOT=1
        else
            # Better the old login screen than none at all.
            err "SDDM could not be enabled — restoring plasmalogin"
            sudo systemctl enable plasmalogin.service &>/dev/null
        fi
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

install_rgb() {
    step "RGB (OpenRGB + sencium-rgbd)"

    if ! command -v openrgb &>/dev/null; then
        skip "OpenRGB not installed"; return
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
# Step 5c — Pointer acceleration & scroll direction
# ======================================================================
# The pointer should follow the hand, not the speed: profile "flat" instead
# of "adaptive". The touchpad should also scroll naturally (content follows
# the fingers, like on a phone). KDE has no global switch for this — on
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

apply_pointer_settings() {
    step "Pointer acceleration & scroll direction"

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

    local dev name vendor product touched=0 seen=0
    for dev in "${devs[@]}"; do
        # Keyboards and consumer-control devices are on the pointer list too,
        # but can't accelerate at all.
        [[ "$(kwin_input_prop "$dev" supportsPointerAccelerationProfileFlat)" == true ]] || continue
        name="$(kwin_input_prop "$dev" name)"
        ((seen++))

        # Touchpad only — on a mouse the wheel would otherwise run backwards,
        # nobody here wants that.
        local is_touchpad=0
        [[ "$name" == *[Tt]ouchpad* && "$(kwin_input_prop "$dev" supportsNaturalScroll)" == true ]] && is_touchpad=1

        if (( DRY_RUN )); then
            if [[ "$(kwin_input_prop "$dev" pointerAccelerationProfileFlat)" == true ]]; then
                skip "$name: already without acceleration"
            else
                info "dry-run: $name → no acceleration"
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
        info "The device entries are now in ~/.config/kcminputrc —"
        info "  ./install.sh save pulls them into the repo."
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

    # Which wallpaper plays is deliberately not in the repo (see
    # strip_desktop_state): bin/sencium-wallpaper picks a video from
    # wallpapers/Dynamic/ for every screen, or an image from
    # wallpapers/Static/ if there are no videos. Here and in the autostart
    # --keep only sets something if the desktops have nothing, so only
    # "Shuffle Wallpaper" ever changes what is playing.
    local tool="$SENCIUM_DIR/bin/sencium-wallpaper" out line
    [[ -x "$tool" ]] || { warn "bin/sencium-wallpaper missing from the repo"; return; }
    if ! plasmashell_running; then
        skip "no running Plasma session — happens at the next login (autostart)"
        return
    fi
    if (( DRY_RUN )); then
        "$tool" --keep --dry-run 2>&1 | while IFS= read -r out; do info "dry-run: $out"; done
        return
    fi
    # --wait: plasmashell may still be starting up right after restart_plasma.
    if out="$("$tool" --keep --wait 2>&1)"; then
        while IFS= read -r line; do ok "$line"; done <<< "$out"
    else
        warn "wallpaper not set: $(printf '%s' "$out" | tail -1)"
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
        warn "No agent socket — enable it in Bitwarden under Settings → SSH agent"
        NEEDS_RELOGIN=1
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
HELIUM_BG="wallpapers/Static/cubes-teal-magenta.jpg"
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
    [[ -f "$src" ]] || { warn "$HELIUM_BG missing from the repo"; return; }
    cmp -s "$src" "$HELIUM_PROFILE/background.jpg" || bg_ok=0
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
        warn "Helium is running — profile unchanged. Close Helium, then run ./install.sh again"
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

    # --- Summary ---
    printf '\n%s%s%s\n' "$B" "─── Summary ───────────────────────────────────────" "$R"
    if (( ${#CHANGED[@]} == 0 )); then
        ok "Nothing to do — the system already matched the repo."
    else
        say "Changed (${#CHANGED[@]}):"
        local c
        for c in "${CHANGED[@]}"; do printf '  %s•%s %s\n' "$GRN" "$R" "$c"; done
    fi

    if (( ${#WARNINGS[@]} )); then
        printf '\n%sWarnings (%d):%s\n' "$YLW" "${#WARNINGS[@]}" "$R"
        local w
        for w in "${WARNINGS[@]}"; do printf '  %s!%s %s\n' "$YLW" "$R" "$w"; done
    fi

    if (( NEEDS_RELOGIN )); then
        printf '\n'
        info "Log out and back in once for colour scheme, cursor and window decoration."
    fi
    if (( NEEDS_REBOOT )); then
        printf '\n'
        info "The new login screen only appears after a reboot."
    fi

    printf '\n'
    say "${DIM}Pull local changes back into the repo: ./install.sh save${R}"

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
# Mode: save — system → repo
# ======================================================================
mode_save() {
    banner
    step "Pull the current system state into the repo"

    local entry src dst target tmp f changed=0

    # Read copied configs back (symlinks need nothing — they already point
    # into the repo).
    for entry in "${COPIES[@]}"; do
        dst="$SENCIUM_DIR/${entry%%|*}"; target="${entry##*|}"; src="$HOME/$target"
        if [[ ! -f "$src" ]]; then
            skip "$target doesn't exist on the system"
            continue
        fi
        tmp="$(mktemp)"
        # Way back for templates: absolute repo path -> placeholder.
        if is_templated "$target"; then
            local activity content
            activity="$(current_activity)"
            content="$(substitute "$src" "$SENCIUM_DIR" "__SENCIUM_DIR__"; printf x)"; content="${content%x}"
            [[ -n "$activity" ]] && content="${content//"$activity"/__SENCIUM_ACTIVITY__}"
            if [[ "$target" == .config/plasma-org.kde.plasma.desktop-appletsrc ]]; then
                printf '%s' "$content" | strip_desktop_state > "$tmp"
            else
                printf '%s' "$content" > "$tmp"
            fi
        else
            cp "$src" "$tmp"
        fi
        if cmp -s "$tmp" "$dst"; then
            skip "$target unchanged"
        elif (( DRY_RUN )); then
            info "dry-run: $target would be pulled into the repo"
        else
            mkdir -p "$(dirname "$dst")"
            install -m 644 "$tmp" "$dst" && { ok "$target"; ((changed++)); }
        fi
        rm -f "$tmp"
    done

    # Read themes back
    for entry in "${THEME_ASSETS[@]}"; do
        dst="$SENCIUM_DIR/${entry%%|*}"; src="$HOME/${entry##*|}"
        [[ -d "$src" ]] || continue
        if diff -rq "$src" "$dst" &>/dev/null; then
            skip "$(basename "$dst") unchanged"
        elif (( DRY_RUN )); then
            info "dry-run: $(basename "$dst") would be pulled in"
        else
            rsync -a --delete "$src/" "$dst/" && { ok "$(basename "$dst")"; ((changed++)); }
        fi
    done

    # Colour and Konsole schemes: only maintain the ones the repo already
    # knows — otherwise every store theme you try out lands in the repo unasked.
    local pair
    for pair in "themes/color-schemes/*.colors|.local/share/color-schemes" \
                "themes/konsole/*|.local/share/konsole"; do
        # shellcheck disable=SC2086  # the glob is meant to expand
        for f in "$SENCIUM_DIR"/${pair%%|*}; do
            [[ -f "$f" ]] || continue
            src="$HOME/${pair##*|}/$(basename "$f")"
            [[ -f "$src" ]] || continue
            cmp -s "$src" "$f" && continue
            (( DRY_RUN )) && { info "dry-run: $(basename "$f")"; continue; }
            cp -f "$src" "$f" && { ok "$(basename "$f")"; ((changed++)); }
        done
    done

    # Helium background: lives in the profile, not in a config file.
    src="$HELIUM_PROFILE/background.jpg"; dst="$SENCIUM_DIR/$HELIUM_BG"
    if [[ -f "$src" ]] && ! cmp -s "$src" "$dst"; then
        if (( DRY_RUN )); then
            info "dry-run: Helium background would be pulled in"
        else
            cp -f "$src" "$dst" && { ok "Helium background"; ((changed++)); }
        fi
    fi

    printf '\n'
    if (( changed )); then
        ok "$changed file(s) pulled into the repo."
        info "Now review and commit: git -C $SENCIUM_DIR status"
    else
        ok "The repo already matched the system."
    fi
    printf '\n'
    say "${DIM}Note: linked configs (alacritty, micro, fastfetch, fish, zed)"
    say "live in the repo anyway and need no save.${R}"
}

# ======================================================================
# Mode: status
# ======================================================================
mode_status() {
    banner
    DRY_RUN=1

    step "Packages"
    local -a wanted=("${PKGS_CORE[@]}" "${PKGS_THEME[@]}" "${PKGS_APPS[@]}")
    local p entry src dst target tmp dir glob pkg id want
    local -a missing=()
    for p in "${wanted[@]}"; do pacman -Qq "$p" &>/dev/null || missing+=("$p"); done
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
        local dev name found=0
        for dev in "${devs[@]}"; do
            [[ "$(kwin_input_prop "$dev" supportsPointerAccelerationProfileFlat)" == true ]] || continue
            found=1
            name="$(kwin_input_prop "$dev" name)"
            if [[ "$(kwin_input_prop "$dev" pointerAccelerationProfileFlat)" == true ]]; then
                ok "$name"
            else
                warn "$name: acceleration still on"
            fi
        done
        (( found )) || skip "no pointer device that supports acceleration"
    fi

    step "Login screen (SDDM)"
    if ! command -v sddm &>/dev/null; then
        warn "sddm not installed"
    else
        diff -rq "$SENCIUM_DIR/themes/sddm/$SDDM_THEME" "/usr/share/sddm/themes/$SDDM_THEME" &>/dev/null \
            && ok "theme $SDDM_THEME installed" || warn "theme $SDDM_THEME missing / differs"
        diff -rq "$SENCIUM_DIR/themes/sddm/$SDDM_THEME/fonts" "/usr/share/fonts/sencium-sddm" &>/dev/null \
            && ok "font installed" || warn "font missing / differs"
        grep -qx "Current=$SDDM_THEME" /etc/sddm.conf.d/*.conf /etc/sddm.conf 2>/dev/null \
            && ok "theme selected" || warn "theme not selected (Current=)"
        grep -qx "Numlock=on" /etc/sddm.conf.d/*.conf /etc/sddm.conf 2>/dev/null \
            && ok "NumLock on" || warn "NumLock not set (Numlock=)"
    fi
    if [[ -L /etc/systemd/system/display-manager.service ]] \
       && [[ "$(basename "$(readlink -f /etc/systemd/system/display-manager.service)")" == "sddm.service" ]]; then
        ok "SDDM is the login manager"
    else
        warn "login manager is not SDDM"
    fi

    step "Bitwarden extension (Helium)"
    if ! command -v helium-browser &>/dev/null; then
        skip "Helium not installed"
    else
        want="$(bw_policy_json)"
        [[ "$(cat "$BW_POLICY" 2>/dev/null)" == "$want" ]] \
            && ok "forced" || warn "policy missing / differs"
    fi

    step "RGB"
    if ! command -v openrgb &>/dev/null; then
        skip "OpenRGB not installed"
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

    step "Helium"
    if ! command -v helium-browser &>/dev/null; then
        skip "Helium not installed"
    elif [[ ! -f "$HELIUM_PROFILE/Preferences" ]]; then
        warn "no Helium profile yet"
    else
        helium_prefs_ok && ok "Ctrl+Shift+L → Bitwarden autofill" \
            || warn "Ctrl+Shift+L not bound to Bitwarden autofill"
        cmp -s "$SENCIUM_DIR/$HELIUM_BG" "$HELIUM_PROFILE/background.jpg" \
            && ok "background matches the repo" || warn "background differs"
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
        say "${YLW}${#WARNINGS[@]} difference(s) — ./install.sh brings the system in line,"
        say "./install.sh save pulls the system state into the repo instead.${R}"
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
# Only one real question left: whether to reboot at the end. Everything else
# runs with a sensible default without asking — each of these defaults can
# still be overridden up front with a CLI flag (see usage()).
collect_answers() {
    (( UPDATE_WIDGETS == -1 )) && UPDATE_WIDGETS=0
    if (( UPDATE_WIDGETS == 1 )) && widgets_dirty; then
        warn "widgets/ has uncommitted changes — upstream sync skipped"
        UPDATE_WIDGETS=0
    fi

    if (( SYS_UPDATE == -1 )); then
        (( SKIP_PACKAGES )) && SYS_UPDATE=0 || SYS_UPDATE=1
    fi

    if (( SET_LOGIN_SHELL == -1 )); then
        if (( SKIP_PACKAGES )) || login_shell_is_fish; then
            SET_LOGIN_SHELL=0
        else
            SET_LOGIN_SHELL=1
        fi
    fi

    (( RESTART_PLASMA == -1 )) && RESTART_PLASMA=1

    if (( DO_REBOOT == -1 )); then
        explain "The login screen and a changed login shell only take effect" \
                "after a reboot. A countdown runs before rebooting."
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
    (( SKIP_PACKAGES || SKIP_APPS )) || install_helium_bitwarden_extension
    (( SKIP_PACKAGES || SKIP_APPS )) || set_default_apps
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
        # The only step that needs root — without the package step there's no
        # sudo ticket, so the login screen is left out too.
        (( SKIP_PACKAGES )) || install_sddm_theme
        (( SKIP_PACKAGES || SKIP_APPS )) || install_rgb
        apply_wallpaper
        setup_ssh_agent
        setup_helium_profile
    fi
    finish
}

usage() {
    cat <<EOF
sencium — install / update

  ./install.sh                Installs or updates everything
  ./install.sh save           Pulls the system state back into the repo
  ./install.sh status         Shows differences, changes nothing
  ./install.sh help           This overview

Runs unattended — the only question is whether to reboot at the end. Each
of the defaults that are otherwise set automatically can be overridden up
front with a flag:

  -y, --yes                   Don't ask the reboot question either (default: no)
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

More options:
      --skip-apps             Core + theming only, no applications
      --skip-packages         Skip the package step; then runs entirely
                              without sudo, but also leaves out the login screen
      --skip-configs          Don't deploy configs/themes
      --skip-widgets          Don't install plasmoids
  -n, --dry-run               Only show what would happen

Updating: just 'git pull && ./install.sh'. Every step is idempotent —
packages via --needed, plasmoids via kpackagetool6 -u, configs only when
different. No backups: the repo is the source of truth — './install.sh save'
first if the system holds changes you want to keep.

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
        save)                 MODE="save" ;;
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
        --skip-apps)          SKIP_APPS=1 ;;
        --skip-packages)      SKIP_PACKAGES=1 ;;
        --skip-configs)       SKIP_CONFIGS=1 ;;
        --skip-widgets)       SKIP_WIDGETS=1 ;;
        -n|--dry-run)         DRY_RUN=1 ;;
        *) err "Unknown argument: $1"; say ""; usage; exit 1 ;;
    esac
    shift
done

case "$MODE" in
    save)   mode_save ;;
    status) mode_status ;;
    *)      mode_setup ;;
esac

# Exit code 1 if something went wrong (for `status`: if repo and system
# differ). Plain warnings don't count.
(( ERRORS )) && exit 1
exit 0
