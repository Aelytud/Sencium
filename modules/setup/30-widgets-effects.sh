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

# --- Extra widgets ------------------------------------------------------
# Just installed, no prompt (they're only *installed*, never auto-placed —
# where they go is taste). Available afterwards via right-click → Add Widgets.
try_install_many \
    plasma6-applets-arch-update-notifier \
    plasma6-wallpapers-blurredwallpaper \
    plasma6-applets-fokus \
    plasma6-kde_controlcentre \
    kde-material-you-colors \
    plasma6-applets-panon \
    plasma6-applets-wallpaper-effects \
    plasma6-applets-weather-widget-3-git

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
# NOT auto-placed on the desktop: an automatic arrangement always looks messy,
# so the widgets are only installed and then arranged by hand (right-click
# Desktop → Add Widgets). Passing no allow-list means "install, don't place".
if ! command -v kpackagetool6 &>/dev/null; then
    c_warn "kpackagetool6 missing — Plasma 6 not found, widget sets skipped"
else
    require_cmd jq
    install_plasmoids_from_repo "https://github.com/jaxparrow07/nothing-kde-widgets.git"
    install_plasmoids_from_repo "https://github.com/Letaryat/poor-nothing-kde-widgets.git"
    c_info "Nothing widgets installed — add & arrange them via right-click Desktop → Add Widgets"
fi
