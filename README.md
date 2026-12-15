<div align="center">

<img src="assets/banner.svg" width="840" alt="sencium: CachyOS · KDE Plasma 6" />

<p>Nothing-inspired monochrome dotfiles, Quickshell overlays, and Plasma 6 setup for CachyOS.</p>

<p>
  <img src="https://img.shields.io/badge/OS-CachyOS-16161a?style=flat-square&labelColor=26262c" alt="CachyOS" />
  <img src="https://img.shields.io/badge/Desktop-KDE%20Plasma%206-16161a?style=flat-square&labelColor=26262c" alt="KDE Plasma 6" />
  <img src="https://img.shields.io/badge/Shell-Quickshell-16161a?style=flat-square&labelColor=26262c" alt="Quickshell" />
  <img src="https://img.shields.io/badge/License-GPL--3.0-d71921?style=flat-square&labelColor=26262c" alt="GPL-3.0" />
</p>

<p>
  <a href="#install">Install</a> &middot;
  <a href="#stack">Stack</a> &middot;
  <a href="#themes">Themes</a> &middot;
  <a href="#overlays--shortcuts">Overlays &amp; Shortcuts</a> &middot;
  <a href="#system-details">System Details</a>
</p>

</div>

---

## Install

```bash
git clone https://github.com/Aelytud/Sencium.git ~/sencium
cd ~/sencium
./install.sh
```

SSH: `git@github.com:Aelytud/Sencium.git`. To pull and apply updates later:

```bash
git pull && ./install.sh
```

Every step checks what is already on the system (`--needed` for packages, `kpackagetool6 -u` for plasmoids, content checks for configs) and skips unchanged items. Exit code `0` on success, `1` on errors (for `status`, `1` means the system differs from the repo).

| Command | Effect |
| --- | --- |
| `./install.sh` | Install or update everything (prompts once up front) |
| `./install.sh status` | Show differences between repo and system without changing anything |
| `./install.sh help` | List all CLI flags |

### Machine settings

Per-machine answers are asked once and saved outside the repo in `~/.config/sencium/install.conf`. Pass flags to override them, or `--reconfigure` to prompt again:

```ini
panel=oled                    # normal = always visible, oled = auto-hide
rgb=no                        # OpenRGB + Magma effects
apps=yes                      # install desktop applications
ai_shortcut=Meta+A            # optional: key for the AI overlay (Copilot/F23 if unset)
mouse_scroll_factor=1.0       # scroll speed multiplier for mice
touchpad_scroll_factor=0.35   # scroll speed multiplier for touchpads
```

Common flags: `-y` (accept defaults without prompting: RGB off, reboot off, normal panel), `-n` / `--dry-run`, `--panel normal|oled`, `--rgb` / `--no-rgb`, `--sys-update` / `--no-sys-update`, `--login-shell` / `--no-login-shell`, `--restart-plasma` / `--no-restart-plasma`, `--reboot` / `--no-reboot`, `--update-widgets`, `--skip-apps`, `--skip-packages` (runs without `sudo`), `--skip-widgets`, `--skip-configs`.

> [!NOTE]
> After the first run: log out and back in once so the colour scheme, cursor, and window decoration apply everywhere; set your location in the weather widget; and sign in to Bitwarden, NordVPN, and Spotify.

---

## Stack

| Component | Choice |
| --- | --- |
| OS & AUR | CachyOS (Arch Linux) &middot; `paru` |
| Desktop | KDE Plasma 6 &middot; KWin (Wayland) |
| Login & Lock | *Sencium Noir* SDDM Qt6 theme &amp; Plasma Lock/Logout (`themes/sddm/sencium`, `themes/look-and-feel/sencium.noir.desktop`) |
| Plasma Theme | *SenciumGlass* &middot; Breeze / *MoeDark* decorations &middot; *quarkssplashdarkerp6* splash |
| Fonts | [Geist](https://vercel.com/font) (UI) &middot; MesloLGS Nerd Font (monospace &amp; terminals) |
| Shell & Greeting | Fish (Pure prompt) &middot; Fastfetch |
| Terminals & Editors | Alacritty &middot; Konsole (*Sencium* profile) &middot; Micro &middot; Zed &middot; VS Code |
| Browser & Mail | [Helium](https://helium.computer) (default) &middot; Firefox &middot; Thunderbird |
| Overlays | [Quickshell](https://quickshell.org/) (wallpaper switcher, workshop store, theme switcher, AI bar) |
| Icons & Cursors | `tela-icon-theme` &middot; `volantes_light_cursors` (pre-rendered) &middot; `miku-cursor-theme` |
| Widgets | [nothing-kde-widgets](https://github.com/jaxparrow07/nothing-kde-widgets) &middot; [poor-nothing-kde-widgets](https://github.com/Letaryat/poor-nothing-kde-widgets) &middot; `sencium-panel-delay` |

<div align="center">
  <img src="assets/fastfetch.svg" width="680" alt="Fastfetch compact shark greeting" />
</div>

New Fish shells start with `config/fastfetch/compact.jsonc` (the shaded Braille shark and 7 system lines); running `fastfetch` opens the full `config/fastfetch/config.jsonc` view.

<details>
<summary>Packages &amp; browser/app automation</summary>

- **Core tools & apps (`paru`):** Alacritty, Micro, Fastfetch, Fish, Geist, MesloLGS Nerd Font, `wl-clipboard` (for pasting screenshots into Claude Code), Firefox, Helium, Thunderbird, VS Code, Zed, Antigravity, Claude Code, Obsidian, OnlyOffice, Bitwarden, Discord, Element, ZapZap, Spotify, Audacity, OBS, Krita, Steam, Modrinth, Nuvio, FileZilla, NordVPN. OpenRGB is installed only when RGB is enabled.
- **Helium policies & profile:** Bitwarden and SponsorBlock are force-installed via `/etc/chromium/policies/managed/` (`ExtensionInstallForcelist`), with `prodversion` appended to the update URL because Helium omits it from update checks. Helium is set as the default browser (`xdg-settings`/`xdg-mime` + `BrowserApplication`), and Thunderbird is set for `mailto` and `message/rfc822`. When Helium is closed during a run, `install.sh` also sets its new-tab background and maps `Ctrl+Shift+L` for Bitwarden autofill.
- **NordVPN:** `install.sh` adds the user to the `nordvpn` group and enables `nordvpnd.service`.
- **Fastfetch icons:** Both presets use classic Font Awesome v1 glyphs instead of Nerd Fonts v3 Material Design codepoints so icons stay single-cell width across terminals.

</details>

---

## Themes

<div align="center">
  <img src="assets/palettes.svg" width="840" alt="Sencium theme presets" />
</div>

Press `Meta+Shift+T` (or run `bin/sencium-theme`) to switch between three tabs: **Lock** (switches both SDDM after boot and the Plasma lock screen 1:1, including *Silent*, *Winter*, *Noir*, *Split*, and any installed SDDM theme), **Global** (all 8 Sencium desktop themes plus installed KDE global themes, updating Plasma colours, icons, decorations, Alacritty, and Micro), and **Cursor** (includes a *Default* option that automatically follows the active global theme's cursor). *Black Glass* with *Sencium Silent* lock screen is active by default.

---

## Overlays & Shortcuts

All Quickshell overlays share `bin/sencium-switcher` so only one overlay stays open at a time and repeat key presses toggle cleanly.

| Shortcut | Action | Source |
| --- | --- | --- |
| `Meta+Shift+W` | Wallpaper Switcher (or `B` inside it for Workshop) | `config/quickshell/wallpaper/` |
| `Meta+Shift+T` | Theme Switcher | `config/quickshell/theme/` |
| `Copilot` / `F23` (or `ai_shortcut`) | Ask AI bar | `config/quickshell/ai/` |
| `Meta+V` | Clipboard history (requires tray clipboard applet) | `config/kde/kglobalshortcutsrc` |
| `Ctrl+Shift+L` | Bitwarden autofill in Helium | set in Helium `Preferences` |

**Wallpaper Switcher & Randomizer** (`bin/sencium-wallpaper`, `bin/sencium-video-loop`): Displays videos from `wallpapers/Dynamic/` and images from `wallpapers/Static/` on a slanted ribbon with cached thumbnails, live video previews, and `All` / `Live` / `Static` filters. Target can be `Desktop`, `Lock` (lock + SDDM login screen), or `Both`, saved in `~/.local/state/sencium/switcher-target`. Applying runs one of six GLSL fragment shaders (`config/quickshell/wallpaper/shaders/`) over the current wallpaper until the switch finishes. Reboots and `install.sh` keep the current wallpaper (`--keep`), while `bin/sencium-video-loop` crossfades short clips into seamless H.264 loops.

<details>
<summary>Wallpaper Switcher keybindings</summary>

| Key | Effect |
| --- | --- |
| `Left` `Right` / `A` `D` | Scroll through wallpapers |
| `Up` `Down` / `W` `S` | Jump to top / bottom bar |
| `Enter` / `E` | Apply and close |
| `Tab` / `1` `2` `3` | All / Live / Static |
| `Shift+Tab` | Desktop &rarr; Lock &rarr; Both |
| `/` / `Ctrl+F` | Filter by name |
| `R` | Jump to random wallpaper |
| `Esc` / `Q` | Close |

</details>

**Wallpaper Workshop** (`bin/sencium-workshop`): Full-screen store overlay in the wallpaper switcher's style (a large grid of 16:9 tiles, details on top, actions below; `B` jumps between store and switcher) for browsing Wallpaper Engine's Steam Workshop (no API key needed to browse; Steam account owning *Wallpaper Engine* via QR login required to download). Downloads can be saved to `Dynamic`, `Private`, or `Auto` (routes mature content to `wallpapers/Private/`), optionally converted into seamless loops, and applied directly.

<details>
<summary>Wallpaper Workshop keybindings</summary>

| Key | Effect |
| --- | --- |
| Arrows / `WASD` | Move through grid |
| `Enter` / `E` | Download, or apply if installed |
| `Tab` | Browse / Installed |
| `/` | Search |
| `F` | Toggle filters |
| `Esc` | Close filters / quit |

</details>

**Ask AI** (`bin/sencium-ai`): Multi-turn AI overlay backed by the `agy` CLI, in the same slanted OLED style as the wallpaper switcher: one leaning prompt bar, the conversation on a chamfered plate below it and a floating tool bar (Fast/Smart, model, Screen, Paste, Copy, New). Replies get per-block code copy. `Enter` sends or follows up, `Tab` swaps fast/smart models (`Ctrl+M` picks each), `Ctrl+S` attaches a screen region, `Ctrl+V` pastes text or an image, `Ctrl+Y` copies the latest response, `Ctrl+N` resets, and `Esc` stops or closes. On laptops without a Copilot key (`config/xkb/` maps Copilot to `F23`), set `ai_shortcut` in `~/.config/sencium/install.conf`.

---

## System Details

Implementation notes and machine-specific behavior for anyone reviewing or adapting the scripts.

<details>
<summary>Config deployment, panels &amp; input</summary>

- **Symlinks vs. copies:** App configs (`alacritty`, `micro`, `fastfetch`, `zed`, `helium-browser-flags.conf`) are symlinked into `~/.config/`. Only `config/fish/config.fish` is linked so `fish_variables` and `fisher` files stay untouched. If a target directory already contains extra local files not in the repo, `install.sh` leaves it alone and prints the filenames.
- **KDE & GTK configs:** `kdeglobals`, `breezerc`, `ksmserverrc`, `kwinrc`, `plasmarc`, `plasmashellrc`, `ksplashrc`, `kcminputrc`, `krunnerrc`, `plasma-org.kde.plasma.desktop-appletsrc`, `dolphinrc`, `konsolerc`, `kglobalshortcutsrc`, `spectaclerc` (screen recordings include system audio), `gtk-3.0`/`gtk-4.0`, `xsettingsd.conf`, and `.desktop` launchers are copied because Plasma and `kde-gtk-config` atomically replace files on exit. `dolphinstaterc` is seeded once (places panel only) if Dolphin has not written its own state yet.
- **Panels:** `install.sh` stops `plasmashell` before writing `plasma-org.kde.plasma.desktop-appletsrc`, `plasmashellrc`, or `plasmarc`, then restarts it (`--no-restart-plasma` skips panel deployment). The repo stores the `oled` auto-hide layout (`sencium-panel-delay`, 2 s); for `normal`, `install.sh` strips the delay applet and sets `panelVisibility=0`. Placeholders `__SENCIUM_DIR__` and `__SENCIUM_ACTIVITY__` are substituted at deploy time.
- **Shortcuts & input:** `install.sh` restarts `plasma-kglobalaccel` after copying `kglobalshortcutsrc`. KWin pointer acceleration is set to `flat` per connected pointer device, touchpads get natural scrolling (`0.35` factor; mice `1.0`), and NumLock is enabled in both SDDM and Plasma (`kcminputrc`).

</details>

<details>
<summary>SDDM login screen &amp; wallpaper helper</summary>

- SDDM runs on Wayland + KWin with the *Sencium Noir* Qt6 theme (`themes/sddm/sencium` &rarr; `/usr/share/sddm/themes/sencium`, configured in `/etc/sddm.conf.d/10-sencium.conf`), visually matching the Plasma lock screen.
- The active cursor theme is copied to `/usr/share/icons` so the greeter can read it.
- Changing lock/login wallpaper via the switcher writes `theme.conf.user` through a root-owned helper (`/usr/local/lib/sencium/sencium-login-wallpaper`) authorized for the active local user by `login/org.sencium.login-wallpaper.policy` (polkit still prompts for remote/inactive sessions). Live videos use an `ffmpeg`-extracted `poster.jpg` frame for instant startup.
- Unless `--skip-packages` is set, `install.sh` enables `sddm.service` and rolls back to the previous display manager if enabling fails.

</details>

<details>
<summary>SSH keys from Bitwarden</summary>

- Bitwarden Desktop provides the SSH agent socket `~/.bitwarden-ssh-agent.sock`, wired into `config/environment.d/10-bitwarden-ssh-agent.conf` (for systemd user session / GUI apps / IDEs) and an `IdentityAgent` block at the bottom of `~/.ssh/config` (earlier `Host` blocks take precedence).
- One-time manual steps in Bitwarden: enable **SSH agent** in Settings and add/import an *SSH key* vault item. Verify with `ssh-add -l` or `./install.sh status`.

</details>

<details>
<summary>Optional OpenRGB Magma daemon</summary>

- Off by default; enable with `--rgb` or disable/remove services and rules with `--no-rgb` (`paru -Rns openrgb python-evdev` removes packages if desired).
- `rgb/sencium-rgbd` runs under a `DynamicUser` in the `input` group from `/usr/local/lib/sencium/rgb` on top of `openrgb.service`, driving orange noise and key-press ripple effects (~30 fps) across RAM, GPU, motherboard, Commander Core (all 6 fan headers set to 34 LEDs), K60 keyboard, and Kone Aimo mouse.
- `rgb/72-sencium-keyboard-privacy.rules` revokes keyboard input device access from the logged-in desktop session, and `rgb/sencium-rgb-resume.service` restarts OpenRGB after suspend. Switch presets via KRunner (`rgb`) or `bin/sencium-rgb magma|off|status|list`.

</details>

<details>
<summary>Vendored widgets &amp; files kept out of git</summary>

- Third-party widgets in `widgets/` are vendored from URLs in `widgets/upstream.tsv` (`--update-widgets` refreshes them into the working tree).
- `Tela-black`, `Flat-Remix`, and `miku-cursor-theme` are installed via AUR rather than committed. `volantes_light_cursors` ships pre-rendered (2.8 MB) because its AUR build runs Inkscape without D-Bus and fails on `Gio::DBus::Error`.
- `wallpapers/Static/`, `wallpapers/Dynamic/`, and `wallpapers/Private/` are gitignored; add your own wallpapers or pull Workshop clips with `bin/sencium-workshop`.

</details>

---

## License & Credits

Scripts and configs in this repository are licensed under [GPL-3.0](LICENSE). Vendored widgets, themes, cursors, and wallpapers keep their upstream licenses: [nothing-kde-widgets](https://github.com/jaxparrow07/nothing-kde-widgets) (jaxparrow07), [poor-nothing-kde-widgets](https://github.com/Letaryat/poor-nothing-kde-widgets) (Letaryat), [plasmusic-toolbar](https://github.com/ccatterina/plasmusic-toolbar) (ccatterina), and [volantes-cursors](https://github.com/varlesh/volantes-cursors) (varlesh).

The `NDot` and `NType82` fonts bundled in the vendored Nothing widget copies are trademarks of Nothing Technology Limited and are cleared for private, non-commercial use only. This project is not affiliated with Nothing Technology Limited.
