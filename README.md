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
| `./install.sh` | Installs or updates everything |
| `./install.sh status` | Shows differences between repo and system, changes nothing |
| `./install.sh save` | Pulls the current system state back into the repo |
| `./install.sh help` | All options |

Runs unattended, no questions — except one: whether to reboot at the end
(default: no). Everything else runs with a sensible default (system update
first, fish as login shell, plasmashell restart, repo state of the widgets
instead of an upstream sync), but can still be changed up front with a flag
(`--sys-update`/`--no-sys-update`, `--restart-plasma`/`--no-restart-plasma`,
`--reboot`/`--no-reboot`, `--login-shell`/`--no-login-shell`,
`--update-widgets`). `-y` takes the default for the reboot question too.
`./install.sh help` shows everything.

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
Discord, Element, ZapZap, Spotify, Audacity, OBS, Krita, OpenRGB (see RGB
below), Steam, Modrinth, Nuvio, FileZilla, NordVPN.

In Helium the Bitwarden extension installs itself — via the Chromium policy
`ExtensionInstallForcelist`. Like Chromium, Helium reads policies from
`/etc/chromium/policies/managed/`, no manual store visit needed. The update
URL in the policy carries `prodversion` itself: Helium leaves the parameter
out of its update check, and without it Google answers "noupdate" and the
extension would never arrive. Helium also becomes the default browser
(`xdg-settings`/`xdg-mime`, `BrowserApplication` in `kdeglobals`) and
Thunderbird the default mail client (`xdg-mime`, `x-scheme-handler/mailto` +
`message/rfc822`).

**Plasma widgets** from `widgets/` — [nothing-kde-widgets][1] (clocks,
battery, date, media, photo, weather), [plasmusic-toolbar][2] and
[poor-nothing-kde-widgets][3] (audio, calendar, CPU, RAM, notes). They are
only installed — the script puts none on the desktop. `save` deliberately
leaves desktop widgets out, so none ends up on every machine through the repo
after all; the ones used in the panel (plasmusic-toolbar) of course stay.

**Themes** from `themes/` — Aurorae window decoration *MoeDark*, splash
screen *quarkssplashdarkerp6*, colour schemes *BlackGlass* and *Mulberry*.
*BlackGlass* is active in Plasma; Konsole only uses the bundled *Sencium*
profile for the font (MesloLGS Nerd Font), without a colour scheme of its
own. *Mulberry* ships as a Plasma scheme but isn't selected. *MoeDark* ships
and is installed too, but the active window decoration is Breeze (`kwinrc`)
— if you want *MoeDark*, pick it by hand in System Settings under Window
Decorations.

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
sets each one to the *flat* profile.

**Login screen** — SDDM with the theme `silent` ([SilentSDDM][4]), see below.

**Configs** — see below.

[1]: https://github.com/jaxparrow07/nothing-kde-widgets
[2]: https://github.com/ccatterina/plasmusic-toolbar
[3]: https://github.com/Letaryat/poor-nothing-kde-widgets
[4]: https://github.com/uiriansan/SilentSDDM
[5]: https://vercel.com/font
[6]: https://helium.computer

## How configs are deployed

Two ways, because KDE doesn't behave like a normal program:

**Symlink** (`~/.config/X` → repo) for app configs: `alacritty`, `micro`,
`fastfetch` and `zed`. Changes to them land in the repo immediately and show
up in `git status` — no copying back needed.

Nothing from the Helium profile (`~/.config/net.imput.helium`) is in the repo
on purpose: it holds cookies, history and logins. What Helium needs in terms
of setup — Bitwarden extension, default browser, a spot in the taskbar — is
set by `install.sh` or the KDE configs.

`install.sh` still sets two things in the profile specifically: the new-tab
background (`wallpapers/Static/cubes-teal-magenta.jpg` → `background.jpg`)
and `Ctrl+Shift+L` for Bitwarden's autofill. Bitwarden suggests the key, but
Helium leaves it empty. Because Helium rewrites its `Preferences` on exit,
this only happens while the browser is closed — otherwise there's a warning
and the next run catches up. `save` pulls a changed background back into the
repo.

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

**Copy** for KDE and GTK files: `kdeglobals`, `kwinrc`, `plasmarc`,
`plasmashellrc`, `ksplashrc`, `kcminputrc`, the panel layout file
`plasma-org.kde.plasma.desktop-appletsrc`, `dolphinrc`, `konsolerc`,
`kglobalshortcutsrc`, `kscreenlockerrc`, `gtk-3.0`/`gtk-4.0/settings.ini`,
`xsettingsd.conf`, `autostart/bitwarden.desktop` and the wallpaper launchers.
Plasma and `kde-gtk-config` rewrite these files on exit via temp+rename — a
symlink would be broken afterwards. So the way back is explicit:

```bash
./install.sh save   # system → repo
git diff            # review
git commit -am "…"
```

Special case Dolphin: which side panels are open is stored as a binary blob
in `~/.local/state/dolphinstaterc`, along with window sizes Dolphin keeps
rewriting. Without a default, Dolphin here opens all four docks (folder tree,
places, info, terminal). So `install.sh` sets the state from
`config/kde/dolphinstaterc` (places only) once, as long as Dolphin hasn't
saved its own. After that the file belongs to Dolphin.

There are no backups: the repo is the source of truth, and `install.sh`
overwrites what differs. If the system holds changes you want to keep, run
`./install.sh save` first. The one exception is a linked directory with files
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

The repo has one panel at the bottom (Kickoff, icon tasks, plasmusic-toolbar,
system tray with clipboard, clock in 24h format — pinned are System
Settings, Konsole, Dolphin, Zed, Bitwarden, Steam, Discord, Helium and
Spotify). Pull the current state from the system into the repo:
`./install.sh save`.

### Random wallpaper

Which wallpaper plays is not in the repo — `bin/sencium-wallpaper` picks it:
one video from `wallpapers/Dynamic/` via *Smart Video Wallpaper Reborn*,
looping, the same on every screen. It only changes by hand. Reboots, logins and
`install.sh` keep it; they only set one if a screen has none of the videos
(`--keep`), for example on a fresh install.

* Whatever is playing right now doesn't come up again straight away.
* The pick is drawn from the half of the videos that have gone longest
  without a turn (history in `~/.local/state/sencium/wallpaper-history`) —
  so every video comes round in turn, without the order becoming predictable.

If the folder holds no videos, it uses random images from
`wallpapers/Static/`. To shuffle by hand: "Shuffle Wallpaper" in the app
menu or KRunner (also found via `wp`), or `bin/sencium-wallpaper` in the
terminal (`-n` only shows what it would pick).

`wallpapers/Dynamic/` is not in the repo (`.gitignore`) — the videos are too
big for git and have to be copied there by hand on a new machine. `save`
leaves out the desktops' wallpaper settings, otherwise every shuffle would put
a different video into the diff.

### NumLock

NumLock is on from the login screen onwards. The session takes it from
`kcminputrc` (`[Keyboard] NumLock=0`). The login screen is a separate KWin
running as the `sddm` user, so `install.sh` sets the same key in
`/var/lib/sddm/.config/kcminputrc`, plus `Numlock=on` in the SDDM config for an
X11 greeter. A running session doesn't pick up a change to the key: it takes
effect at the next login.

### RGB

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

`plasmarc`, the panel config and the wallpaper launchers contain repo paths.
The repo holds `__SENCIUM_DIR__` instead; on deploy the real repo path goes
in, on `save` it's replaced back. That way the repo also works under a
different path or user name.

Likewise the panel config holds `__SENCIUM_ACTIVITY__` instead of the
activity ID. Plasma rolls the ID anew on every install; a hard-coded ID never
matches on a fresh machine, and Plasma then creates empty desktops instead of
the ones from the repo.

## Login screen

`themes/sddm/silent` is [SilentSDDM][4], preset *default*, vendored from the
upstream repo — but trimmed to exactly that one preset: of the 16 bundled
colour variants only `configs/default.conf` is included, of the backgrounds
only `smoky.jpg` (+ `default.jpg` as fallback in case the first image doesn't
load), none of the three video presets (`ken.mp4`, `rei.mp4`, `silvia.mp4`).
That turns 42 MB of upstream repo into 2.9 MB in the repo. `components/`,
`icons/` and `fonts/` (Red Hat Display) are included in full, the theme needs
them regardless of the chosen preset.

Unlike the previous theme, SilentSDDM doesn't load its font from its own
folder but by the font name `RedHatDisplay` — SDDM runs without a user
session and can't reach `~/.local/share/fonts`. So `install.sh` additionally
copies `themes/sddm/silent/fonts/` to `/usr/share/fonts/sencium-sddm/` and
rebuilds the font cache.

To use a different preset: adjust `metadata.desktop` in the theme folder
(`ConfigFile=configs/…`) and put the desired `.conf` from the
[upstream repo][4] into `themes/sddm/silent/configs/` — background and fonts
are already there.

**Careful, this is a system change.** Plasma 6.7 ships `plasma-login-manager`,
which knows no SDDM themes. So `install.sh` installs SDDM, puts theme and
fonts under `/usr/share/`, writes `/etc/sddm.conf.d/10-sencium.conf` (theme
selection plus `InputMethod=qtvirtualkeyboard`, without which the theme's
virtual keyboard can't find its style) and switches the login manager without
asking — without the switch the theme would have no effect. Together with the
Bitwarden extension policy (see above) these are the only steps outside
`$HOME`; both need root and stay off with `--skip-packages`. If SDDM can't be
enabled, `plasmalogin` is restored immediately.

The lock screen (lock/sleep, a different QML system than the SDDM greeter)
shows the same background as the login screen — `config/kde/kscreenlockerrc`
points to `smoky.jpg` from the theme so both match. The rest of the look
(clock, password field) stays Plasma default; that would have to be rebuilt in
Plasma's own look-and-feel format — the SDDM theme's QML can't be reused
directly.

Preview it without switching anything:

```bash
sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/silent
```

Back to the KDE greeter:

```bash
sudo systemctl disable sddm && sudo systemctl enable plasmalogin
```

If no login screen appears at all after a reboot: switch to a TTY with
`Ctrl+Alt+F2` and run the command above.

## SSH keys from Bitwarden

The SSH agent comes from Bitwarden Desktop, so there are no private keys on
disk. The script wires up the socket `~/.bitwarden-ssh-agent.sock` in these
places:

| Place | covers |
| --- | --- |
| `config/environment.d/10-bitwarden-ssh-agent.conf` | systemd user session → all GUI programs, IDEs, git tools |
| `~/.ssh/config` → `IdentityAgent` | ssh and git, independent of environment variables |
| `config/autostart/bitwarden.desktop` | starts Bitwarden at login — without the running app there's no socket at all |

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
* **Wallpaper videos** (`wallpapers/Dynamic/`) — too big for git.
* Everything machine-specific: Wi-Fi profiles, accounts, caches, `kwalletrc`.

The active cursor `volantes_light_cursors`, on the other hand, ships
pre-rendered in the repo (2.8 MB): its AUR build renders the cursors with
Inkscape and dies without a D-Bus session on a `Gio::DBus::Error`.

## Planned

Wallpaper/config/theme switcher with [Quickshell](https://quickshell.outfoxxed.me/).
Still open, so no structure for it in the repo yet — just a reminder here.

## By hand after the first run

* Log out and back in once — colour scheme, cursor and window decoration
  only fully apply then.
* Weather widget: set the location in the widget settings.
* NordVPN, Bitwarden, Spotify & co. want a login.
