#!/usr/bin/env bash
# 25-panel-layout.sh — Nothing-style top bar + floating bottom dock
#
# The r/unixporn reference for this theme uses a centered top panel
# (launcher, global menu, clock, system tray) plus a floating icon-only
# dock at the bottom, instead of Plasma's default single bottom taskbar.
# That combination is provided by a KDE Store-only "Nothing" Global Theme
# (GHNS, same limitation class as Bouncing Windows — see README) which we
# can't fetch via pacman/AUR. Its panel structure was reverse-engineered
# from a local copy of that theme package found on this machine
# (~/.local/share/plasma/look-and-feel/Nothing/contents/layouts/
# org.kde.plasma.desktop-layout.js) and is rebuilt here via Plasma
# Scripting instead, without needing the theme itself.
#
# Applying a layout REPLACES all existing panels. This runs unconditionally as
# part of the "ready to go" look — sencium targets fresh installs (where
# there's only the default bottom panel anyway). On a re-run it resets the
# panels to the sencium layout again.
#
# Two steps, deliberately separate: (1) the base structure via
# loadSerializedLayout — reliable; (2) the Panel Colorizer "floating pill"
# styling — best-effort and untested from here, added on top so that if it
# fails, the base structure from step 1 still stands.

c_title "Panel layout"

if ! command -v qdbus6 &>/dev/null || ! pgrep -x plasmashell &>/dev/null; then
    c_info "No running Plasma session found — skipping panel layout"
    return 0
fi

# The top bar places two non-default widgets (PlasMusic Toolbar, Window Title)
# and the styling uses Panel Colorizer — all must exist BEFORE
# loadSerializedLayout runs, otherwise those applets are silently dropped.
# (They're also installed by module 30; installing here too is idempotent.)
try_install_many \
    plasma6-applets-plasmusic-toolbar \
    plasma6-applets-window-title \
    plasma6-applets-panel-colorizer

# --- Step 1: base structure (top bar + floating dock) ----------------------
# NOTE on "height": these are NOT pixels. loadSerializedLayout() interprets a
# panel's height in gridUnit-ish multiples (~28px each here), which is why the
# reference theme — known to render correctly on this machine — uses 1.625 /
# 3.25 rather than ~46. Passing a pixel value like 40 here would produce a
# panel ~1000px tall. These exact values are copied straight from the "Nothing"
# theme's own layout template.
_script=$(cat <<'JS'
var layout = {
    "panels": [
        {
            "alignment": "center",
            "location": "top",
            "height": 1.625,
            "hiding": "normal",
            "applets": [
                { "plugin": "org.kde.plasma.kickoff", "config": { "General": { "icon": "cachyos" } } },
                { "plugin": "org.kde.windowtitle", "config": {} },
                { "plugin": "org.kde.plasma.panelspacer", "config": {} },
                { "plugin": "plasmusic-toolbar", "config": {} },
                { "plugin": "org.kde.plasma.panelspacer", "config": {} },
                { "plugin": "org.kde.plasma.pager", "config": {} },
                { "plugin": "org.kde.plasma.systemtray", "config": {} }
            ]
        },
        {
            "alignment": "center",
            "location": "bottom",
            "height": 3.25,
            "hiding": "windowscover",
            "floating": "true",
            "applets": [
                { "plugin": "org.kde.plasma.icontasks", "config": {} }
            ]
        }
    ],
    "serializationFormatVersion": "1"
};
loadSerializedLayout(layout);
print("ok");
JS
)

_out=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$_script" 2>/dev/null)
if [[ "$_out" != *"ok"* ]]; then
    c_manual "Build the panel layout manually: top bar with launcher, window title, PlasMusic (center), pager, system tray + a floating bottom dock with just the task manager"
    return 0
fi
c_ok "Panel layout applied (top bar + floating dock)"

# --- Step 2: Panel Colorizer "floating pill" styling (best-effort) ---------
# Applies the "Rounded Widgets Floating" preset (shipped in config/) to a
# Panel Colorizer widget added to the top bar. This is the fiddly part that
# can't be verified from here — if the pills don't show up, it's a one-click
# fix (see the manual note). The base panels above are already in place either
# way.
_preset="$SENCIUM_DIR/config/panel-colorizer/rounded-widgets-floating.json"
if [[ ! -f "$_preset" ]] || ! command -v python3 &>/dev/null; then
    c_step "Panel Colorizer preset unavailable — skipping pill styling"
    return 0
fi

# Make sure the widget exists before the layout tries to add it
try_install plasma6-applets-panel-colorizer || {
    c_manual "Install Panel Colorizer and apply its 'Rounded Widgets Floating' preset for the floating-pill look"
    return 0
}

# Generate the add-widget + write-config script with Python so the ~9 KB of
# preset JSON is embedded as a correctly-escaped JS string literal. The config
# key 'globalSettings' expects the preset's INNER object stringified (verified
# against the widget's own import code).
_cscript=$(python3 - "$_preset" <<'PY'
import json, sys
d = json.load(open(sys.argv[1]))
gs = json.dumps(d["globalSettings"])       # inner object, stringified
lit = json.dumps(gs)                        # → a JS string literal of that
print('''var t=null;var ps=panels();
for(var i=0;i<ps.length;i++){if(ps[i].location=="top"){t=ps[i];break;}}
if(t){var w=t.addWidget("luisbocanegra.panel.colorizer");
w.currentConfigGroup=["General"];
w.writeConfig("isEnabled",true);
w.writeConfig("globalSettings",%s);
print("ok");}else{print("no-top");}''' % lit)
PY
)

_cout=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$_cscript" 2>/dev/null)
if [[ "$_cout" == *"ok"* ]]; then
    c_ok "Panel Colorizer 'Rounded Widgets Floating' applied (verify on screen — untested from installer)"
else
    c_manual "For the floating-pill look: add the Panel Colorizer widget to the top bar → Presets → 'Rounded Widgets Floating'"
fi
