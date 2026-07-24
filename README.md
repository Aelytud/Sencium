# sencium

Dotfiles + install script for **CachyOS + KDE Plasma**.

```
   ███████╗███████╗███╗   ██╗ ██████╗██╗██╗   ██╗███╗   ███╗
   ██╔════╝██╔════╝████╗  ██║██╔════╝██║██║   ██║████╗ ████║
   ███████╗█████╗  ██╔██╗ ██║██║     ██║██║   ██║██╔████╔██║
   ╚════██║██╔══╝  ██║╚██╗██║██║     ██║██║   ██║██║╚██╔╝██║
   ███████║███████╗██║ ╚████║╚██████╗██║╚██████╔╝██║ ╚═╝ ██║
   ╚══════╝╚══════╝╚═╝  ╚═══╝ ╚═════╝╚═╝ ╚═════╝ ╚═╝     ╚═╝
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

Inspired by the r/unixporn [NothingOS KDE post](https://www.reddit.com/r/unixporn/comments/1uqr3ju/kde_plasma_nothingos_inspired_desktop/). Monochrome (black/white/grey) with color only where it carries meaning — the window control buttons, fastfetch section headers, semantic status colors.

| Piece | Implementation | Applied |
|---|---|---|
| Color scheme | `NothingApprox` — monochrome, grey accents, semantic colors kept | automatic |
| Icons | Yet Another Monochrome Icon Set | automatic |
| Cursor | Quintom (Snow) by Burning_Cube — `quintom-cursor-theme-git` | automatic |
| Window decoration | "Nothing" Aurorae by jomada (colored buttons) — KDE Store via OCS | automatic |
| Splash screen | "Quarks Splash Darker" by ranjith — KDE Store via OCS | automatic |
| Font | Hack Nerd Font — `ttf-hack-nerd` | automatic |
| Terminal | Konsole (Hack Nerd Font profile) | automatic |
| Top panel | rebuilt via Plasma Scripting (launcher w/ CachyOS logo, window title, PlasMusic, pager, tray) + Panel Colorizer pills | automatic |
| Login (SDDM) | Breeze + dark wallpaper, forced via `/etc/sddm.conf.d/` | automatic |

**Widgets & effects**: [nothing-kde-widgets](https://github.com/jaxparrow07/nothing-kde-widgets) (jaxparrow07), [poor-nothing-kde-widgets](https://github.com/Letaryat/poor-nothing-kde-widgets) (Letaryat), Geometry Change, Rounded Corners, Kinetic. Fastfetch based on [LierB](https://github.com/LierB/fastfetch/tree/master/presets)'s "Groups" preset with a custom dot-matrix logo.

Several of these (Aurorae, splash) live only on the KDE Store, whose in-app "Get New Stuff" (GHNS) can't be scripted — but their files are plain downloads, so sencium fetches them at install time via the OCS API (see `fetch_kde_store_tarball` in `lib/ui.sh`). No GHNS needed.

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

These widgets are **installed but not auto-placed** on the desktop — an
automatic arrangement always looks messy, so they're added and arranged by
hand (right-click Desktop → Add Widgets). Everything else in the setup is
automatic; the desktop widget layout is the one deliberately-manual part.

## Known limitations

KDE Store items (Aurorae, splash) would normally need GHNS ("Get New Stuff"),
which can't be scripted — but sencium works around that by downloading them via
the OCS API at install time, so they're automated too. What genuinely can't be
fully guaranteed from the installer:

1. **The top panel layout and Panel Colorizer styling are applied via Plasma Scripting and can't be verified headless.** The base structure (top bar + floating dock) is reliable; the floating-pill styling is best-effort. Verify on screen after a run — if the pills don't show, it's a one-click fix (Panel Colorizer → Presets). The panel layout replaces existing panels (on a fresh install, only the default bottom bar).
2. **The `NothingApprox` color scheme is an approximation.** No official Nothing OS hex value is publicly documented — it's a monochrome scheme with grey accents, tuned by eye. Adjust: System Settings → Colors → Edit Scheme.
3. **Store fetches depend on the network** and on the KDE Store staying up. If a fetch fails, the setup falls back to a manual "Get New Stuff" note for that one piece and carries on.
4. **Nothing widget packages use relative symlinks** to `1-common/` (fonts, `NothingColors.qml`) that point outside the package folder. The installer dereferences them before `kpackagetool6` — otherwise fonts and colors would be dead after installation.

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

`quintom-cursor-theme-git` · `ttf-hack-nerd` · `plasma6-applets-plasmusic-toolbar` · `plasma6-applets-panel-colorizer` · `plasma6-applets-window-title` · `plasma6-applets-arch-update-notifier` · `plasma6-applets-fokus` · `plasma6-applets-wallpaper-effects` · `plasma6-applets-panon` · `plasma6-wallpapers-blurredwallpaper` · `plasma6-kde_controlcentre` · `kde-material-you-colors` · `kwin-effect-rounded-corners` · `kwin-effects-geometry-change` · `kwin-effects-kinetic`

KDE Store items fetched via OCS (no GHNS): "Nothing" Aurorae (id 2116663, jomada) · "Quarks Splash Darker" (id 2351671, ranjith).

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
