#!/usr/bin/env bash
# 30-widgets-effects.sh — Plasmoids + KWin-Effekte
#
# Paketnamen kuratiert aus https://github.com/shvedes/awesome-kde

c_title "Widgets & Effekte"

# --- Kern-Set (leichtes Preset, immer installiert) ------------------------
try_install_many \
    plasma6-applets-plasmusic-toolbar \
    plasma6-applets-panel-colorizer \
    plasma6-applets-window-title
c_step "Global Menu ist Teil von Plasma — kein Paket nötig"

# --- Optionale Zusatz-Widgets ---------------------------------------------
declare -A CAT_WIDGETS=(
    ["Arch Update Notifier"]="plasma6-applets-arch-update-notifier"
    ["Blurred Wallpaper"]="plasma6-wallpapers-blurredwallpaper"
    ["Fokus (Pomodoro)"]="plasma6-applets-fokus"
    ["KDE Control Centre"]="plasma6-kde_controlcentre"
    ["Material You Colors"]="kde-material-you-colors"
    ["Panon (Audio-Visualizer)"]="plasma6-applets-panon"
    ["Wallpaper Effects"]="plasma6-applets-wallpaper-effects"
    ["Weather Widget"]="plasma6-applets-weather-widget-3-git"
)

_wnames=()
while IFS= read -r _n; do _wnames+=("$_n"); done < <(printf '%s\n' "${!CAT_WIDGETS[@]}" | sort)

_picked=$(choose_many "Zusätzliche Widgets (leer = nur Kern-Set)" "${_wnames[@]}")
_extra=()
while IFS= read -r _n; do
    [[ -z "$_n" ]] && continue
    # ${..:-} schützt vor unbekannten Keys: unter `set -u` würde ein
    # unerwarteter Rückgabewert von gum sonst das ganze Modul abbrechen.
    _pkg="${CAT_WIDGETS[$_n]:-}"
    [[ -z "$_pkg" ]] && { c_warn "Unbekannte Auswahl übersprungen: $_n"; continue; }
    _extra+=("$_pkg")
done <<< "$_picked"
[[ ${#_extra[@]} -gt 0 ]] && try_install_many "${_extra[@]}"

# --- KWin-Effekte ---------------------------------------------------------
try_install_many \
    kwin-effect-rounded-corners \
    kwin-effects-geometry-change \
    kwin-effects-kinetic

c_manual "Effekte aktivieren: System Settings → Workspace Behavior → Desktop Effects"
c_warn "Bouncing Windows gibt es nur über den KDE Store (GHNS), nicht im AUR: Desktop Effects → 'Get New Effects…' → Store-ID 2350409. 'Kinetic' ist die installierte Alternative."

# --- Nothing-Widget-Sets --------------------------------------------------
# Beide Repos legen ihre Plasmoids in Unterordner (packages/ bzw. widgets/),
# nicht ins Repo-Root — install_plasmoids_from_repo() sucht deshalb generisch
# nach metadata.json statt einen Pfad anzunehmen.
if confirm "Nothing-Widget-Sets installieren (Uhr, Kalender, Notizen, CPU/RAM, Audio)?"; then
    if ! command -v kpackagetool6 &>/dev/null; then
        c_warn "kpackagetool6 fehlt — Plasma 6 nicht gefunden, Widget-Sets übersprungen"
    else
        require_cmd jq
        install_plasmoids_from_repo "https://github.com/jaxparrow07/nothing-kde-widgets.git"
        install_plasmoids_from_repo "https://github.com/Letaryat/poor-nothing-kde-widgets.git"
        c_manual "Widgets hinzufügen: Rechtsklick Desktop/Panel → Widgets hinzufügen"
    fi
fi
