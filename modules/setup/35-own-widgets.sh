#!/usr/bin/env bash
# 35-own-widgets.sh — eigene Widgets aus widgets/ installieren
#
# Diese Widgets füllen Lücken der beiden Nothing-Packs (Disk, Netzwerk) und
# nutzen bewusst dieselbe Optik: ndot-Font, #1a1a1a-Pill, Punktmatrix.
#
# Die ndot-Schrift gehört Nothing Technology Limited und ist laut Lizenz nur
# für private, nicht-kommerzielle Nutzung freigegeben. Sie wird deshalb NICHT
# in diesem Repo mitgeliefert, sondern zur Installationszeit aus dem
# nothing-kde-widgets-Repo geholt.

c_title "Eigene Widgets"

if ! command -v kpackagetool6 &>/dev/null; then
    c_warn "kpackagetool6 fehlt — eigene Widgets übersprungen"
    return 0
fi

# Für die automatische Desktop-Platzierung unten (Plugin-Id aus metadata.json)
require_cmd jq

shopt -s nullglob
_own=("$SENCIUM_DIR"/widgets/*/)
shopt -u nullglob

if [[ ${#_own[@]} -eq 0 ]]; then
    c_info "Keine eigenen Widgets in widgets/"
    return 0
fi

# --- ndot-Font besorgen -----------------------------------------------------
_fontsrc=""
# 1. Bereits installiertes Nothing-Widget als Quelle nutzen
mkdir -p "$HOME/.local/share/plasma/plasmoids"
_installed_font=$(find "$HOME/.local/share/plasma/plasmoids" \
                       -name 'ndot.ttf' -print -quit 2>/dev/null)
if [[ -n "$_installed_font" ]]; then
    _fontsrc="$_installed_font"
    c_step "ndot.ttf aus bereits installiertem Nothing-Widget übernommen"
else
    # 2. Sonst frisch aus dem Upstream-Repo klonen
    _ftmp=$(mktemp -d)
    if git clone --quiet --depth 1 \
        https://github.com/jaxparrow07/nothing-kde-widgets.git "$_ftmp" 2>/dev/null \
       && [[ -f "$_ftmp/1-common/fonts/ndot.ttf" ]]; then
        _fontsrc="$_ftmp/1-common/fonts/ndot.ttf"
        c_step "ndot.ttf aus nothing-kde-widgets geholt"
    else
        c_warn "ndot.ttf nicht beschaffbar — eigene Widgets nutzen die Systemschrift"
    fi
fi

# --- Installieren -----------------------------------------------------------
_n=0 _placed=0
for _w in "${_own[@]}"; do
    _name=$(basename "${_w%/}")
    [[ -f "$_w/metadata.json" ]] || { c_warn "$_name: metadata.json fehlt"; continue; }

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

        # Aufs Desktop legen (idempotent, siehe lib/ui.sh) statt nur zu
        # installieren — sonst liegt das Widget ungenutzt in plasmoids/ herum.
        if command -v jq &>/dev/null; then
            _plugin_id=$(jq -r '.KPlugin.Id // empty' "$_stage/metadata.json" 2>/dev/null)
            [[ -n "$_plugin_id" ]] && add_desktop_widget "$_plugin_id" && _placed=$((_placed+1))
        fi
    else
        c_warn "$_name: Installation fehlgeschlagen"
    fi
    rm -rf "$_stage"
done

[[ -n "${_ftmp:-}" ]] && rm -rf "$_ftmp"

if [[ $_n -gt 0 ]]; then
    [[ $_placed -gt 0 ]] && c_ok "$_placed Widget(s) auf dem Desktop platziert"
    [[ $_placed -eq 0 ]] && c_manual "Widgets hinzufügen: Rechtsklick Desktop → Widgets → 'Nothing Disk' / 'Nothing Network'"
fi
