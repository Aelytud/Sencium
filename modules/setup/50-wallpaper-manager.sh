#!/usr/bin/env bash
# 50-wallpaper-manager.sh — fetch wallpapers + set them up automatically
# (desktop slideshow, lock screen, SDDM login screen)
#
# TEMPORARY: the original Nextcloud share is currently offline. Until it's
# back, this small, permissively licensed repo serves as a placeholder
# source (only ~4 MB, 34 images @1920x1080):
# https://github.com/LagrangianLad/arch-minimal-wallpapers
# Switch back once the actual share is reachable again.

c_title "Wallpaper"

WALLPAPER_REPO="https://github.com/LagrangianLad/arch-minimal-wallpapers.git"
WALLPAPER_DIR="$HOME/Pictures/wallpapers"

mkdir -p "$WALLPAPER_DIR"

if find "$WALLPAPER_DIR" -maxdepth 1 -iname '*.png' -print -quit 2>/dev/null | grep -q .; then
    c_step "Wallpapers already present in $WALLPAPER_DIR"
else
    c_info "Fetching wallpapers (placeholder repo, see comment above)..."
    _tmp=$(mktemp -d)
    if git clone --quiet --depth 1 "$WALLPAPER_REPO" "$_tmp" 2>/dev/null; then
        _n=0
        while IFS= read -r _img; do
            cp -f "$_img" "$WALLPAPER_DIR/" && _n=$((_n+1))
        done < <(find "$_tmp/wallpapers/full-hd" -maxdepth 1 -iname '*.png' 2>/dev/null)

        if [[ $_n -gt 0 ]]; then
            c_ok "$_n image(s) copied to $WALLPAPER_DIR"
        else
            c_warn "Wallpaper repo contained no images — structure changed? ($WALLPAPER_REPO)"
        fi
    else
        c_warn "Wallpaper repo not reachable ($WALLPAPER_REPO)"
    fi
    rm -rf "$_tmp"
fi

_first_wp=$(find "$WALLPAPER_DIR" -maxdepth 1 -iname '*.png' 2>/dev/null | sort | head -1)

# For login/lock screen prefer a dark wallpaper (a bright gradient looks off
# behind a login form) — pick one whose name hints "dark", else fall back.
_login_wp=$(find "$WALLPAPER_DIR" -maxdepth 1 -iname '*.png' 2>/dev/null \
    | grep -iE 'dark|nord|black|onedark|dracula|gruvbox|night' | sort | head -1)
_login_wp="${_login_wp:-$_first_wp}"

# --- Set up desktop slideshow automatically --------------------------------
# Only if the default wallpaper (org.kde.image) is still active — otherwise
# an already configured wallpaper setup (e.g. a video wallpaper plugin) would
# get overwritten. In that case the images just sit ready in the folder for
# the existing tool to be pointed at manually.
if ! command -v qdbus6 &>/dev/null || ! pgrep -x plasmashell &>/dev/null; then
    c_info "No running Plasma session found — images are ready in $WALLPAPER_DIR"
else
    _script=$(cat <<JS
var ds = desktops();
var changed = 0;
for (var i = 0; i < ds.length; i++) {
    if (ds[i].wallpaperPlugin == "org.kde.image") {
        ds[i].wallpaperPlugin = "org.kde.slideshow";
        ds[i].currentConfigGroup = ["Wallpaper", "org.kde.slideshow", "General"];
        ds[i].writeConfig("SlidePaths", "$WALLPAPER_DIR");
        ds[i].writeConfig("SlideInterval", 1800);
        changed++;
    }
}
print(changed);
JS
)
    _changed=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$_script" 2>/dev/null)
    if [[ "${_changed:-0}" =~ ^[0-9]+$ ]] && [[ "$_changed" -gt 0 ]]; then
        c_ok "Plasma slideshow set up ($_changed screen(s), $WALLPAPER_DIR, every 30 min)"
    else
        c_info "Wallpaper plugin is already customized — not overwritten. Images are ready in $WALLPAPER_DIR"
    fi
fi

# --- Lock screen --------------------------------------------------------
# Without its own image, Plasma shows the default Breeze background. Only
# set it if nothing custom is configured yet (don't overwrite an
# already-customized lock screen).
_lock_img=$(kreadconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper \
    --group org.kde.image --group General --key Image 2>/dev/null)
if [[ -z "$_lock_img" ]]; then
    if [[ -n "$_login_wp" ]]; then
        kwriteconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin org.kde.image
        kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper \
            --group org.kde.image --group General --key Image "$_login_wp" \
            && c_ok "Lock screen background set ($(basename "$_login_wp"))" \
            || c_manual "Set the lock screen background manually: System Settings → Screen Locking"
    fi
else
    c_step "Lock screen already has its own background — not overwritten"
fi

# --- SDDM login screen ------------------------------------------------
# Separate from the lock screen above: SDDM is the system login greeter shown
# before you even sign in, themed via root-owned files, not kscreenlockerrc.
#
# The login stayed default before because just dropping a theme.conf.user
# isn't reliable — the active theme can differ, and /usr/lib defaults get
# ignored. So: FORCE a known theme (breeze) via /etc/sddm.conf.d/ (which takes
# precedence over /usr/lib), and set that theme's background.
# IMPORTANT: $HOME is typically mode 700, so the sddm system user can't read
# anything under it (directory traversal is blocked regardless of file mode) —
# the wallpaper is copied to a world-readable system location first.
if [[ -n "$_login_wp" ]] && [[ -d /usr/share/sddm/themes/breeze ]]; then
    _sddm_bg="/usr/share/backgrounds/sencium-login.png"
    if sudo mkdir -p /usr/share/backgrounds /etc/sddm.conf.d \
        && sudo cp -f "$_login_wp" "$_sddm_bg" \
        && printf '[Theme]\nCurrent=breeze\n' | sudo tee /etc/sddm.conf.d/10-sencium.conf >/dev/null \
        && printf '[General]\ntype=image\nbackground=%s\n' "$_sddm_bg" | sudo tee /usr/share/sddm/themes/breeze/theme.conf.user >/dev/null; then
        c_ok "SDDM login screen themed (breeze + $(basename "$_login_wp"), applies after reboot)"
    else
        c_manual "Theme the login screen manually: System Settings → Login Screen (SDDM)"
    fi
else
    c_step "SDDM breeze theme not found — skipping login screen"
fi
