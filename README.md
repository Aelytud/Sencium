# sencium

Dotfiles + Install-Skript für **CachyOS + KDE Plasma**. Nachfolger von *Essential Pack*.

```
   ███████╗███████╗███████╗███████╗███╗   ██╗ ██████╗██╗██╗   ██╗███╗   ███╗
   ██╔════╝██╔════╝██╔════╝██╔════╝████╗  ██║██╔════╝██║██║   ██║████╗ ████║
   █████╗  ███████╗███████╗█████╗  ██╔██╗ ██║██║     ██║██║   ██║██╔████╔██║
   ██╔══╝  ╚════██║╚════██║██╔══╝  ██║╚██╗██║██║     ██║██║   ██║██║╚██╔╝██║
   ███████╗███████║███████║███████╗██║ ╚████║╚██████╗██║╚██████╔╝██║ ╚═╝ ██║
   ╚══════╝╚══════╝╚══════╝╚══════╝╚═╝  ╚═══╝ ╚═════╝╚═╝ ╚═════╝ ╚═╝     ╚═╝
```

## Nutzung

```bash
git clone <repo-url> && cd sencium
./install.sh
```

Modi (interaktiv per [gum](https://github.com/charmbracelet/gum)):

| Modus | Was passiert |
|---|---|
| Frisches Setup (alles) | Alle Module der Reihe nach |
| Nur Apps installieren | Kategorien-Auswahl + Standardbrowser |
| Nur Theme & Widgets | Cursor/Font/Icons/Farben + Plasmoids/Effekte |
| Nur Wallpaper holen | Nextcloud-Share → `~/Pictures/wallpapers` |
| Konfiguration sichern | Aktuelle Configs → `config/` |
| Konfiguration wiederherstellen | `config/` → `$HOME` |

Am Ende jedes Laufs kommt eine Zusammenfassung der Punkte, die noch Handarbeit brauchen.

## Struktur

```
install.sh                  Einstiegspunkt, Modusauswahl
lib/banner.sh               Startbanner (Punktmatrix, Nothing-Glyph-Stil)
lib/ui.sh                   Logging, gum-Wrapper, Paket-/Plasmoid-Installation
modules/setup/00-aur-helper.sh      paru bootstrappen, optionales Systemupdate
modules/setup/10-apps.sh            App-Auswahl nach Kategorie
modules/setup/20-kde-theme.sh       Cursor, Font, Icons, Farbschema
modules/setup/30-widgets-effects.sh Plasmoids + KWin-Effekte
modules/setup/35-own-widgets.sh     Eigene Widgets aus widgets/
modules/setup/40-fastfetch.sh
modules/setup/50-wallpaper-manager.sh
modules/setup/60-dotfiles-link.sh   Stow-Verlinkung
modules/backup.sh · modules/restore.sh
config/<paket>/.config/…    Dotfiles in Stow-Struktur
widgets/<name>/             Eigene Plasmoids (Nothing-Stil)
```

## Design-Referenzen

**Primär** (Screenshots / Fastfetch-Ausschnitt darin):

| | Referenz | Umsetzung |
|---|---|---|
| Global Theme | Letterbox | Breeze als Basis + `NothingApprox`-Farbschema |
| Icons | Glyphfy | Yet Another Monochrome Icon Set |
| Cursor | We10XOS 24px | `xcursor-we10xos`, automatisch gesetzt |
| Font | Hack 18pt | `ttf-hack` |
| Terminal | Konsole | — |

**Ergänzend** (NothingOS-inspiriertes Setup, r/unixporn): [nothing-kde-widgets](https://github.com/jaxparrow07/nothing-kde-widgets) (8 Widgets: Uhren, Datum, Media, Foto, Wetter, Akku), [poor-nothing-kde-widgets](https://github.com/Letaryat/poor-nothing-kde-widgets) (5 Widgets: Kalender, Notizen, CPU, RAM, Audio), Geometry Change, Rounded Corners, Fastfetch nach [LierB](https://github.com/LierB/fastfetch/tree/master/presets).

## Widget-Inventar

**nothing-kde-widgets** (jaxparrow07) — 8 Pakete, Varianten in den Widget-Einstellungen umschaltbar:

| Paket | Varianten |
|---|---|
| `clock-analog` | Modern · Swiss |
| `clock-digital` | Pill · Square · World-Clock 1/2 |
| `clock-digital-large` | Serif · Sharp |
| `date` | 1 |
| `battery` | 1 (+ Bluetooth-Geräte) |
| `weather` | Rect 1/2 · Square 1/2 · Circle 1/2/3 · Grid |
| `media` | Seite 1/2 |
| `photo` | Pill · Square |

**poor-nothing-kde-widgets** (Letaryat) — 5: Kalender · Notizen · CPU · RAM · Audio-Switcher

**sencium** (eigene, in `widgets/`):

| Widget | Zweck |
|---|---|
| `Nothing Disk` | Belegung eines Mountpoints als Punktmatrix, Mountpoint konfigurierbar |
| `Nothing Network` | Down/Up-Durchsatz, zwei gestapelte Matrizen, Autoskalierung |

Beide im selben Stil wie CPU/RAM aus Pack 2: `ndot`-Font, `#1a1a1a`-Pill, Punktmatrix-Canvas.
Die `ndot`-Schrift gehört Nothing Technology Limited (nur private Nutzung) und wird
deshalb **nicht** mitgeliefert, sondern zur Installationszeit aus dem Upstream-Repo geholt.

## Bekannte Einschränkungen

1. **`NothingApprox`-Farbschema ist eine Annäherung.** Ein offizieller Nothing-OS-Hexwert ist nicht öffentlich dokumentiert; der Rotton (`#D1402A`) ist visuell abgeleitet. Nachjustieren: System Settings → Colors → Edit Scheme.
2. **Bouncing Windows** gibt es nur über den KDE Store (GHNS, Store-ID [2350409](https://store.kde.org/p/2350409)), nicht im AUR. `kwin-effects-kinetic` wird als automatisierbare Alternative installiert.
3. **Breeze + Iridescent Round mergen** ist ein reiner GUI-Schritt im Global-Theme-Editor.
4. **Nothing-Pakete nutzen relative Symlinks** auf `1-common/` (Fonts, `NothingColors.qml`), die aus dem Paketordner herauszeigen. Der Installer dereferenziert sie vor `kpackagetool6` — sonst wären Fonts und Farben nach der Installation tot.
5. **Panel-/Widget-Layout** einmal von Hand bauen, dann `./install.sh` → *Backup*. Danach kommt es bei jedem Restore mit.

## Technische Entscheidungen

- **KDE-Configs werden kopiert, nicht gestowt.** Plasma schreibt `kwinrc`/`kdeglobals` zur Laufzeit selbst und ersetzt die Datei dabei — ein Symlink ins Repo würde entweder überschrieben oder das Repo unbemerkt verändern. Nur `fish`/`fastfetch` laufen über Stow.
- **Plasmoid-Installation sucht generisch nach `metadata.json`,** statt einen Pfad anzunehmen: die beiden Nothing-Repos nutzen unterschiedliche Layouts (`packages/*/` vs. `widgets/*/`).
- **Kein `set -e` im Installer.** Module werden gesourct; ein fehlendes optionales AUR-Paket soll den Lauf nicht abbrechen. Fehler werden pro Schritt behandelt und gesammelt.
- **`paru -Syu` statt `pacman -Sy`.** Ein reines `-Sy` führt auf Arch zu Partial Upgrades.
- **Paketexistenz wird vor der Installation geprüft,** damit ein umbenanntes AUR-Paket nur eine Warnung erzeugt.
- **Backup vergleicht aufgelöste Pfade statt `-L` zu prüfen.** stow nutzt Directory-Folding: bei leerem Ziel wird das ganze Verzeichnis verlinkt (`~/.config/fish` → Repo), die Datei darin ist dann *keine* Symlink. Ein `-L`-Test auf die Datei greift also nie und `cp` bricht mit *"are the same file"* ab.
- **Das Farbschema wird nicht blind überschrieben.** Wer Farben in System Settings nachjustiert, würde die Änderungen sonst bei jedem Lauf verlieren — es gibt eine Rückfrage und ein `.bak`.
- **Widget-Icons über Freedesktop-Namen** (`drive-harddisk`, `network-wired`) statt einer mitgelieferten `icon.png` — passt sich so dem aktiven Icon-Theme an.
- **Arithmetik als `x=$((x+1))`,** nicht `((x++))`: letzteres liefert Exit-Code 1, wenn die Variable vorher 0 war, und kann `&&`-Ketten und Modul-Rückgabewerte verfälschen.

## Getestet

Alle sechs Modi laufen gegen gemockte Systembefehle (`gum`, `paru`, `pacman`, `kpackagetool6`, …)
als Nicht-Root-User durch, inklusive: frisches Home, zweiter Lauf (Idempotenz), echter
stow-Konflikt, fehlgeschlagener Wallpaper-Download, leere Auswahl. ShellCheck ohne Befunde.

## Verifizierte Pakete

`xcursor-we10xos` · `ttf-hack` · `plasma6-applets-plasmusic-toolbar` · `plasma6-applets-panel-colorizer` · `plasma6-applets-window-title` · `plasma6-applets-arch-update-notifier` · `plasma6-applets-fokus` · `plasma6-applets-wallpaper-effects` · `plasma6-applets-panon` · `plasma6-wallpapers-blurredwallpaper` · `plasma6-kde_controlcentre` · `kde-material-you-colors` · `kwin-effect-rounded-corners` · `kwin-effects-geometry-change` · `kwin-effects-kinetic`

Widget-Liste kuratiert aus [awesome-kde](https://github.com/shvedes/awesome-kde).
