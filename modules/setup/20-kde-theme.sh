#!/usr/bin/env bash
# 20-kde-theme.sh — Cursor, Font, Icons, Farbschema

c_title "Theme"

try_install_many xcursor-we10xos ttf-hack

# --- Icons: Yet Another Monochrome Icon Set -------------------------------
# Monochromes Set (in der NothingOS-Referenz genannt). Nicht im AUR → Git.
#
# WICHTIG: Das Repo legt sein index.theme direkt ins Repo-ROOT (nicht in
# einen Unterordner) — ein naiver `cp -rf "$(dirname index.theme)" ...` würde
# also den kompletten Clone (samt .git) unter einem zufälligen mktemp-Namen
# nach ~/.local/share/icons kopieren, statt eines sauber benannten Themes.
# Deshalb: Zielname aus index.theme's Name= ableiten und .git ausschliessen.
mkdir -p "$HOME/.local/share/icons"
_icon_theme_name=""
if find "$HOME/.local/share/icons" -maxdepth 2 -iname 'index.theme' -path '*onochrome*' \
        -print -quit 2>/dev/null | grep -q .; then
    c_step "Monochromes Icon-Theme bereits vorhanden"
    _icon_theme_name=$(find "$HOME/.local/share/icons" -maxdepth 2 -iname 'index.theme' -path '*onochrome*' -print -quit 2>/dev/null)
    _icon_theme_name=$(basename "$(dirname "$_icon_theme_name")")
else
    c_info "Hole Yet Another Monochrome Icon Set..."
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
            # .git nicht mitkopieren, falls index.theme im Repo-Root liegt
            find "$_themedir" -maxdepth 1 -mindepth 1 -not -name '.git' -exec cp -rf {} "$_dest/" \;
            _icon_theme_name="$_name"
            _n=$((_n+1))
        done < <(find "$_tmp" -maxdepth 3 -name index.theme -not -path '*/.git/*')

        if [[ $_n -gt 0 ]]; then
            command -v gtk-update-icon-cache &>/dev/null \
                && gtk-update-icon-cache -f -q "$HOME/.local/share/icons" 2>/dev/null
            c_ok "$_n Icon-Theme(s) nach ~/.local/share/icons installiert"
        else
            c_warn "Icon-Repo enthielt keine index.theme — Struktur geändert? Quelle: https://www.opendesktop.org/p/2303161/"
        fi
    else
        c_warn "Icon-Repo nicht erreichbar — manuell: https://www.opendesktop.org/p/2303161/"
    fi
    rm -rf "$_tmp"
fi

if [[ -n "$_icon_theme_name" ]]; then
    if kwriteconfig6 --file kdeglobals --group Icons --key Theme --notify "$_icon_theme_name" 2>/dev/null; then
        c_ok "Icon-Theme '$_icon_theme_name' gesetzt (wirkt nach Neuanmeldung voll)"
    else
        c_manual "Icon-Theme aktivieren: System Settings → Icons → $_icon_theme_name"
    fi
fi

# --- Farbschema -----------------------------------------------------------
# "NothingApprox": schwarz/weiss/grau mit rotem Akzent. Bewusst eine
# Annäherung — ein offizieller Nothing-OS-Hexwert ist nicht öffentlich
# dokumentiert, der Rotton (#D1402A) ist visuell abgeleitet.
_scheme_dir="$HOME/.local/share/color-schemes"
_scheme_file="$_scheme_dir/NothingApprox.colors"
mkdir -p "$_scheme_dir"

# Nicht blind überschreiben: wer die Farben in System Settings nachjustiert
# hat, würde die Änderungen sonst bei jedem Lauf verlieren.
_write_scheme=1
if [[ -f "$_scheme_file" ]]; then
    if confirm "Farbschema 'NothingApprox' existiert bereits — mit der Repo-Version überschreiben?"; then
        cp -f "$_scheme_file" "${_scheme_file}.bak"
        c_step "vorheriges Schema als NothingApprox.colors.bak gesichert"
    else
        _write_scheme=0
        c_step "vorhandenes Farbschema behalten"
    fi
fi

if [[ $_write_scheme -eq 1 ]]; then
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
DecorationFocus=209,64,42
DecorationHover=209,64,42
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=209,64,42
ForegroundNegative=218,68,68
ForegroundNeutral=201,150,58
ForegroundNormal=255,255,255
ForegroundPositive=68,170,68
ForegroundVisited=150,110,180

[Colors:Complementary]
BackgroundAlternate=20,20,20
BackgroundNormal=10,10,10
DecorationFocus=209,64,42
DecorationHover=209,64,42
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=209,64,42
ForegroundNegative=218,68,68
ForegroundNeutral=201,150,58
ForegroundNormal=255,255,255
ForegroundPositive=68,170,68
ForegroundVisited=150,110,180

[Colors:Header]
BackgroundAlternate=20,20,20
BackgroundNormal=10,10,10
DecorationFocus=209,64,42
DecorationHover=209,64,42
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=209,64,42
ForegroundNegative=218,68,68
ForegroundNeutral=201,150,58
ForegroundNormal=255,255,255
ForegroundPositive=68,170,68
ForegroundVisited=150,110,180

[Colors:Selection]
BackgroundAlternate=209,64,42
BackgroundNormal=209,64,42
DecorationFocus=209,64,42
DecorationHover=209,64,42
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
DecorationFocus=209,64,42
DecorationHover=209,64,42
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=209,64,42
ForegroundNegative=218,68,68
ForegroundNeutral=201,150,58
ForegroundNormal=255,255,255
ForegroundPositive=68,170,68
ForegroundVisited=150,110,180

[Colors:View]
BackgroundAlternate=15,15,15
BackgroundNormal=0,0,0
DecorationFocus=209,64,42
DecorationHover=209,64,42
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=209,64,42
ForegroundNegative=218,68,68
ForegroundNeutral=201,150,58
ForegroundNormal=255,255,255
ForegroundPositive=68,170,68
ForegroundVisited=150,110,180

[Colors:Window]
BackgroundAlternate=20,20,20
BackgroundNormal=10,10,10
DecorationFocus=209,64,42
DecorationHover=209,64,42
ForegroundActive=255,255,255
ForegroundInactive=150,150,150
ForegroundLink=209,64,42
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
c_ok "Farbschema 'NothingApprox' abgelegt"
fi

if command -v plasma-apply-colorscheme &>/dev/null; then
    if plasma-apply-colorscheme NothingApprox &>/dev/null; then
        c_ok "Farbschema angewendet"
    else
        c_manual "Farbschema anwenden: System Settings → Colors → Nothing Approx"
    fi
fi

# --- Cursor anwenden ------------------------------------------------------
# WICHTIG: Das Paket installiert den Cursor unter dem Ordnernamen
# "We10XOS-cursors", NICHT "We10XOS" (verifiziert im PKGBUILD) — mit dem
# falschen Namen schlägt plasma-apply-cursortheme immer fehl. Namen deshalb
# aus den tatsächlich installierten Dateien ableiten statt zu raten.
if command -v plasma-apply-cursortheme &>/dev/null && pacman -Qi xcursor-we10xos &>/dev/null; then
    _cursor_name=$(pacman -Ql xcursor-we10xos 2>/dev/null \
        | grep -oP '/usr/share/icons/\K[^/]+(?=/cursors/)' | head -1)
    _cursor_name="${_cursor_name:-We10XOS-cursors}"
    plasma-apply-cursortheme "$_cursor_name" --size 24 &>/dev/null \
        && c_ok "Cursor $_cursor_name (24px) gesetzt" \
        || c_manual "Cursor manuell setzen: System Settings → Cursors → $_cursor_name"
fi

c_manual "Global Theme: Breeze + Iridescent Round mergen ist ein GUI-Schritt (System Settings → Global Theme)"
