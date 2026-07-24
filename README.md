# sencium

Dotfiles + install script for **CachyOS + KDE Plasma**.

```
   ███████╗███████╗███████╗███████╗███╗   ██╗ ██████╗██╗██╗   ██╗███╗   ███╗
   ██╔════╝██╔════╝██╔════╝██╔════╝████╗  ██║██╔════╝██║██║   ██║████╗ ████║
   █████╗  ███████╗███████╗█████╗  ██╔██╗ ██║██║     ██║██║   ██║██╔████╔██║
   ██╔══╝  ╚════██║╚════██║██╔══╝  ██║╚██╗██║██║     ██║██║   ██║██║╚██╔╝██║
   ███████╗███████║███████║███████╗██║ ╚████║╚██████╗██║╚██████╔╝██║ ╚═╝ ██║
   ╚══════╝╚══════╝╚══════╝╚══════╝╚═╝  ╚═══╝ ╚═════╝╚═╝ ╚═════╝ ╚═╝     ╚═╝
```

## Usage

```bash
git clone <repo-url> && cd sencium
./install.sh
```

One command for install *and* update: `./install.sh` always runs all setup
modules, each one checking for itself what's already there (package
installed? cursor already set? widget already on the desktop?) and skipping
or updating accordingly — no mode menu needed.

**Answer a handful of questions up front, then walk away.** Everything
interactive — system update yes/no, which apps to install, default browser,
extra optional widgets, reboot-at-end yes/no — is asked once at the very
start (in `questions.sh`). After that the whole run is unattended: no prompt
ever interrupts it again. The typical fresh-install flow is: install CachyOS,
clone this repo, `./install.sh`, pick your apps, walk away — come back to a
ready desktop, tweak widget positions to taste, done.

```bash
./install.sh backup     # save the current configuration into the repo
./install.sh restore    # restore the configuration from the repo
```

At the end of every run there's a summary: real errors/warnings first, then
the (few) steps that genuinely only work by hand for KDE-technical reasons
(see *Known Limitations*). Everything else — color scheme, cursor, icon
theme, desktop effects, the top-bar+dock panel layout, placing widgets on the
desktop, wallpaper, lock/login screen — happens automatically, no clicking
through System Settings required.

## Structure

```
install.sh                  Entry point: setup (default) · backup · restore
lib/banner.sh               Startup banner (dot matrix, Nothing-glyph style)
lib/ui.sh                   Logging, gum wrapper, package/plasmoid install,
                             Plasma Scripting helper (add_desktop_widget)
modules/questions.sh        ALL interactive prompts, collected up front
modules/setup/00-aur-helper.sh      bootstrap paru, optional system update
modules/setup/10-apps.sh            install the apps chosen in questions.sh
modules/setup/20-kde-theme.sh       cursor, font, icons, color scheme (auto-applied)
modules/setup/25-panel-layout.sh    top bar + floating dock + Panel Colorizer pills (always applied)
modules/setup/30-widgets-effects.sh plasmoids + KWin effects (auto-enabled)
modules/setup/35-own-widgets.sh     custom widgets from widgets/ (auto-placed on desktop)
modules/setup/40-fastfetch.sh       fastfetch + Hack Nerd Font + Konsole profile
modules/setup/50-wallpaper-manager.sh   wallpaper + slideshow + lock/login screen, automatic
modules/setup/60-dotfiles-link.sh   stow linking
modules/backup.sh · modules/restore.sh
config/fastfetch/…          fastfetch config + dot-matrix "C" logo (logo.txt)
config/panel-colorizer/…    Panel Colorizer "Rounded Widgets Floating" preset
config/<package>/.config/…  dotfiles in stow structure
widgets/<name>/              custom plasmoids (Nothing style)
```

## Design references

**Primary** (screenshots / fastfetch snippet in them):

| | Reference | Implementation |
|---|---|---|
| Global Theme | Letterbox | Breeze as a base + `NothingApprox` color scheme |
| Icons | Glyphfy | Yet Another Monochrome Icon Set |
| Cursor | We10XOS 24px | `xcursor-we10xos`, applied automatically |
| Font | Hack 18pt | `ttf-hack` |
| Terminal | Konsole | — |

**Additional** (NothingOS-inspired setup, r/unixporn): [nothing-kde-widgets](https://github.com/jaxparrow07/nothing-kde-widgets) (8 widgets: clocks, date, media, photo, weather, battery), [poor-nothing-kde-widgets](https://github.com/Letaryat/poor-nothing-kde-widgets) (5 widgets: calendar, notes, CPU, RAM, audio), Geometry Change, Rounded Corners, Fastfetch based on [LierB](https://github.com/LierB/fastfetch/tree/master/presets).

## Widget inventory

**nothing-kde-widgets** (jaxparrow07) — 8 packages, variants switchable in the widget settings:

| Package | Variants |
|---|---|
| `clock-analog` | Modern · Swiss |
| `clock-digital` | Pill · Square · World Clock 1/2 |
| `clock-digital-large` | Serif · Sharp |
| `date` | 1 |
| `battery` | 1 (+ Bluetooth devices) |
| `weather` | Rect 1/2 · Square 1/2 · Circle 1/2/3 · Grid |
| `media` | Page 1/2 |
| `photo` | Pill · Square |

**poor-nothing-kde-widgets** (Letaryat) — 5: calendar · notes · CPU · RAM · audio switcher

**sencium** (custom, in `widgets/`):

| Widget | Purpose |
|---|---|
| `Nothing Disk` | Usage of a mount point as a dot matrix, mount point configurable |
| `Nothing Network` | Down/up throughput, two stacked matrices, auto-scaling |

Both in the same style as CPU/RAM from poor-nothing-kde-widgets: `ndot` font, `#1a1a1a` pill, dot-matrix canvas.
The `ndot` font belongs to Nothing Technology Limited (private use only) and is
therefore **not** shipped — it's fetched from the upstream repo at install time.

Of these 13 third-party widgets, only a curated starter set gets auto-placed
on the desktop (weather, date, battery, media, RAM, CPU) — the rest are still
installed and available via right-click → Add Widgets, just not placed
automatically, to avoid dumping over a dozen unconfigured widgets on a fresh
desktop at once.

## Known limitations

Everything here requires GHNS ("Get New Stuff", KDE's store integration) —
that speaks its own `kns://` protocol to store.kde.org/kde-look.org and can't
be automated via pacman/AUR. Apart from these points, setup runs completely
without manual steps.

1. **The `NothingApprox` color scheme is an approximation.** No official Nothing OS hex value is publicly documented; the red tone (`#D1402A`) is visually derived. Adjust further: System Settings → Colors → Edit Scheme.
2. **Merging Breeze + Iridescent Round** is a pure GUI step in the Global Theme editor.
3. **The top panel bar is rebuilt from scratch, not fetched.** The reference look (Kickoff + App Menu + centered clock + system tray on top, floating dock at the bottom) comes from the KDE Store theme *"Nothing"* by jomada, which is GHNS-only (with its own color scheme/cursor `WhiteSur-cursors`/Aurorae decoration/wallpapers as KNS dependencies). Rather than depend on that, `25-panel-layout.sh` reconstructs just its panel layout via Plasma Scripting — no GHNS needed. This runs automatically (it replaces existing panels, which on a fresh install is only the default bottom bar). If you ever want the *full* theme (window decoration etc.), it's still: System Settings → Global Theme → Get New Stuff → search "Nothing".
4. **Nothing packages use relative symlinks** to `1-common/` (fonts, `NothingColors.qml`) that point outside the package folder. The installer dereferences them before `kpackagetool6` — otherwise fonts and colors would be dead after installation.

## Technical decisions

- **KDE configs are copied, not stowed.** Plasma writes `kwinrc`/`kdeglobals` itself at runtime and replaces the file while doing so — a symlink into the repo would either get overwritten or silently change the repo. Only `fish`/`fastfetch` go through stow.
- **On a normal setup run, a stow conflict in $HOME is kept as-is, not overwritten.** A fresh install has an empty $HOME so this never triggers; on a re-run it means there's a real, presumably customized file there — so it's left alone, no prompt. `restore.sh` is the exception: it already asks up front whether to overwrite, so it forces the replacement (with a `.bak`) via `SENCIUM_FORCE_STOW=1`.
- **Plasmoid installation searches generically for `metadata.json`,** instead of assuming a path: the two Nothing repos use different layouts (`packages/*/` vs. `widgets/*/`).
- **No `set -e` in the installer.** Modules get sourced; a missing optional AUR package shouldn't abort the run. Errors are handled and collected per step.
- **`paru -Syu` instead of `pacman -Sy`.** A plain `-Sy` leads to partial upgrades on Arch. If it fails (e.g. a stale mirror 404), one automatic retry with a forced full resync (`-Syyu`) follows before giving up.
- **Package existence is checked before installing,** so a renamed AUR package only produces a warning.
- **Backup compares resolved paths instead of checking `-L`.** stow uses directory folding: with an empty target, the whole directory gets linked (`~/.config/fish` → repo), so the file inside it is *not* a symlink itself. An `-L` test on the file never triggers, and `cp` would fail with *"are the same file"*.
- **The color scheme is rewritten every run (with a `.bak`).** It's version-controlled and applying it is the whole point of the theme module, so there's no prompt — any previous version is kept as `NothingApprox.colors.bak` for recovery.
- **The Panel Colorizer "floating pill" styling is best-effort and untested from the installer.** The base panel structure (top bar + dock) is applied reliably first; the pill styling is then added on top by injecting the shipped "Rounded Widgets Floating" preset into a Panel Colorizer widget via Plasma Scripting. If it doesn't take, the base panels still stand and it's a one-click fix (Panel Colorizer → Presets). Verify on screen after a run.
- **Widget icons use Freedesktop names** (`drive-harddisk`, `network-wired`) instead of a bundled `icon.png` — this way they adapt to the active icon theme.
- **Arithmetic as `x=$((x+1))`,** not `((x++))`: the latter returns exit code 1 when the variable was previously 0, which can corrupt `&&` chains and module return values.
- **Desktop widgets and KWin effects are enabled via Plasma Scripting / `kwriteconfig6` + a live reconfigure,** not left as "please enable this in System Settings" — falling back to a manual note only if the automated attempt actually fails.
- **The SDDM login screen background is copied to `/usr/share/backgrounds/`** rather than pointed straight at a file under `$HOME` — `$HOME` is typically mode 700, which blocks the sddm system user from reading anything under it regardless of the file's own permissions.

## Tested

No automated test run (no CI, no mocked system commands) — but all scripts
are `bash -n`-checked, and the underlying system calls
(`kwriteconfig6`/`kreadconfig6`, `qdbus6 ... reconfigure`, Plasma Scripting via
`org.kde.PlasmaShell.evaluateScript`, nested `--group` paths) were each
verified live against a running CachyOS/Plasma 6 session before going into
the script. A real end-to-end run of `./install.sh` is still outstanding —
if in doubt, run it against a test VM first rather than the main machine.

## Verified packages

`xcursor-we10xos` · `ttf-hack` · `plasma6-applets-plasmusic-toolbar` · `plasma6-applets-panel-colorizer` · `plasma6-applets-window-title` · `plasma6-applets-arch-update-notifier` · `plasma6-applets-fokus` · `plasma6-applets-wallpaper-effects` · `plasma6-applets-panon` · `plasma6-wallpapers-blurredwallpaper` · `plasma6-kde_controlcentre` · `kde-material-you-colors` · `kwin-effect-rounded-corners` · `kwin-effects-geometry-change` · `kwin-effects-kinetic`

Additionally checked live against the actual repos/AUR (package name exists,
preferred source chosen where several were available — official repo before
AUR, AUR before `-bin`, `-bin` only where it was the sole or clearly more
current option): `antigravity` · `claude-code` · `zapzap` · `lmstudio-bin` ·
`modrinth-app` (official CachyOS repo, not AUR) · `curseforge` ·
`onlyoffice-bin` · `openrgb` · `bitwarden` · `cura-bin` · `obsidian`
(official `extra` repo) · `filezilla` · `audacity` · `proton-vpn-gtk-app`
(official `extra` repo, not `protonvpn-*`) · `mullvad-vpn-bin` ·
`nordvpn-bin` · `thunderbird` · `betterbird-bin` · `mailspring` · `geary`.

Widget list curated from [awesome-kde](https://github.com/shvedes/awesome-kde).
