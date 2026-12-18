<div align="center">

<img src="assets/banner.svg" width="840" alt="sencium: CachyOS · KDE Plasma 6 · Quickshell · SDDM" />

<p>OLED monochrome dotfiles, slanted Quickshell overlays, unified SDDM/lock themes, and a KDE Plasma 6 setup for CachyOS.</p>

<p>
  <img src="https://img.shields.io/badge/OS-CachyOS-16161a?style=flat-square&labelColor=26262c" alt="CachyOS" />
  <img src="https://img.shields.io/badge/Desktop-KDE%20Plasma%206-16161a?style=flat-square&labelColor=26262c" alt="KDE Plasma 6" />
  <img src="https://img.shields.io/badge/Shell-Quickshell-16161a?style=flat-square&labelColor=26262c" alt="Quickshell" />
  <img src="https://img.shields.io/badge/License-GPL--3.0-3a3a44?style=flat-square&labelColor=26262c" alt="GPL-3.0" />
</p>

<p>
  <a href="#install">Install</a> &middot;
  <a href="#stack">Stack</a> &middot;
  <a href="#themes--lock-screens">Themes &amp; Lock Screens</a> &middot;
  <a href="#overlays--shortcuts">Overlays &amp; Shortcuts</a> &middot;
  <a href="#system-details">System Details</a> &middot;
  <a href="#license--credits">License &amp; Credits</a>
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

Common flags: `-y` / `--yes` (accept defaults without prompting: RGB off, reboot off, normal panel), `-n` / `--dry-run`, `--panel normal|oled`, `--rgb` / `--no-rgb`, `--reconfigure`, `--sys-update` / `--no-sys-update`, `--login-shell` / `--no-login-shell`, `--restart-plasma` / `--no-restart-plasma`, `--reboot` / `--no-reboot`, `--update-widgets` / `--no-update-widgets`, `--skip-apps`, `--skip-packages` (runs without `sudo`, skips login screen), `--skip-widgets`, `--skip-configs`.

> [!NOTE]
> After the first run: log out and back in (or reboot after switching to SDDM or changing the login shell) so the colour scheme, cursor, window decoration, and group changes apply everywhere; sign in to Bitwarden (and enable its **SSH agent** in Settings), NordVPN, and Spotify; and optionally sign in to Steam in Wallpaper Workshop (`bin/sencium-workshop`) to sync tracked Workshop wallpapers (`wallpapers/workshop.json`).

---

## Stack

| Component | Choice |
| --- | --- |
| OS & AUR | CachyOS (Arch Linux) &middot; `paru` |
| Desktop | KDE Plasma 6 &middot; KWin (Wayland) |
| Login & Lock | Unified *Sencium* SDDM Qt6 theme &amp; Plasma Lock/Logout (`themes/sddm/sencium`, `themes/look-and-feel/sencium.noir.desktop`) &mdash; 4 styles (*Silent*, *Winter*, *Noir*, *Split*) + progressive PAM lockout |
| Plasma Theme | *SenciumGlass* &middot; Breeze / *MoeDark* decorations &middot; *quarkssplashdarkerp6* splash |
| Fonts | [Geist](https://vercel.com/font) (UI) &middot; MesloLGS Nerd Font (monospace &amp; terminals) |
| Shell & Greeting | Fish (`eza`, `bat` manpager, `done` notifications) &middot; Fastfetch |
| Terminals & Editors | Alacritty &middot; Konsole (*Sencium* profile) &middot; Micro &middot; Vim &middot; Zed &middot; VS Code |
| Browser & Mail | [Helium](https://helium.computer) (default) &middot; Firefox &middot; Thunderbird |
| Overlays | [Quickshell](https://quickshell.org/) (music bar &amp; desktop lyrics, wallpaper switcher, workshop store, theme switcher, AI chat) |
| Icons & Cursors | `tela-icon-theme` &middot; `volantes_light_cursors` (pre-rendered) &middot; `miku-cursor-theme` |
| Widgets | `sencium-panel-delay` (2 s OLED auto-hide delay) &middot; optional vendored plasmoids ([nothing-kde-widgets](https://github.com/jaxparrow07/nothing-kde-widgets), [poor-nothing-kde-widgets](https://github.com/Letaryat/poor-nothing-kde-widgets)) |

<div align="center">
  <img src="assets/fastfetch.svg" width="680" alt="Fastfetch compact shark greeting" />
</div>

New Fish shells start with `config/fastfetch/compact.jsonc` (the shaded Braille shark and 7 system lines); running `fastfetch` opens the full `config/fastfetch/config.jsonc` view.

<details>
<summary>Packages &amp; browser/app automation</summary>

- **Core &amp; theme tools (`paru`):** Alacritty, Konsole, Micro, Fastfetch, Fish, `eza`, `bat`, `ripgrep`, `jq`, `wl-clipboard` (for pasting screenshots into Claude Code / Ask AI), Spectacle (`config/kde/spectaclerc` records system audio), KDE Connect, Geist, MesloLGS Nerd Font, Quickshell, `ffmpeg`, `plasma6-wallpapers-smart-video-wallpaper-reborn`, `steamdepotdownloader-bin`, `sddm`, `qt6-multimedia-ffmpeg`.
- **Desktop apps (`--skip-apps` omits):** Firefox, Helium, Thunderbird, Vim, Zed, VS Code, Antigravity IDE &amp; CLI (`agy`), Claude Code, Obsidian, OnlyOffice, Bitwarden, Discord, Element, ZapZap, Spotify, Audacity, OBS Studio, Krita, Steam, Modrinth, Nuvio, FileZilla, NordVPN. OpenRGB + `python-evdev` are installed only when `--rgb` is enabled.
- **Helium policies &amp; profile:** Bitwarden and SponsorBlock are force-installed via `/etc/chromium/policies/managed/sencium-extensions.json` (`ExtensionInstallForcelist`), with `prodversion` appended to the update URL because Helium omits it from update checks. Helium is set as the default browser (`xdg-settings`/`xdg-mime`), Thunderbird is set for `mailto` and `message/rfc822`, and a margin-matched `icons/helium-browser.png` is deployed for panel consistency. When Helium is closed during a run, `install.sh` also sets its new-tab background (falling back to `themes/sddm/sencium/backgrounds/smoky.jpg` if `wallpapers/Static/crashed-spaceship-dark.jpeg` is absent) and maps `Ctrl+Shift+L` for Bitwarden autofill.
- **NordVPN:** `install.sh` adds the user to the `nordvpn` group and enables `nordvpnd.service`.
- **Fastfetch icons:** Both presets use classic Font Awesome v1 glyphs instead of Nerd Fonts v3 Material Design codepoints so icons stay single-cell width across terminals.

</details>

---

## Themes & Lock Screens

<div align="center">
  <img src="assets/palettes.svg" width="840" alt="Sencium theme presets" />
</div>

Press `Meta+Shift+T` (or run `bin/sencium-theme`) to switch between three tabs on the slanted ribbon:

- **Lock:** Switches both SDDM (after boot) and the KDE Plasma Lock Screen 1:1 &mdash; includes 4 built-in responsive Sencium styles (*Silent* [default], *Winter*, *Noir*, *Split*) plus any other SDDM theme installed in `/usr/share/sddm/themes/`.
- **Global:** All 8 Sencium desktop themes (*Black Glass* [default], *Nothing Red*, *Magma Ember*, *Tokyo Night*, *Catppuccin Mocha*, *Everforest Dark*, *Mulberry*, *Paper Light*) plus installed KDE global look-and-feel themes; updates Plasma colour schemes, icons, desktop theme, window decorations, Alacritty, and Micro.
- **Cursor:** Switches Xcursor themes across Plasma and SDDM, including a *Default* option that automatically follows the active Global theme's cursor.

<details>
<summary>Theme Switcher keybindings</summary>

| Key | Effect |
| --- | --- |
| `Left` `Right` / `A` `D` | Browse items |
| `Up` `Down` / `W` `S` | Switch between ribbon and tab bar |
| `1` `2` `3` | Lock / Global / Cursor tabs |
| `Enter` / `E` | Apply |
| `/` | Search |
| `Esc` / `Q` | Close |

</details>

---

## Overlays & Shortcuts

All Quickshell overlays share the slanted OLED and chamfered component library (`config/quickshell/common/`). Modal overlays are launched through `bin/sencium-switcher` so only one stays open at a time (repeat hotkeys toggle Theme/AI closed and keep Wallpaper open).

| Shortcut | Action | Source |
| --- | --- | --- |
| `Meta+Shift+W` | Wallpaper Switcher (`B` inside for Workshop) | `config/quickshell/wallpaper/` |
| `Meta+§` / `Meta+Alt+Shift+W` | Wallpaper Switcher (`wallpapers/Private/`) | `config/quickshell/wallpaper/` |
| `Meta+Shift+T` | Theme Switcher (Lock / Global / Cursor) | `config/quickshell/theme/` |
| `Meta+Shift+L` | Music Bar &amp; Desktop Lyrics Settings | `config/quickshell/music/` |
| `Copilot` / `F23` (or `ai_shortcut`) | Ask AI multi-turn overlay | `config/quickshell/ai/` |
| `Meta+V` | Clipboard history (requires tray clipboard applet) | `config/kde/kglobalshortcutsrc` |
| `Ctrl+Shift+L` | Bitwarden autofill in Helium | set in Helium `Preferences` |

**Music Bar & Desktop Lyrics** (`bin/sencium-music`, `bin/sencium-lyrics`, `config/quickshell/music/`): Autostarted with the Plasma session (`config/autostart/sencium-music.desktop`) and pinned to the primary monitor (`kscreen-doctor` / `kwinoutputconfig.json`). While an MPRIS player (Spotify, browsers, `mpv`, etc.) is playing, a 45&deg;-angled trapezoid bar drops down from the top center of the primary screen showing title, artist, and elapsed time; clicking or resting the pointer (~200 ms) at the top edge opens playback controls. Synced lyrics are fetched via `bin/sencium-lyrics` from [LRCLIB](https://lrclib.net) (free, no account, cached in `~/.cache/sencium/lyrics`) and rendered non-interactively on the desktop layer behind windows (or over windows) in the chosen screen area (`Both sides`, `Left`, `Right`, `Top`, `Bottom`), with 6 typography modes (`Mixed`, `Poster`, `Editorial`, `Outline`, `Minimal`, `Glitch`), `Floating` / `Calm` motion, timing offset, and 6 animated ASCII scenes (`spectrum`, `tide`, `rain`, `orbit`, `sonar`, `contour`) during instrumental breaks. Settings are stored in `~/.local/state/sencium/music.json` and controlled via `bin/sencium-music [start|settings|lyrics]`.

<details>
<summary>Music &amp; Lyrics Settings keybindings</summary>

| Key | Effect |
| --- | --- |
| `Up` `Down` / `W` `S` | Select row |
| `Left` `Right` / `A` `D` | Pick option |
| `Enter` | Confirm |
| `Esc` / `Q` | Close |

</details>

**Wallpaper Switcher & Randomizer** (`bin/sencium-wallpaper`, `bin/sencium-video-loop`, `config/quickshell/wallpaper/`): Displays videos from `wallpapers/Dynamic/` and images from `wallpapers/Static/` (or `wallpapers/Private/` via `Meta+§`, `Meta+Alt+Shift+W`, or holding `AltGr` when opening) on a slanted ribbon with cached thumbnails, live video previews, favourites, and `All` / `Live` / `Static` / `★ Favs` filters. Target can be `Desktop`, `Lock` (lock + SDDM login screen), or `Both`, saved in `~/.local/state/sencium/switcher-target`. Applying runs one of six GLSL fragment shaders (`slantreveal`, `tiles`, `shards`, `flip`, `slide`, `cascade` in `config/quickshell/wallpaper/shaders/`) picked at random without repeating the previous one. Reboots and `install.sh` keep the current wallpaper (`--keep`), while `bin/sencium-video-loop` crossfades short clips into seamless H.264 loops.

<details>
<summary>Wallpaper Switcher keybindings</summary>

| Key | Effect |
| --- | --- |
| `Left` `Right` / `A` `D` | Scroll through wallpapers |
| `Up` `Down` / `W` `S` | Jump to top / bottom bar |
| `Enter` / `E` | Apply and close |
| `F` | Toggle favourite |
| `Tab` / `1` `2` `3` `4` | All / Live / Static / Favs |
| `Shift+Tab` | Desktop &rarr; Lock &rarr; Both |
| `/` | Filter by name |
| `R` | Jump to random wallpaper |
| `B` | Open Wallpaper Workshop |
| `X` | Delete wallpaper (asks confirmation) |
| `Y` | Move to / out of `wallpapers/Private/` (asks confirmation) |
| `Esc` / `Q` | Close |

</details>

**Wallpaper Workshop** (`bin/sencium-workshop`, `config/quickshell/workshop/`): Full-screen 16:9 store overlay matching the switcher's slanted design (`B` jumps between Store and Switcher) for browsing Wallpaper Engine's Steam Workshop with infinite scroll, variety balancing, and taste-based `For you` sorting (no API key needed to browse; a Steam account owning *Wallpaper Engine* via QR login is required to download via `steamdepotdownloader-bin`). Downloads can be saved to `Dynamic`, `Private`, or `Auto` (routes mature content to `wallpapers/Private/`), optionally converted into seamless loops (`L`), and applied directly. Tracked wallpapers live in `wallpapers/workshop.json` so `install.sh` / `bin/sencium-workshop sync` restores them across machines.

<details>
<summary>Wallpaper Workshop keybindings</summary>

| Key | Effect |
| --- | --- |
| Arrows / `WASD` | Move through grid &amp; top/bottom bars |
| `Enter` / `E` | Download, or apply if saved |
| `G` | Download without applying |
| `Tab` | Browse / Saved |
| `1`&ndash;`4` | Mix / For you / Popular / Newest |
| `/` | Search |
| `F` | Toggle filters |
| `L` | Toggle seamless loop conversion |
| `R` | Random pick |
| `Shift+Tab` | Desktop &rarr; Lock &amp; login &rarr; Desktop &amp; lock |
| `Delete` | Delete saved wallpaper |
| `O` | Open Steam Workshop page |
| `B` | Back to Wallpaper Switcher |
| `Esc` / `Q` | Close filters / quit |

</details>

**Ask AI** (`bin/sencium-ai`, `config/quickshell/ai/`): Multi-turn chat overlay backed by Google Antigravity's `agy` CLI (`antigravity-cli`). Opens as a slanted prompt bar and straightens smoothly into a chamfered conversation plate once a turn starts, with a floating tool bar (Fast/Smart, model picker, Screen capture, Paste, Copy, New) and per-block code copy. On laptops without a hardware Copilot key (`config/xkb/` maps `XF86Assistant` to `F23`), set `ai_shortcut` in `~/.config/sencium/install.conf`.

<details>
<summary>Ask AI keybindings</summary>

| Key | Effect |
| --- | --- |
| `Enter` / `Shift+Enter` | Send or follow up / new line |
| `Tab` | Swap Fast / Smart tier |
| `Ctrl+M` | Pick model for current tier |
| `Ctrl+S` | Attach screen region |
| `Ctrl+V` | Paste text or image |
| `Ctrl+Y` | Copy latest response |
| `Ctrl+N` | New conversation |
| `Up` `Down` | Recall previous prompts |
| `PgUp` `PgDn` | Scroll conversation |
| `Esc` | Back / stop / close |

</details>

---

## System Details

Implementation notes and machine-specific behavior for anyone reviewing or adapting the scripts.

<details>
<summary>Config deployment, panels &amp; input</summary>

- **Symlinks vs. copies:** App configs (`alacritty`, `micro`, `fastfetch`, `zed`, `helium-browser-flags.conf`, `config/xkb/rules/evdev`, `config/xkb/symbols/sencium`) are symlinked into `~/.config/`. Only `config/fish/config.fish` is linked so `fish_variables` and `fisher` files stay untouched. If a target directory already contains extra local files not in the repo, `install.sh` leaves it alone and prints the filenames.
- **KDE, GTK &amp; desktop copies:** `kdeglobals`, `kdedefaults/kdeglobals`, `breezerc`, `ksmserverrc`, `kwinrc`, `plasmarc`, `plasmashellrc`, `ksplashrc`, `kcminputrc`, `krunnerrc`, `plasma-org.kde.plasma.desktop-appletsrc`, `dolphinrc`, `konsolerc`, `kglobalshortcutsrc`, `spectaclerc` (screen recordings include system audio), `gtk-3.0`/`gtk-4.0`, `xsettingsd.conf`, `environment.d/10-bitwarden-ssh-agent.conf`, `.desktop` launchers, `autostart/sencium-music.desktop`, and `icons/helium-browser.png` are copied because Plasma and `kde-gtk-config` atomically replace files on exit. `dolphinstaterc` is seeded once (places panel only) if Dolphin has not written its own state yet.
- **Panels:** `install.sh` stops `plasmashell` before writing `plasma-org.kde.plasma.desktop-appletsrc`, `plasmashellrc`, or `plasmarc`, then restarts it (`--no-restart-plasma` skips panel deployment). The repo stores the `oled` auto-hide layout (`sencium-panel-delay`, 2 s); for `normal`, `install.sh` strips the delay applet and sets `panelVisibility=0`. Placeholders `__SENCIUM_DIR__` and `__SENCIUM_ACTIVITY__` are substituted at deploy time, and `strip_desktop_state` strips per-machine desktop icons and wallpaper state so they do not register as drift.
- **Lockscreen, logout &amp; video wallpaper patches:** `install.sh` overrides Plasma 6.1+ `lockscreen` and `logout` by mirroring `/usr/share/plasma/shells/org.kde.plasma.desktop` into `~/.local/share/plasma/shells/org.kde.plasma.desktop`, and patches `luisbocanegra.smart.video.wallpaper.reborn` locally to suppress frame-0 "No video source" popups and lockscreen D-Bus monitor spawns.
- **Shortcuts &amp; input:** `install.sh` runs `kbuildsycoca6`, restarts `plasma-kglobalaccel`, and registers `ai_shortcut` live over D-Bus. KWin pointer acceleration is set to `flat` per connected pointer device, touchpads get natural scrolling (`0.35` factor default; mice `1.0`), and NumLock is enabled in both SDDM and Plasma (`kcminputrc`).

</details>

<details>
<summary>SDDM login screen, polkit helpers &amp; PAM lockout</summary>

- SDDM runs on Wayland + KWin with the *Sencium* Qt6 theme (`themes/sddm/sencium` &rarr; `/usr/share/sddm/themes/sencium`, configured in `/etc/sddm.conf.d/10-sencium.conf`), matching the Plasma lock screen 1:1 across *Silent*, *Winter*, *Noir*, and *Split*.
- Root-owned polkit helpers authorized for the active local user (polkit still prompts for remote/inactive sessions):
  - `/usr/local/lib/sencium/sencium-login-wallpaper` (`login/org.sencium.login-wallpaper.policy`) writes `theme.conf.user` and extracts an `ffmpeg` `poster.jpg` frame for instant video startup.
  - `/usr/local/lib/sencium/sencium-login-theme` (`login/org.sencium.login-theme.policy`) switches SDDM themes, Sencium lock styles, and mirrors/applies the active cursor theme in `/usr/share/icons`.
- **Progressive PAM lockout:** `login/system-auth` (&rarr; `/etc/pam.d/system-auth`) configures `pam_faillock` across SDDM, KDE lock screen, TTY, and `sudo`: 3 failed attempts &rarr; 30 s, 4th &rarr; 1 min, 5th+ &rarr; 10 min.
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
- `tela-icon-theme` and `miku-cursor-theme` are installed via AUR rather than committed. `volantes_light_cursors` ships pre-rendered (2.8 MB) because its AUR build runs Inkscape without D-Bus and fails on `Gio::DBus::Error`.
- `wallpapers/Static/`, `wallpapers/Dynamic/`, and `wallpapers/Private/` are gitignored; tracked Steam Workshop wallpapers are listed in `wallpapers/workshop.json` and synced automatically by `bin/sencium-workshop sync` and `install.sh`.

</details>

---

## License & Credits

Scripts and configs in this repository are licensed under [GPL-3.0](LICENSE). Vendored widgets, cursors, and lyrics services keep their upstream licenses and attributions: [nothing-kde-widgets](https://github.com/jaxparrow07/nothing-kde-widgets) (jaxparrow07), [poor-nothing-kde-widgets](https://github.com/Letaryat/poor-nothing-kde-widgets) (Letaryat), [plasmusic-toolbar](https://github.com/ccatterina/plasmusic-toolbar) (ccatterina), [volantes-cursors](https://github.com/varlesh/volantes-cursors) (varlesh), and synced lyrics from [LRCLIB](https://lrclib.net).

The `NDot` and `NType82` fonts bundled in the optional vendored Nothing widget copies are trademarks of Nothing Technology Limited and are cleared for private, non-commercial use only. This project is not affiliated with Nothing Technology Limited.
