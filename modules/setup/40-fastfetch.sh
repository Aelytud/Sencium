#!/usr/bin/env bash
# 40-fastfetch.sh — provide fastfetch + the Nerd Font its glyphs need

c_title "Fastfetch"

# ttf-hack-nerd gives "Hack Nerd Font" — matches the reference's Hack font AND
# carries the glyph icons the fastfetch config puts in front of each line.
# Without a Nerd Font in the terminal those glyphs render as empty boxes.
try_install_many fastfetch ttf-hack-nerd
c_step "Config gets linked via stow in module 60 (config/fastfetch/)"

# --- Konsole: use the Nerd Font so the glyphs actually show ----------------
# The fastfetch glyphs only render if the terminal font is a Nerd Font. Set up
# a Konsole profile with Hack Nerd Font and make it the default. Font size 12
# is a readable default — bump it in Konsole → Settings → Edit Profile if you
# want the reference's larger look.
if command -v konsole &>/dev/null || pacman -Qi konsole &>/dev/null; then
    _kprofile_dir="$HOME/.local/share/konsole"
    _kprofile="$_kprofile_dir/Sencium.profile"
    mkdir -p "$_kprofile_dir"

    if [[ -f "$_kprofile" ]]; then
        c_step "Konsole profile 'Sencium' already exists — kept"
    else
        kwriteconfig6 --file "$_kprofile" --group General --key Name "Sencium"
        kwriteconfig6 --file "$_kprofile" --group General --key Parent "FALLBACK/"
        kwriteconfig6 --file "$_kprofile" --group Appearance --key Font "Hack Nerd Font,12,-1,5,50,0,0,0,0,0"
        c_ok "Konsole profile 'Sencium' created (Hack Nerd Font)"
    fi

    # Only claim the default if the user hasn't set their own custom default
    _cur_default=$(kreadconfig6 --file konsolerc --group "Desktop Entry" --key DefaultProfile 2>/dev/null)
    if [[ -z "$_cur_default" || "$_cur_default" == "Sencium.profile" ]]; then
        kwriteconfig6 --file konsolerc --group "Desktop Entry" --key DefaultProfile "Sencium.profile" \
            && c_ok "Konsole default profile set to Sencium" \
            || c_manual "Set Konsole's default profile to 'Sencium' (Settings → Manage Profiles)"
    else
        c_step "Konsole already has a custom default profile ('$_cur_default') — not overwritten"
    fi
fi
