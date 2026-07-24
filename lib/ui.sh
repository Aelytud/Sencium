#!/usr/bin/env bash
# sencium/lib/ui.sh — shared helpers: UI, logging, package installation
#
# IMPORTANT: every module is *sourced* by install.sh. That means a module
# must never call `exit` (it would kill the whole installer) — use `return`
# instead. See module_abort() below.

# --- Colors -----------------------------------------------------------
if [[ -t 1 ]]; then
    readonly C_RED=$'\033[38;5;167m'
    readonly C_GRN=$'\033[38;5;108m'
    readonly C_YLW=$'\033[38;5;179m'
    readonly C_WHT=$'\033[38;5;255m'
    readonly C_GRY=$'\033[38;5;244m'
    readonly C_DIM=$'\033[38;5;238m'
    readonly C_OFF=$'\033[0m'
else
    readonly C_RED='' C_GRN='' C_YLW='' C_WHT='' C_GRY='' C_DIM='' C_OFF=''
fi

# --- Logging ------------------------------------------------------------
# Tracks warnings and open manual-followup steps so a summary can be
# printed at the end of the run.
SENCIUM_WARNINGS=()
SENCIUM_MANUAL=()

c_ok()   { printf '  %s✓%s %s\n' "$C_GRN" "$C_OFF" "$*"; }
c_info() { printf '  %s→%s %s\n' "$C_GRY" "$C_OFF" "$*"; }
c_step() { printf '  %s·%s %s\n' "$C_DIM" "$C_OFF" "$*"; }
c_err()  { printf '  %s✗%s %s\n' "$C_RED" "$C_OFF" "$*" >&2; }

c_warn() {
    printf '  %s!%s %s\n' "$C_YLW" "$C_OFF" "$*" >&2
    SENCIUM_WARNINGS+=("$*")
}

# Like c_warn, but not added to the summary — for notes shown right before a
# confirmation prompt that shouldn't count as an open item afterwards.
c_note() { printf '  %s!%s %s\n' "$C_YLW" "$C_OFF" "$*" >&2; }

# Like c_info, but for steps that genuinely still need to be done by hand
# (not an error, a pure GUI-only step — e.g. "System Settings → Colors").
# Also collected into the end-of-run summary so it doesn't get lost in the
# scrollback of a long setup run.
c_manual() {
    printf '  %s→%s %s\n' "$C_GRY" "$C_OFF" "$*"
    SENCIUM_MANUAL+=("$*")
}

c_title() {
    printf '\n  %s%s%s\n' "$C_WHT" "$*" "$C_OFF"
    printf '  %s%s%s\n' "$C_DIM" "$(printf '─%.0s' $(seq 1 ${#1}))" "$C_OFF"
}

# Aborts a single module without killing the whole installer.
module_abort() {
    c_warn "Module aborted: $*"
    return 1
}

# --- gum ------------------------------------------------------------------
ensure_gum() {
    command -v gum &>/dev/null && return 0
    c_info "gum is needed for the selection dialogs, installing..."
    if command -v pacman &>/dev/null; then
        sudo pacman -S --needed --noconfirm gum && return 0
    fi
    c_err "Could not install gum — https://github.com/charmbracelet/gum"
    return 1
}

confirm() { gum confirm "$1"; }

choose_one() {
    local prompt="$1"; shift
    gum choose --header "$prompt" "$@"
}

# Returns the selection, one per line. Cancel (Esc) => empty output, no error.
# --height keeps even the big app list (10-apps.sh) usable without a tiny
# scroll window; shorter lists just leave some space unused.
choose_many() {
    local prompt="$1"; shift
    gum choose --no-limit --height 20 --header "$prompt" "$@" || true
}

# --- Package installation --------------------------------------------------
# Checks the package actually exists before installing — a typo or a renamed
# AUR package then only produces a warning instead of aborting the whole run.
try_install() {
    local pkg="$1"
    if pacman -Qi "$pkg" &>/dev/null; then
        c_step "$pkg already installed"
        return 0
    fi
    if ! paru -Si "$pkg" &>/dev/null; then
        c_warn "Package '$pkg' not found in repos/AUR — skipped"
        return 1
    fi
    if paru -S --needed --noconfirm "$pkg"; then
        c_ok "$pkg installed"
        return 0
    fi
    c_warn "$pkg: installation failed"
    return 1
}

# Several packages in one go, filtering out non-existent ones first.
try_install_many() {
    local -a valid=()
    local pkg
    for pkg in "$@"; do
        if pacman -Qi "$pkg" &>/dev/null; then
            c_step "$pkg already installed"
        elif paru -Si "$pkg" &>/dev/null; then
            valid+=("$pkg")
        else
            c_warn "Package '$pkg' not found — skipped"
        fi
    done
    [[ ${#valid[@]} -eq 0 ]] && return 0
    if paru -S --needed --noconfirm "${valid[@]}"; then
        c_ok "installed: ${valid[*]}"
    else
        c_warn "Batch install partially failed — check individually: ${valid[*]}"
    fi
}

require_cmd() {
    local cmd="$1" pkg="${2:-$1}"
    command -v "$cmd" &>/dev/null && return 0
    c_info "$cmd missing, installing $pkg..."
    sudo pacman -S --needed --noconfirm "$pkg" &>/dev/null || {
        c_warn "Could not install $pkg"
        return 1
    }
}

# --- Fetch a KDE Store item by OCS content id (no GHNS) --------------------
# Several themed bits (Aurorae window decoration, splash screen) are only on
# the KDE Store, whose in-app "Get New Stuff" (GHNS) can't be scripted. But
# the underlying files are plain downloads: query the OCS API for a fresh
# (signed, time-limited) link, download the tarball, and install the package
# it contains as dest_parent/final_name.
#
# The forced rename matters because store tarballs come in different shapes —
# a clean "<Theme>/" folder, or a GitHub archive with a "-main" suffix — so we
# locate the folder that actually holds metadata.* and move THAT to the exact
# name KDE expects (the theme/plugin id). Returns non-zero on any failure so
# the caller can fall back to a manual note.
fetch_kde_store_tarball() {
    local content_id="$1" dest_parent="$2" final_name="$3"
    require_cmd curl || return 1
    require_cmd tar || return 1

    local link
    link=$(curl -fsSL --connect-timeout 15 \
        "https://api.kde-look.org/ocs/v1/content/data/${content_id}" 2>/dev/null \
        | grep -oP '<downloadlink1>\K[^<]+' | head -1)
    link="${link//&amp;/&}"   # OCS XML-escapes ampersands in some links
    [[ -z "$link" ]] && return 1

    local tmp; tmp=$(mktemp -d)
    if ! curl -fsSL --connect-timeout 20 -o "$tmp/dl" "$link" 2>/dev/null; then
        rm -rf "$tmp"; return 1
    fi
    # tar auto-detects gz/xz/zst
    mkdir -p "$tmp/ex"
    if ! tar -xf "$tmp/dl" -C "$tmp/ex" 2>/dev/null; then
        rm -rf "$tmp"; return 1
    fi

    # Find the actual package dir (the one holding metadata.*), else the single
    # top-level folder.
    local pkgdir
    pkgdir=$(find "$tmp/ex" -maxdepth 2 -name 'metadata.*' -printf '%h\n' 2>/dev/null | head -1)
    [[ -z "$pkgdir" ]] && pkgdir=$(find "$tmp/ex" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | head -1)
    [[ -z "$pkgdir" ]] && { rm -rf "$tmp"; return 1; }

    mkdir -p "$dest_parent"
    rm -rf "${dest_parent:?}/$final_name"
    if mv "$pkgdir" "$dest_parent/$final_name" 2>/dev/null; then
        rm -rf "$tmp"; return 0
    fi
    rm -rf "$tmp"; return 1
}

# --- Place a widget on the desktop (Plasma Scripting API) -----------------
# An installed plasmoid otherwise just sits unused in
# ~/.local/share/plasma/plasmoids — this actually places it on the desktop,
# idempotently (won't add it twice if the script runs again). Returns 1 if no
# Plasma session is reachable or adding it fails — the caller should then
# fall back to the manual route (right-click → Add Widgets).
add_desktop_widget() {
    local plugin_id="$1"
    command -v qdbus6 &>/dev/null || return 1
    pgrep -x plasmashell &>/dev/null || return 1

    local script out
    script=$(cat <<JS
var ds = desktops();
if (ds.length > 0) {
    var d = ds[0];
    var already = false;
    var ws = d.widgets();
    for (var i = 0; i < ws.length; i++) {
        if (ws[i].type == "$plugin_id") { already = true; break; }
    }
    if (!already) { d.addWidget("$plugin_id"); }
    print("ok");
} else {
    print("no-desktop");
}
JS
)
    out=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$script" 2>/dev/null)
    [[ "$out" == *"ok"* ]]
}

# --- Plasmoid installation from a git repo ---------------------------------
# The Nothing widget repos have different layouts:
#   jaxparrow07/nothing-kde-widgets   → packages/<widget>/metadata.json
#   Letaryat/poor-nothing-kde-widgets → widgets/<widget>/metadata.json
# So: search generically for metadata.json instead of assuming a path.
#
# $2 (optional): space-separated allow-list of plugin IDs to actually place
# on the desktop. Everything found still gets INSTALLED either way — the
# allow-list only limits which ones are auto-placed. Omit it (empty) to place
# NOTHING (install only) — the default, since an automatic desktop
# arrangement always looks messy and is better done by hand.
install_plasmoids_from_repo() {
    local repo="$1" allow="${2:-}"
    local name; name=$(basename "$repo" .git)
    local tmp; tmp=$(mktemp -d)
    local installed=0 failed=0 placed=0

    if ! git clone --quiet --depth 1 "$repo" "$tmp" 2>/dev/null; then
        c_warn "$name: repo not reachable ($repo)"
        rm -rf "$tmp"
        return 1
    fi

    local meta widget_dir deref plugin_id
    while IFS= read -r meta; do
        widget_dir="$(dirname "$meta")"
        # Skip the repo root itself (not a plasmoid)
        [[ "$widget_dir" == "$tmp" ]] && continue

        # IMPORTANT: nothing-kde-widgets links fonts and NothingColors.qml
        # via *relative symlinks* to ../../../1-common/. Those targets live
        # outside the package folder — if kpackagetool6 copied the links
        # as-is, fonts and colors would be dead after installation. So:
        # dereference into a temp dir first (the repo's own package.sh does
        # the same thing with `tar -h`).
        deref=$(mktemp -d)
        cp -rL "$widget_dir/." "$deref/" 2>/dev/null

        if kpackagetool6 --type=Plasma/Applet -i "$deref" &>/dev/null \
        || kpackagetool6 --type=Plasma/Applet -u "$deref" &>/dev/null; then
            c_step "  $(basename "$widget_dir")"
            installed=$((installed+1))

            # Place only if a non-empty allow-list names this plugin; empty
            # allow-list = install only, no placement.
            if command -v jq &>/dev/null && [[ -n "$allow" ]]; then
                plugin_id=$(jq -r '.KPlugin.Id // empty' "$deref/metadata.json" 2>/dev/null)
                if [[ -n "$plugin_id" ]] && [[ " $allow " == *" $plugin_id "* ]]; then
                    add_desktop_widget "$plugin_id" && placed=$((placed+1))
                fi
            fi
        else
            failed=$((failed+1))
        fi
        rm -rf "$deref"
    done < <(find "$tmp" -name metadata.json -not -path '*/.git/*' 2>/dev/null)

    rm -rf "$tmp"

    # For callers that need to decide whether a manual fallback note is still
    # needed (e.g. because no Plasma session was running) — see add_desktop_widget().
    LAST_PLASMOIDS_INSTALLED=$installed
    LAST_PLASMOIDS_PLACED=$placed

    if [[ $installed -gt 0 ]]; then
        c_ok "$name: $installed widget(s) installed$([[ $failed -gt 0 ]] && echo ", $failed failed")"
        [[ $placed -gt 0 ]] && c_ok "$name: $placed widget(s) placed on the desktop"
    else
        c_warn "$name: no widget installed (kpackagetool6 present? Plasma 6?)"
        return 1
    fi
}

# --- Summary ----------------------------------------------------------
# Two separate lists: real warnings (something went wrong) and pure
# GUI-only manual steps (nothing broken, just not active without clicking).
# Both would otherwise get lost somewhere in the scrollback of a long run.
print_summary() {
    printf '\n'

    # The same message can come from several modules — once is enough
    local -a uniq_warn=() uniq_manual=()
    local w seen u
    for w in "${SENCIUM_WARNINGS[@]}"; do
        seen=0
        for u in "${uniq_warn[@]:-}"; do [[ "$u" == "$w" ]] && { seen=1; break; }; done
        [[ $seen -eq 0 ]] && uniq_warn+=("$w")
    done
    for w in "${SENCIUM_MANUAL[@]}"; do
        seen=0
        for u in "${uniq_manual[@]:-}"; do [[ "$u" == "$w" ]] && { seen=1; break; }; done
        [[ $seen -eq 0 ]] && uniq_manual+=("$w")
    done

    if [[ ${#uniq_warn[@]} -eq 0 && ${#uniq_manual[@]} -eq 0 ]]; then
        printf '  %s✓ Everything ran through, nothing outstanding.%s\n\n' "$C_GRN" "$C_OFF"
        return 0
    fi

    if [[ ${#uniq_warn[@]} -gt 0 ]]; then
        printf '  %s%d item(s) need attention (errors/warnings):%s\n' "$C_YLW" "${#uniq_warn[@]}" "$C_OFF"
        for w in "${uniq_warn[@]}"; do
            printf '  %s·%s %s\n' "$C_DIM" "$C_OFF" "$w"
        done
        printf '\n'
    fi

    if [[ ${#uniq_manual[@]} -gt 0 ]]; then
        printf '  %s%d step(s) still need to be done by hand (GUI, not an error):%s\n' "$C_GRY" "${#uniq_manual[@]}" "$C_OFF"
        for w in "${uniq_manual[@]}"; do
            printf '  %s·%s %s\n' "$C_DIM" "$C_OFF" "$w"
        done
        printf '\n'
    fi
}
