#!/usr/bin/env bash
# 20-kde-theme.sh — cursor, font, icons, color scheme

c_title "Theme"

try_install_many quintom-cursor-theme-git ttf-hack

# --- Icons: Yet Another Monochrome Icon Set --------------------------------
# Monochrome set (named in the NothingOS reference). Not in the AUR → git.
#
# IMPORTANT: the repo puts its index.theme directly at the repo ROOT (not in
# a subfolder) — a naive `cp -rf "$(dirname index.theme)" ...` would copy the
# entire clone (including .git) under a random mktemp name into
# ~/.local/share/icons, instead of a cleanly named theme. So: derive the
# target name from index.theme's Name= and exclude .git.
mkdir -p "$HOME/.local/share/icons"
_icon_theme_name=""
if find "$HOME/.local/share/icons" -maxdepth 2 -iname 'index.theme' -path '*onochrome*' \
        -print -quit 2>/dev/null | grep -q .; then
    c_step "Monochrome icon theme already present"
    _icon_theme_name=$(find "$HOME/.local/share/icons" -maxdepth 2 -iname 'index.theme' -path '*onochrome*' -print -quit 2>/dev/null)
    _icon_theme_name=$(basename "$(dirname "$_icon_theme_name")")
else
    c_info "Fetching Yet Another Monochrome Icon Set..."
    _tmp=$(mktemp -d)
    if git clone --quiet --depth 1 \
        https://bitbucket.org/dirn-typo/yet-another-monochrome-icon-set.git "$_tmp" 2>/dev/null; then
        _n=0
        while IFS= read -r _idx; do
            _themedir="$(dirname "$_idx")"
            _name=$(grep -m1 '^Name=' "$_idx" | cut -d= -f2-)
            _name="${_name:-yet-another-monochrome-icon-set}"
            _dest="$HOME/.local/share/icons/$_name"
            mkdir -p "$_dest"
            # Don't copy .git along if index.theme sits at the repo root
            find "$_themedir" -maxdepth 1 -mindepth 1 -not -name '.git' -exec cp -rf {} "$_dest/" \;
            _icon_theme_name="$_name"
            _n=$((_n+1))
        done < <(find "$_tmp" -maxdepth 3 -name index.theme -not -path '*/.git/*')

        if [[ $_n -gt 0 ]]; then
            command -v gtk-update-icon-cache &>/dev/null \
                && gtk-update-icon-cache -f -q "$HOME/.local/share/icons" 2>/dev/null
            c_ok "$_n icon theme(s) installed to ~/.local/share/icons"
        else
            c_warn "Icon repo contained no index.theme — structure changed? Source: https://www.opendesktop.org/p/2303161/"
        fi
    else
        c_warn "Icon repo not reachable — manual: https://www.opendesktop.org/p/2303161/"
    fi
    rm -rf "$_tmp"
fi

if [[ -n "$_icon_theme_name" ]]; then
    if kwriteconfig6 --file kdeglobals --group Icons --key Theme --notify "$_icon_theme_name" 2>/dev/null; then
        c_ok "Icon theme '$_icon_theme_name' set (fully applies after re-login)"
    else
        c_manual "Activate icon theme: System Settings → Icons → $_icon_theme_name"
    fi
fi

# --- Color scheme -----------------------------------------------------
# "NothingApprox": black/white/grey with a red accent. Deliberately an
# approximation — no official Nothing OS hex value is publicly documented,
# the red tone (#D1402A) is visually derived.
_scheme_dir="$HOME/.local/share/color-schemes"
_scheme_file="$_scheme_dir/NothingApprox.colors"
mkdir -p "$_scheme_dir"

# Always (re)write the sencium scheme — no prompt, so the run stays unattended.
# It's the whole point of this module and it's version-controlled, so applying
# it is the expected behaviour. Any earlier version is kept as a .bak in case
# manual tweaks need recovering.
[[ -f "$_scheme_file" ]] && cp -f "$_scheme_file" "${_scheme_file}.bak"
cat > "$_scheme_file" <<'EOF'
[ColorEffects:Disabled]
Color=56,56,56
ColorAmount=0
ColorEffect=0
ContrastAmount=0.65
ContrastEffect=1
IntensityAmount=0.1
IntensityEffect=2

[ColorEffects:Inactive]
ChangeSelectionColor=true
Color=112,111,110
ColorAmount=0.025
ColorEffect=2
ContrastAmount=0.1
ContrastEffect=2
Enable=false
IntensityAmount=0
IntensityEffect=0

[Colors:Button]
BackgroundAlternate=20,20,20
BackgroundNormal=10,10,10
DecorationFocus=140,140,140
DecorationHover=140,140,140
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=180,180,180
ForegroundNegative=218,68,68
ForegroundNeutral=201,150,58
ForegroundNormal=255,255,255
ForegroundPositive=68,170,68
ForegroundVisited=150,110,180

[Colors:Complementary]
BackgroundAlternate=20,20,20
BackgroundNormal=10,10,10
DecorationFocus=140,140,140
DecorationHover=140,140,140
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=180,180,180
ForegroundNegative=218,68,68
ForegroundNeutral=201,150,58
ForegroundNormal=255,255,255
ForegroundPositive=68,170,68
ForegroundVisited=150,110,180

[Colors:Header]
BackgroundAlternate=20,20,20
BackgroundNormal=10,10,10
DecorationFocus=140,140,140
DecorationHover=140,140,140
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=180,180,180
ForegroundNegative=218,68,68
ForegroundNeutral=201,150,58
ForegroundNormal=255,255,255
ForegroundPositive=68,170,68
ForegroundVisited=150,110,180

[Colors:Selection]
BackgroundAlternate=64,64,64
BackgroundNormal=64,64,64
DecorationFocus=140,140,140
DecorationHover=140,140,140
ForegroundActive=255,255,255
ForegroundInactive=255,255,255
ForegroundLink=255,255,255
ForegroundNegative=255,220,220
ForegroundNeutral=255,240,220
ForegroundNormal=255,255,255
ForegroundPositive=220,255,220
ForegroundVisited=255,255,255

[Colors:Tooltip]
BackgroundAlternate=20,20,20
BackgroundNormal=5,5,5
DecorationFocus=140,140,140
DecorationHover=140,140,140
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=180,180,180
ForegroundNegative=218,68,68
ForegroundNeutral=201,150,58
ForegroundNormal=255,255,255
ForegroundPositive=68,170,68
ForegroundVisited=150,110,180

[Colors:View]
BackgroundAlternate=15,15,15
BackgroundNormal=0,0,0
DecorationFocus=140,140,140
DecorationHover=140,140,140
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=180,180,180
ForegroundNegative=218,68,68
ForegroundNeutral=201,150,58
ForegroundNormal=255,255,255
ForegroundPositive=68,170,68
ForegroundVisited=150,110,180

[Colors:Window]
BackgroundAlternate=20,20,20
BackgroundNormal=10,10,10
DecorationFocus=140,140,140
DecorationHover=140,140,140
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=180,180,180
ForegroundNegative=218,68,68
ForegroundNeutral=201,150,58
ForegroundNormal=255,255,255
ForegroundPositive=68,170,68
ForegroundVisited=150,110,180

[General]
ColorScheme=NothingApprox
Name=Nothing Approx
shadeSortColumn=true

[KDE]
contrast=4

[WM]
activeBackground=10,10,10
activeBlend=255,255,255
activeForeground=255,255,255
inactiveBackground=5,5,5
inactiveBlend=10,10,10
inactiveForeground=120,120,120
EOF
c_ok "Color scheme 'NothingApprox' written"

if command -v plasma-apply-colorscheme &>/dev/null; then
    if plasma-apply-colorscheme NothingApprox &>/dev/null; then
        c_ok "Color scheme applied"
    else
        c_manual "Apply color scheme: System Settings → Colors → Nothing Approx"
    fi
fi

# --- Apply cursor -------------------------------------------------------
# Quintom (by Burning_Cube) ships two themes: Quintom_Ink (dark) and
# Quintom_Snow (light). On the dark desktop the white Snow variant is the
# more visible one.
if command -v plasma-apply-cursortheme &>/dev/null && pacman -Qi quintom-cursor-theme-git &>/dev/null; then
    _cursor_name="Quintom_Snow"
    pacman -Ql quintom-cursor-theme-git 2>/dev/null | grep -q "/icons/${_cursor_name}/" \
        || _cursor_name=$(pacman -Ql quintom-cursor-theme-git 2>/dev/null \
             | grep -oP '/usr/share/icons/\K[^/]+(?=/cursors/)' | head -1)
    plasma-apply-cursortheme "$_cursor_name" --size 24 &>/dev/null \
        && c_ok "Cursor $_cursor_name (24px) set" \
        || c_manual "Set cursor manually: System Settings → Cursors → $_cursor_name"
fi

# --- Window decoration (Aurorae) ---------------------------------------
# jomada's "Nothing" Aurorae theme (KDE Store) gives the monochrome titlebars
# with colored control buttons (red close, teal minimize, ...) seen in the
# reference. Not in the AUR — fetched at install time from the KDE Store via
# its OCS API (content id 2116663, the aurorae dependency of jomada's
# "Nothing" global theme), so no GHNS needed. Best-effort (network); Breeze
# stays as the fallback.
_aurorae_dir="$HOME/.local/share/aurorae/themes"
if [[ -d "$_aurorae_dir/Nothing" ]]; then
    c_step "Aurorae theme 'Nothing' already present"
    _have_aurorae=1
elif fetch_kde_store_tarball 2116663 "$_aurorae_dir" "Nothing"; then
    c_ok "Aurorae theme 'Nothing' fetched from the KDE Store"
    _have_aurorae=1
else
    c_manual "Window buttons: install jomada's 'Nothing' Aurorae via System Settings → Window Decorations → Get New"
    _have_aurorae=0
fi

if [[ "${_have_aurorae:-0}" == "1" ]]; then
    kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key library org.kde.kwin.aurorae
    kwriteconfig6 --file kwinrc --group org.kde.kdecoration2 --key theme "__aurorae__svg__Nothing"
    command -v qdbus6 &>/dev/null && qdbus6 org.kde.KWin /KWin reconfigure &>/dev/null
    c_ok "Window decoration set to Nothing (Aurorae)"
fi

# --- Splash screen ------------------------------------------------------
# "Quarks Splash Darker" (by ranjith, KDE Store) — a dark splash shown while
# Plasma loads. Same GHNS-free fetch as the Aurorae above.
_splash_dir="$HOME/.local/share/plasma/look-and-feel"
_splash_id="quarkssplashdarkerp6"
if [[ -d "$_splash_dir/$_splash_id" ]] || fetch_kde_store_tarball 2351671 "$_splash_dir" "$_splash_id"; then
    kwriteconfig6 --file ksplashrc --group KSplash --key Theme "$_splash_id"
    kwriteconfig6 --file ksplashrc --group KSplash --key Engine "KSplashQML"
    c_ok "Splash screen set to Quarks Splash Darker"
else
    c_manual "Splash screen: install 'Quarks Splash Darker' via System Settings → Splash Screen → Get New"
fi
