#!/usr/bin/env bash
# 30-widgets-effects.sh — plasmoids + KWin effects
#
# Package names curated from https://github.com/shvedes/awesome-kde

c_title "Widgets & Effects"

# --- Core set (light preset, always installed) -----------------------
try_install_many \
    plasma6-applets-plasmusic-toolbar \
    plasma6-applets-panel-colorizer \
    plasma6-applets-window-title
c_step "Global Menu is part of Plasma — no package needed"

# --- Optional extra widgets ---------------------------------------------
# Selected up front in questions.sh (SENCIUM_EXTRA_WIDGET_PKGS). Installed
# only, not placed — unlike the curated Nothing set below, there's no single
# "right" spot for these (panel? desktop? which corner?), that's taste.
if [[ ${#SENCIUM_EXTRA_WIDGET_PKGS[@]} -gt 0 ]]; then
    try_install_many "${SENCIUM_EXTRA_WIDGET_PKGS[@]}"
fi

# --- KWin effects ---------------------------------------------------------
try_install_many \
    kwin-effect-rounded-corners \
    kwin-effects-geometry-change \
    kwin-effects-kinetic

# Internal plugin IDs verified in each project's source (not the same as the
# package names!): kwin-effect-rounded-corners → kwin4_effect_shapecorners,
# kwin-effects-geometry-change → kwin4_effect_geometry_change,
# kwin-effects-kinetic bundles 4 effects (squash/scale/maximize/fadingpopups).
_effect_ids=(
    kwin4_effect_shapecorners
    kwin4_effect_geometry_change
    kinetic_squash
    kinetic_scale
    kinetic_maximize
    kinetic_fadingpopups
)
_effects_enabled=0
for _eid in "${_effect_ids[@]}"; do
    kwriteconfig6 --file kwinrc --group Plugins --key "${_eid}Enabled" --notify true 2>/dev/null \
        && _effects_enabled=$((_effects_enabled+1))
done
if [[ $_effects_enabled -gt 0 ]] && command -v qdbus6 &>/dev/null; then
    qdbus6 org.kde.KWin /KWin reconfigure &>/dev/null \
        && c_ok "Desktop effects enabled ($_effects_enabled)" \
        || c_manual "Enable effects: System Settings → Workspace Behavior → Desktop Effects"
else
    c_manual "Enable effects: System Settings → Workspace Behavior → Desktop Effects"
fi

# --- Nothing widget sets ----------------------------------------------
# Both repos put their plasmoids in subfolders (packages/ or widgets/), not
# the repo root — install_plasmoids_from_repo() searches generically for
# metadata.json instead of assuming a path. Always installed (no prompt) —
# this is the whole point of running these dotfiles in the first place.
#
# Only a curated subset gets auto-placed on the desktop (everything else
# still gets installed and is available via right-click → Add Widgets) —
# placing all 13 available plasmoids at once made for an overwhelming wall
# of unconfigured widgets. The right-click hint below only shows up if
# placing even the curated set didn't work (e.g. no running Plasma session).
if ! command -v kpackagetool6 &>/dev/null; then
    c_warn "kpackagetool6 missing — Plasma 6 not found, widget sets skipped"
else
    require_cmd jq
    _total_installed=0 _total_placed=0

    _default_widgets="com.jaxparrow07.nothingkdewidgets.weather \
com.jaxparrow07.nothingkdewidgets.date \
com.jaxparrow07.nothingkdewidgets.battery \
com.jaxparrow07.nothingkdewidgets.media \
nothing-ram-widget \
nothing-cpu-widget"

    install_plasmoids_from_repo "https://github.com/jaxparrow07/nothing-kde-widgets.git" "$_default_widgets"
    _total_installed=$((_total_installed + LAST_PLASMOIDS_INSTALLED))
    _total_placed=$((_total_placed + LAST_PLASMOIDS_PLACED))

    install_plasmoids_from_repo "https://github.com/Letaryat/poor-nothing-kde-widgets.git" "$_default_widgets"
    _total_installed=$((_total_installed + LAST_PLASMOIDS_INSTALLED))
    _total_placed=$((_total_placed + LAST_PLASMOIDS_PLACED))

    if [[ $_total_installed -gt 0 && $_total_placed -eq 0 ]]; then
        c_manual "Add widgets: right-click Desktop/Panel → Add Widgets"
    fi
fi
