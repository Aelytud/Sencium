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
    if [[ -n "$_first_wp" ]]; then
        kwriteconfig6 --file kscreenlockerrc --group Greeter --key WallpaperPlugin org.kde.image
        kwriteconfig6 --file kscreenlockerrc --group Greeter --group Wallpaper \
            --group org.kde.image --group General --key Image "$_first_wp" \
            && c_ok "Lock screen background set ($(basename "$_first_wp"))" \
            || c_manual "Set the lock screen background manually: System Settings → Screen Locking"
    fi
else
    c_step "Lock screen already has its own background — not overwritten"
fi

# --- SDDM login screen ------------------------------------------------
# Separate from the lock screen above: SDDM is the system login greeter shown
# before you even sign in, themed via a root-owned file, not kscreenlockerrc.
# IMPORTANT: $HOME is typically mode 700, so the sddm system user can't read
# a file under it at all (directory permission blocks traversal, regardless
# of the file's own mode) — the wallpaper gets copied to a world-readable
# system location first instead of pointing SDDM straight at $HOME.
if [[ -n "$_first_wp" ]]; then
    # /etc overrides take priority over the package defaults in /usr/lib
    _sddm_theme=$(grep -h -m1 -oP '(?<=^Current=).*' /etc/sddm.conf.d/*.conf /etc/sddm.conf 2>/dev/null | tail -1)
    [[ -z "$_sddm_theme" ]] && _sddm_theme=$(grep -h -m1 -oP '(?<=^Current=).*' /usr/lib/sddm/sddm.conf.d/*.conf 2>/dev/null | tail -1)
    _sddm_theme="${_sddm_theme:-breeze}"
    _sddm_theme_dir="/usr/share/sddm/themes/$_sddm_theme"

    if [[ -d "$_sddm_theme_dir" ]]; then
        if [[ -f "$_sddm_theme_dir/theme.conf.user" ]] && grep -q '^background=' "$_sddm_theme_dir/theme.conf.user" 2>/dev/null; then
            c_step "SDDM login screen already has its own background — not overwritten"
        else
            _sddm_bg="/usr/share/backgrounds/sencium-login.png"
            if sudo mkdir -p /usr/share/backgrounds \
                && sudo cp -f "$_first_wp" "$_sddm_bg" \
                && printf '[General]\nbackground=%s\n' "$_sddm_bg" | sudo tee "$_sddm_theme_dir/theme.conf.user" >/dev/null; then
                c_ok "SDDM login screen background set ($_sddm_theme, takes effect after reboot)"
            else
                c_manual "Set the login screen background manually: edit $_sddm_theme_dir/theme.conf.user (background=...)"
            fi
        fi
    else
        c_step "SDDM theme '$_sddm_theme' not found — skipping login screen background"
    fi
fi
