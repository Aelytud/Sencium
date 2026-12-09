# sencium

Dotfiles for CachyOS + KDE Plasma 6 — a Nothing-inspired, monochrome setup.

```bash
git clone https://git.na-network.com/elia/sencium.git ~/sencium
cd ~/sencium
./install.sh
```

The same command does the first install **and** updates. For a new version
of the dotfiles, this is enough:

```bash
git pull && ./install.sh
```

Every step checks for itself what is already there — packages via
`--needed`, plasmoids via `kpackagetool6 -u`, configs only when they actually
differ. A run with no changes simply reports "nothing to do".

## Commands

| Command | Effect |
| --- | --- |
| `./install.sh` | Installs or updates everything (asks options once up front) |
| `./install.sh status` | Shows differences between repo and system, changes nothing |
| `./install.sh help` | All options |

All setup questions are asked once up front and can also be pre-answered with
flags (`--sys-update`/`--no-sys-update`, `--skip-apps`, `--restart-plasma`/`--no-restart-plasma`,
`--reboot`/`--no-reboot`, `--login-shell`/`--no-login-shell`,
`--update-widgets`, `--rgb`/`--no-rgb`, `--panel normal|oled`). `-y` takes
all defaults without prompting (RGB: off, reboot: off, taskbar: normal).
`./install.sh help` shows everything.

### Machine settings

Questions about the machine rather than the run are asked only once and
remembered in `~/.config/sencium/install.conf` — outside the repo, so every
machine keeps its own answers. Flags update them, `--reconfigure` asks again,
and the file can be edited by hand:

```ini
panel=oled                    # normal = always visible, oled = auto-hide
rgb=no                        # OpenRGB + effects
apps=yes                      # install the desktop applications
ai_shortcut=Meta+A            # optional: key for the AI overlay (see below)
mouse_scroll_factor=1.0       # optional: scroll speed multiplier for mice
touchpad_scroll_factor=0.35   # optional: scroll speed multiplier for touchpads
```

Useful flags: `-n` (dry-run), `--skip-apps`, `--skip-packages` (then runs
entirely without sudo), `--skip-widgets`, `--skip-configs`.

Exit code 0 if everything went fine, 1 on errors. `status` returns 1 as soon
as repo and system differ — like `git diff --exit-code`.

## What gets installed

**Packages** (`paru`) — core tools (alacritty, micro, fastfetch, fish, Nerd
Font, [Geist][5], `wl-clipboard` for pasting images into Claude Code …),
theming (`tela-icon-theme`, `volantes-cursors`, `miku-cursor-theme`, video
wallpaper support) and the applications: Firefox, [Helium][6], Thunderbird,
VS Code, Zed, Antigravity, Claude Code, Obsidian, OnlyOffice, Bitwarden,
Discord, Element, ZapZap, Spotify, Audacity, OBS, Krita, Steam, Modrinth,
Nuvio, FileZilla, NordVPN. OpenRGB only on machines with RGB hardware (see
RGB below).

In Helium the Bitwarden and SponsorBlock extensions install themselves — via
the Chromium policy `ExtensionInstallForcelist`. Like Chromium, Helium reads
policies from `/etc/chromium/policies/managed/`, no manual store visit needed. The update
URL in the policy carries `prodversion` itself: Helium leaves the parameter
out of its update check, and without it Google answers "noupdate" and the
extension would never arrive. Helium also becomes the default browser
(`xdg-settings`/`xdg-mime`, `BrowserApplication` in `kdeglobals`) and
Thunderbird the default mail client (`xdg-mime`, `x-scheme-handler/mailto` +
`message/rfc822`). For NordVPN, `install.sh` adds the user to the `nordvpn`
group and enables `nordvpnd.service` automatically so the GUI works right after
re-login without manual terminal commands.

**Plasma widgets** from `widgets/` — [nothing-kde-widgets][1] (clocks,
battery, date, media, photo, weather), [plasmusic-toolbar][2],
[poor-nothing-kde-widgets][3] (audio, calendar, CPU, RAM, notes) and
`sencium-panel-delay` (keeps the auto-hiding panel visible for 10 s after the
pointer leaves it). Desktop widgets are left machine-local; only the panel
widgets (`plasmusic-toolbar`, `sencium-panel-delay`) are wired into the panel.

**Themes** from `themes/` — Plasma glass theme *SenciumGlass*, Global/Lock/Logout
theme *Sencium Noir* (`sencium.noir.desktop`), SDDM login theme *Sencium Noir*
(`themes/sddm/sencium`), Aurorae window decoration *MoeDark*, splash screen
*quarkssplashdarkerp6*, and colour schemes (*BlackGlass*, *NothingRed*,
*MagmaEmber*, *TokyoNight*, *CatppuccinMocha*, *EverforestDark*, *Mulberry*,
*PaperLight*). *BlackGlass* and Breeze window decorations are active by default;
Konsole uses the bundled *Sencium* profile for MesloLGS Nerd Font.

**Font** — the general UI font is [Geist][5], the system font of Nothing OS 5
(`kdeglobals`: `font`, `menuFont`, `toolBarFont`, `smallestReadableFont`).
MesloLGS Nerd Font stays for `fixed` and the terminal configs — only the
Nerd Font glyphs (Kickoff, prompt, fastfetch) need the icon patches Geist
doesn't have.

**Shell** — fish with the Pure prompt. `config/fish/config.fish` is the
cleaned-up version of the CachyOS shell config (aliases, `!!`/`!$`,
fastfetch as greeting). It gets linked, otherwise a fresh machine would get
CachyOS's default config.

**Pointer acceleration** — off. KDE stores it per device, there's no global
switch on Wayland; so `install.sh` asks KWin for the connected pointers and
sets each one to the *flat* profile. Touchpads also get natural scrolling and a
`0.35` scroll factor, while mice stay at KDE's default `1.0` (both can be
overridden per machine in `~/.config/sencium/install.conf`).

**Login screen** — SDDM with the custom *Sencium Noir* Qt6 theme (Wayland + KWin), matching the lock screen; see below.

**Configs** — see below.

[1]: https://github.com/jaxparrow07/nothing-kde-widgets
[2]: https://github.com/ccatterina/plasmusic-toolbar
[3]: https://github.com/Letaryat/poor-nothing-kde-widgets
[5]: https://vercel.com/font
[6]: https://helium.computer

## How configs are deployed

Two ways, because KDE doesn't behave like a normal program:

**Symlink** (`~/.config/X` → repo) for app configs: `alacritty`, `micro`,
`fastfetch`, `zed` and `helium-browser-flags.conf` (enables
`WaylandUnscaledTouchpadScrolling` so websites scroll at natural speed instead
of Chromium's Wayland overspeed multiplier). Changes to them land in the repo
immediately and show up in `git status` — no copying back needed.

Nothing from the Helium profile (`~/.config/net.imput.helium`) is in the repo
on purpose: it holds cookies, history and logins. What Helium needs in terms
of setup — Bitwarden extension, default browser, a spot in the taskbar — is
set by `install.sh` or the KDE configs.

`install.sh` still sets two things in the profile specifically: the new-tab
background (`wallpapers/Static/crashed-spaceship-dark.jpeg` → `background.jpg`)
and `Ctrl+Shift+L` for Bitwarden's autofill. Bitwarden suggests the key, but
Helium leaves it empty. Because Helium rewrites its `Preferences` on exit,
this only happens while the browser is closed — otherwise it is skipped until
the next run.

A symlink replaces the whole directory. If the live version has files that
are missing from the repo, they'd be gone afterwards — so the script leaves
such a directory alone and names the files instead.

For the same reason the shell comes as a single file instead of a directory:
`~/.config/fish` also holds `fish_variables` and everything `fisher` installs
there. Only `config.fish` gets linked.

fastfetch comes in two sizes, both in the oranges of the RGB magma. Every
new shell greets with `compact.jsonc`: a small braille shark (`shark.txt`,
shaded from the dark tail to the bright head) next to seven labelled lines —
user@host, CPU, kernel, uptime, packages, RAM and main disk. Typing
`fastfetch` shows the full view from `config.jsonc`: the CachyOS logo in
orange next to a tree of modules — system, desktop, hardware, all monitors in
one line. The icons in both
are deliberately classic Font Awesome symbols instead of Material Design
icons: since Nerd Fonts v3 the latter live in their own codepoint range and
render double-width or not at all in many terminals — the old symbols have
existed since Nerd Fonts v1 and reliably fit in one cell.

**Copy** for KDE and GTK files: `kdeglobals`, `breezerc`, `ksmserverrc`, `kwinrc`,
`plasmarc`, `plasmashellrc`, `ksplashrc`, `kcminputrc`, `krunnerrc`, the panel
layout file `plasma-org.kde.plasma.desktop-appletsrc`, `dolphinrc`, `konsolerc`,
`kglobalshortcutsrc`, `gtk-3.0`/`gtk-4.0/settings.ini`, `xsettingsd.conf` and
the Quickshell switcher `.desktop` launchers. Plasma and `kde-gtk-config`
rewrite these files on exit via temp+rename — a symlink would be broken
afterwards.

Special case Dolphin: which side panels are open is stored as a binary blob
in `~/.local/state/dolphinstaterc`, along with window sizes Dolphin keeps
rewriting. Without a default, Dolphin here opens all four docks (folder tree,
places, info, terminal). So `install.sh` sets the state from
`config/kde/dolphinstaterc` (places only) once, as long as Dolphin hasn't
saved its own. After that the file belongs to Dolphin.

There are no backups: the repo is the source of truth, and `install.sh`
overwrites what differs. The one exception is a linked directory with files
the repo doesn't have — it's left alone and the files are named.

### Panels

The panel config isn't swapped under a running `plasmashell`. It keeps its
panels in memory and writes them back on exit — KConfig doesn't replace the
file then, it merges its own entries in. The result would be the new panel
*and* the old ones next to it. So `install.sh` stops `plasmashell` before it
writes `plasma-org.kde.plasma.desktop-appletsrc`, `plasmashellrc` or
`plasmarc`, and starts it again right after. The old panels are gone, the
ones from the repo are there.

Whether `plasmashell` may be touched defaults to yes (`--no-restart-plasma`
turns it off). A no means: the panel config is left out — writing without a
restart would produce exactly the state the detour is meant to prevent.

The repo has one panel at the bottom using the *SenciumGlass* Plasma theme in
two styles (`panel` setting): **normal** keeps it always visible; **oled**
auto-hides it after a 10 s delay via `sencium-panel-delay` (on an OLED a panel
that's always visible would burn in). The repo file is the OLED panel — for
*normal*, `install.sh` drops the delay applet and sets `panelVisibility=0` on
deploy. Contents: Kickoff, icon tasks, `plasmusic-toolbar`,
system tray with clipboard, and 24h clock (`dd.MM.yyyy`) — pinned are System
Settings, Konsole, Dolphin, Zed, Bitwarden, Steam, Discord, Helium and Spotify.

### Random wallpaper

Which wallpaper plays is not in the repo — `bin/sencium-wallpaper` picks it:
one video from `wallpapers/Dynamic/` via *Smart Video Wallpaper Reborn*,
looping, the same on every screen. It only changes by hand. Reboots, logins and
`install.sh` keep it; they only set one if a screen shows nothing from the
repo (`--keep`), for example on a fresh install. To pick one yourself, use
the wallpaper switcher (below).

* Whatever is playing right now doesn't come up again straight away.
* The pick is drawn from the half of the videos that have gone longest
  without a turn (history in `~/.local/state/sencium/wallpaper-history`) —
  so every video comes round in turn, without the order becoming predictable.

If the folder holds no videos, it uses random images from
`wallpapers/Static/`. To switch wallpapers, open the Quickshell switcher
with `Meta+Shift+W` (or `bin/sencium-wallpaper` in a terminal; `-n` only
shows what it would pick).

`wallpapers/Dynamic/` is not in the repo (`.gitignore`) — video files are too
big for git, and `install.sh` does not download any wallpapers automatically.
Drop your own video files into `wallpapers/Dynamic/` or download them via the
Wallpaper Workshop store (`bin/sencium-workshop`). `bin/sencium-video-loop`
can crossfade the start and end of short clips into seamless loops.

### Wallpaper switcher

`Meta+Shift+W` (or "Wallpaper Switcher" in the app menu / KRunner) opens an
overlay with every wallpaper from the repo, built with
[Quickshell](https://quickshell.org/) (`config/quickshell/wallpaper/shell.qml`).
The selected live wallpaper plays right in its tile; the one on the desktop
is marked *Current*.

* **All / Live / Static** — everything, only the videos from
  `wallpapers/Dynamic/` or only the images from `wallpapers/Static/`.
* **Apply to: Desktop / Lock / Both** — *Lock* means lock screen **and** login
  screen, *Both* means all three. The choice is remembered as the default
  (`~/.local/state/sencium/switcher-target`) and can be changed any time.
* Click selects, **double-click applies and closes**.
* **Top bar** — search, the selected wallpaper's name with type, length and
  size (a red dot marks the one in use), favourite, position. **Bottom bar**
  — filters, target, shuffle, store. Both are reachable with `↑` / `↓`.
* Applying plays one of six reveal animations made of pieces (`shaders/`:
  slanted strips, tiles, shards, flipping tiles, sliding strips, falling
  tiles), picked at random and never the same twice in a row. The old
  wallpaper stays visible wherever the new one isn't revealed yet; the desktop
  switches underneath once the reveal covers the screen.

| Key | Effect |
| --- | --- |
| `←` `→` / `A` `D` | glide through wallpapers |
| `↑` `↓` / `W` `S` | jump to top / bottom menu bar |
| `Enter` / `E` | apply and close |
| `Tab` / `1` `2` `3` | All / Live / Static |
| `Shift+Tab` | Desktop → Lock → Both |
| `/` / `Ctrl+F` | filter by name |
| `R` | jump to a random wallpaper |
| `Esc` / `Q` | close |

Built as a centered edge-to-edge slanted parallelogram ribbon with frame-synced
kinetic scrolling, cached JPEG thumbnails and a persistent low-latency live
video preview.

Live wallpapers work on the lock and login screen too: Smart Video Wallpaper
Reborn handles the lock screen and SDDM's *Sencium Noir* theme plays the same
video/image (with an instant `poster.jpg` frame extracted by `ffmpeg`). Updating
`/usr/share/sddm/themes/sencium/` needs root, so `install.sh` installs a small
root-owned helper (`login/sencium-login-wallpaper` → `/usr/local/lib/sencium/`)
and a polkit action (`login/org.sencium.login-wallpaper.policy`) that lets the
logged-in local user run that helper without a password. The helper reads the
file with the caller's own rights, verifies it is a real image or video, and
writes `theme.conf.user`. From a remote or inactive session polkit still asks
for the admin password.

### Wallpaper Workshop (Store)

Open **"Wallpaper Workshop"** from the app menu / KRunner, press `B` in the
wallpaper switcher, or run `bin/sencium-workshop ui`. It is a normal window
(`config/quickshell/workshop/shell.qml` + `bin/sencium-workshop`) in the
colours of the active theme, with two tabs: **Browse** (Wallpaper Engine's
Steam Workshop, video wallpapers only) and **Installed**.

* **Browsing** needs no Steam API key. Sort, period, rating and tag filters
  (`F`) are saved in `~/.config/sencium/workshop.json`.
* **Downloading** needs a Steam account that owns *Wallpaper Engine*: click
  **Sign in** (top right) and scan the QR code with the Steam app, or log in
  in a terminal. Wallpapers already subscribed in Steam can be imported there.
* Select a wallpaper to see its details on the right: **Save to**
  (Auto / Dynamic / Private — Auto sends mature ones to `wallpapers/Private/`),
  **Apply to** (Desktop / Lock / Both), **Seamless loop**, then
  **Download & apply** or **Download**. Installed ones can be applied or deleted.

| Key | Effect |
| --- | --- |
| arrows / `WASD` | move through the grid |
| `Enter` / `E` | download, or apply if installed |
| `Tab` | Browse ↔ Installed |
| `/` | search |
| `F` | filters |
| `Esc` | close filters / quit |

### Theme switcher & AI overlay

All Quickshell overlays share `bin/sencium-switcher` (single-instance toggle):

* **Theme Switcher (`Meta+Shift+T`)** — `config/quickshell/theme/shell.qml` +
  `bin/sencium-theme`: switches full presets or individual Plasma colour
  schemes, icon themes, cursors, window decorations, Alacritty and Micro
  colours.
* **Ask AI (`Copilot` / `F23`)** — `config/quickshell/ai/shell.qml` +
  `bin/sencium-ai`: a Spotlight-style bar for quick answers and small tasks,
  answered by Google Antigravity's CLI (`agy`) in the background. `Enter`
  asks (and follows up), `Tab` switches between a fast and a smart model
  (`Ctrl+M` picks the model for each), `Ctrl+S` attaches a screen region,
  `Ctrl+V` pastes text or an image, `Ctrl+Y` copies the answer, `Ctrl+N`
  starts over, `Esc` stops or closes. The choices live in
  `~/.local/state/sencium/ai.json`. Experimental look: the screen behind the
  bar becomes a field of ASCII glyphs (`asciifield.frag`) that speeds up while
  the AI works and rings out when an answer lands, a spinning ASCII donut
  stands in for thinking, and streamed text resolves out of glyph noise.
  `config/xkb/` maps the hardware Copilot key to `F23`. Machines without a
  Copilot key set `ai_shortcut` in `~/.config/sencium/install.conf` (KDE
  notation, e.g. `Meta+A` or `Launch (1)`); `install.sh` binds it instead of
  `F23` and takes it away from whatever action held it before. This stays
  local and never lands in the repo.

### NumLock

NumLock is on from the login screen onwards: `/etc/sddm.conf.d/10-sencium.conf`
sets `Numlock=on` for SDDM, and `kcminputrc` (`[Keyboard] NumLock=0`) keeps it
on in the Plasma session.

### RGB

Optional — off by default (`install.sh` asks up front, or pass `--rgb` to
enable it). `--no-rgb` switches it off and removes an existing setup (services,
udev rule, `/usr/local/lib/sencium/rgb`, launchers); the packages stay,
`paru -Rns openrgb python-evdev` removes them if needed.

OpenRGB's own system service (`openrgb.service`, runs as root) owns the
devices — RAM, GPU, mainboard, the Commander Core with pump and fans, the
K60 keyboard and the Kone Aimo mouse. On top of it `rgb/sencium-rgbd` renders
the effects, about 30 frames a second:

* **RGB Magma** — fine, lively noise in orange tones: every LED its own
  shade between deep and bright orange, shifting in place. Every key press
  glows up and sends one soft ring out from the key, each press in a slightly
  different orange.
* **RGB Off** — everything dark.

Switch presets by typing `rgb` in KRunner, or with `bin/sencium-rgb magma|off`.
The choice survives reboots.

The key-press rings need raw keyboard events. That's why `sencium-rgbd` is a
system service with a throwaway user (`DynamicUser`) in the `input` group —
your own user stays out of it, so programs in the desktop session can't read
keystrokes. OpenRGB's udev rules would hand the K60's keystrokes to the
logged-in user anyway (they tag the whole USB device); `install.sh` takes
that back for keyboards with `rgb/72-sencium-keyboard-privacy.rules` — OpenRGB
runs as root and doesn't need it. The service may only talk to localhost, uses nothing but the
key's position and stores nothing. It runs from a root-owned copy under
`/usr/local/lib/sencium/rgb`, so nothing in your home can change its code;
`install.sh` updates that copy when the repo changes.

Suspend resets the USB devices, and they drop out of direct mode while OpenRGB
keeps sending them colours. So `rgb/sencium-rgb-resume.service` restarts OpenRGB
after every wake-up — the lights are back after the same 10 to 20 seconds of
device detection as at boot. In OpenRGB's log, `recv_select failed receiving
magic` is harmless: it only means a client disconnected, as `sencium-rgbd` does
while the device list is still growing.

The Commander Core can't tell which fans are attached, so the effect sets all
six fan headers to the maximum of 34 LEDs: fans with fewer LEDs just use the
first ones, empty headers ignore the data. These LEDs run strong on green, so
the oranges carry far less green than on a screen.

### Global shortcuts

`kglobalshortcutsrc` belongs to `kglobalaccel` — just like `plasmashell` with
the panels, the service keeps the shortcuts in memory, so simply overwriting
the file isn't enough (e.g. `Meta+V` for the clipboard history otherwise
stayed stuck on the old state). So `install.sh` restarts
`plasma-kglobalaccel` after writing via `systemctl --user try-restart`; if
that doesn't work, only logging out and in helps — hence `NEEDS_RELOGIN`
here too.

`Meta+V` additionally needs the clipboard applet in the system tray: in
Plasma 6 it provides the clipboard history, without it the shortcut has
nothing to open.

### Path placeholders

The panel config and the `.desktop` launchers contain repo paths. The repo holds
`__SENCIUM_DIR__` instead; on deploy the real repo path goes in, so the repo
also works under a different path or user name.

Likewise the panel config holds `__SENCIUM_ACTIVITY__` instead of the
activity ID. Plasma rolls the ID anew on every install; a hard-coded ID never
matches on a fresh machine, and Plasma then creates empty desktops instead of
the ones from the repo.

## Login screen

The login screen at boot is SDDM running on Wayland + KWin with the custom
*Sencium Noir* Qt6 theme (`themes/sddm/sencium` → `/usr/share/sddm/themes/sencium`,
configured via `/etc/sddm.conf.d/10-sencium.conf`), visually matching the
*Sencium Noir* Plasma lock screen (`themes/look-and-feel/sencium.noir.desktop`).
Default background is `themes/sddm/sencium/backgrounds/smoky.jpg`; picking a
wallpaper in the switcher updates both lock and login screens in sync.

The cursor theme lives in `~/.icons`, out of the greeter's reach, so
`install.sh` copies it to `/usr/share/icons` as well.

**Careful, this is a system change.** `install.sh` enables `sddm.service`
automatically (needs root, skipped with `--skip-packages`). If `sddm` can't be
enabled, the previous display manager is restored immediately.

## SSH keys from Bitwarden

The SSH agent comes from Bitwarden Desktop, so there are no private keys on
disk. The script wires up the socket `~/.bitwarden-ssh-agent.sock` in these
places:

| Place | covers |
| --- | --- |
| `config/environment.d/10-bitwarden-ssh-agent.conf` | systemd user session → all GUI programs, IDEs, git tools |
| `~/.ssh/config` → `IdentityAgent` | ssh and git, independent of environment variables |

The shell stays untouched — `ssh` reads `IdentityAgent` from its config, no
`SSH_AUTH_SOCK` is needed in the terminal for that.

The `~/.ssh/config` entry sits in a marker block at the end of the file; your
own `Host` entries above stay untouched and still win, because ssh takes the
first match per option.

**Once, by hand** (only possible via the GUI; `data.json` is the encrypted
vault and isn't touched by the script):

1. Bitwarden → Settings → **Enable SSH agent**
2. Create or import the SSH key as an item of type *SSH key* in the vault

The script sets up the autostart; Bitwarden's *start on login* switch writes
the same file and can stay checked.

Then check: `ssh-add -l` must show the keys from the vault.
`./install.sh status` reports whether socket and config entry are in place.

## Updating third-party widgets

The three widget repos are **vendored** in `widgets/` — i.e. as normal files
without their own `.git`, so a plain clone contains everything. The upstream
URLs are in `widgets/upstream.tsv`.

`--update-widgets` pulls fresh states from upstream before installing
(default: off). The new files land in the working tree — so check
`git status` afterwards and commit if it looks right.

## Not in the repo

* **Icon themes** (Tela-black ~107 MB, Flat-Remix ~1.8 GB) come from the AUR
  instead of a blob in the repo. Flat-Remix is currently not in use and isn't
  installed.
* **Miku cursor** via AUR (`miku-cursor-theme`).
* **Wallpaper videos** (`wallpapers/Dynamic/`) — too big for git; add your own
  or fetch them via the Wallpaper Workshop store.
* Everything machine-specific: Wi-Fi profiles, accounts, caches, `kwalletrc`.

The active cursor `volantes_light_cursors`, on the other hand, ships
pre-rendered in the repo (2.8 MB): its AUR build renders the cursors with
Inkscape and dies without a D-Bus session on a `Gio::DBus::Error`.

## By hand after the first run

* Log out and back in once — colour scheme, cursor and window decoration
  only fully apply then.
* Weather widget: set the location in the widget settings.
* NordVPN, Bitwarden, Spotify & co. want a login.
