#!/usr/bin/env bash
# 35-own-widgets.sh — install the custom widgets from widgets/
#
# These widgets fill gaps in the two Nothing packs (disk, network) and
# deliberately use the same look: ndot font, #1a1a1a pill, dot matrix.
#
# The ndot font belongs to Nothing Technology Limited and is licensed for
# private, non-commercial use only. It is therefore NOT shipped in this
# repo, but fetched from the nothing-kde-widgets repo at install time.

c_title "Custom widgets"

if ! command -v kpackagetool6 &>/dev/null; then
    c_warn "kpackagetool6 missing — custom widgets skipped"
    return 0
fi

# For the automatic desktop placement below (plugin id from metadata.json)
require_cmd jq

shopt -s nullglob
_own=("$SENCIUM_DIR"/widgets/*/)
shopt -u nullglob

if [[ ${#_own[@]} -eq 0 ]]; then
    c_info "No custom widgets in widgets/"
    return 0
fi

# --- Get the ndot font -----------------------------------------------------
_fontsrc=""
# 1. Reuse it from an already-installed Nothing widget
mkdir -p "$HOME/.local/share/plasma/plasmoids"
_installed_font=$(find "$HOME/.local/share/plasma/plasmoids" \
                       -name 'ndot.ttf' -print -quit 2>/dev/null)
if [[ -n "$_installed_font" ]]; then
    _fontsrc="$_installed_font"
    c_step "Reused ndot.ttf from an already-installed Nothing widget"
else
    # 2. Otherwise clone it fresh from the upstream repo
    _ftmp=$(mktemp -d)
    if git clone --quiet --depth 1 \
        https://github.com/jaxparrow07/nothing-kde-widgets.git "$_ftmp" 2>/dev/null \
       && [[ -f "$_ftmp/1-common/fonts/ndot.ttf" ]]; then
        _fontsrc="$_ftmp/1-common/fonts/ndot.ttf"
        c_step "Fetched ndot.ttf from nothing-kde-widgets"
    else
        c_warn "Could not obtain ndot.ttf — custom widgets will use the system font"
    fi
fi

# --- Install ----------------------------------------------------------
_n=0 _placed=0
for _w in "${_own[@]}"; do
    _name=$(basename "${_w%/}")
    [[ -f "$_w/metadata.json" ]] || { c_warn "$_name: metadata.json missing"; continue; }

    _stage=$(mktemp -d)
    cp -rL "$_w/." "$_stage/" 2>/dev/null

    if [[ -n "$_fontsrc" ]]; then
        mkdir -p "$_stage/contents/fonts"
        cp -f "$_fontsrc" "$_stage/contents/fonts/ndot.ttf"
    fi

    if kpackagetool6 --type=Plasma/Applet -i "$_stage" &>/dev/null \
    || kpackagetool6 --type=Plasma/Applet -u "$_stage" &>/dev/null; then
        c_ok "$_name"
        _n=$((_n+1))

        # Place it on the desktop (idempotent, see lib/ui.sh) instead of just
        # installing it — otherwise the widget sits unused in plasmoids/.
        if command -v jq &>/dev/null; then
            _plugin_id=$(jq -r '.KPlugin.Id // empty' "$_stage/metadata.json" 2>/dev/null)
            [[ -n "$_plugin_id" ]] && add_desktop_widget "$_plugin_id" && _placed=$((_placed+1))
        fi
    else
        c_warn "$_name: installation failed"
    fi
    rm -rf "$_stage"
done

[[ -n "${_ftmp:-}" ]] && rm -rf "$_ftmp"

if [[ $_n -gt 0 ]]; then
    [[ $_placed -gt 0 ]] && c_ok "$_placed widget(s) placed on the desktop"
    [[ $_placed -eq 0 ]] && c_manual "Add widgets: right-click Desktop → Add Widgets → 'Nothing Disk' / 'Nothing Network'"
fi
