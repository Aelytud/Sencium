# sencium

Dotfiles für CachyOS + KDE Plasma 6 — Nothing-inspiriertes, monochromes Setup.

```bash
git clone https://git.na-network.com/elia/sencium.git ~/sencium
cd ~/sencium
./install.sh
```

Der gleiche Befehl macht Erstinstallation **und** Update. Bei einer neuen
Dotfiles-Version reicht:

```bash
git pull && ./install.sh
```

Jeder Schritt prüft selbst, was schon da ist — Pakete via `--needed`,
Plasmoids via `kpackagetool6 -u`, Configs nur bei tatsächlichem Unterschied.
Ein Lauf ohne Änderungen meldet einfach „nichts zu tun".

## Befehle

| Befehl | Wirkung |
| --- | --- |
| `./install.sh` | Installiert bzw. aktualisiert alles |
| `./install.sh status` | Zeigt Abweichungen zwischen Repo und System, ändert nichts |
| `./install.sh save` | Holt den aktuellen System-Stand zurück ins Repo |
| `./install.sh help` | Alle Optionen |

Läuft ohne Zuschauen durch, keine Rückfragen — bis auf eine: ob am Ende neu
gestartet wird (Default: nein). Alles andere läuft mit sinnvollem Default
(Systemupdate vorweg, fish als Login-Shell, plasmashell-Neustart, Repo-Stand
der Widgets statt Upstream-Sync), lässt sich aber weiterhin vorab per Flag
umbiegen (`--sys-update`/`--no-sys-update`,
`--restart-plasma`/`--no-restart-plasma`, `--reboot`/`--no-reboot`,
`--login-shell`/`--no-login-shell`, `--update-widgets`). `-y` nimmt auch bei
der Reboot-Frage den Default. `./install.sh help` zeigt alles.

Nützliche Flags: `-n` (dry-run), `--skip-apps`, `--skip-packages` (läuft
dann ganz ohne sudo), `--skip-widgets`, `--skip-configs`.

Exitcode 0 wenn alles glattlief, 1 bei Fehlern. `status` meldet 1, sobald
Repo und System auseinanderlaufen — wie `git diff --exit-code`.

## Was installiert wird

**Pakete** (`paru`) — Core-Werkzeuge (alacritty, micro, fastfetch, fish,
Nerd-Font, [Geist][5] …), Theming (`tela-icon-theme`, `volantes-cursors`,
`miku-cursor-theme`, Video-Wallpaper-Unterstützung) und die Anwendungen:
Firefox, [Helium][6], Thunderbird, VS Code, Zed, Antigravity, Claude Code,
Obsidian, OnlyOffice, Bitwarden, Discord, Element, ZapZap, Spotify, Feishin,
Audacity, OBS, Krita, Steam, Modrinth, Nuvio, FileZilla, NordVPN.

In Helium installiert sich die Bitwarden-Extension von selbst — über die
Chromium-Policy `ExtensionInstallForcelist`. Helium liest Policies wie
Chromium aus `/etc/chromium/policies/managed/`, kein manueller Store-Besuch
nötig. Helium wird außerdem Standardbrowser (`xdg-settings`/`xdg-mime`,
`BrowserApplication` in `kdeglobals`) und Thunderbird
Standard-Mailclient (`xdg-mime`, `x-scheme-handler/mailto` +
`message/rfc822`).

**Plasma-Widgets** aus `widgets/` — [nothing-kde-widgets][1] (Uhren,
Batterie, Datum, Media, Foto, Wetter), [plasmusic-toolbar][2] und
[poor-nothing-kde-widgets][3] (Audio, Kalender, CPU, RAM, Notizen).

**Themes** aus `themes/` — Aurorae-Fensterdeko *MoeDark*, Splash-Screen
*quarkssplashdarkerp6*, Farbschemata *BlackGlass* und *Mulberry*. Aktiv ist
*BlackGlass* in Plasma; Konsole nutzt das mitgelieferte Profil *Sencium* nur
noch wegen der Schrift (MesloLGS Nerd Font), ohne eigenes Farbschema.
*Mulberry* liegt als Plasma-Schema bei, ausgewählt ist es dort nicht.
*MoeDark* liegt ebenso bei und wird installiert, aktive Fensterdeko ist aber
Breeze (`kwinrc`) — wer *MoeDark* will, wählt es manuell in den
Systemeinstellungen unter Fensterdekorationen.

**Schrift** — allgemeine UI-Schrift ist [Geist][5], die Systemschrift von
Nothing OS 5 (`kdeglobals`: `font`, `menuFont`, `toolBarFont`,
`smallestReadableFont`). Fest bleibt MesloLGS Nerd Font (`fixed`) und die
Terminal-Configs — nur die Nerd-Font-Glyphen (Kickoff, Prompt, fastfetch)
brauchen die Icon-Patches, die Geist nicht hat.

**Shell** — fish mit dem Pure-Prompt. `config/fish/config.fish` ist die
aufgeräumte Fassung der CachyOS-Shellconfig (Aliasse, `!!`/`!$`, fastfetch
als Begrüßung). Wird verlinkt, sonst käme auf einer frischen Maschine die
Standardconfig von CachyOS.

**Zeigerbeschleunigung** — aus. KDE speichert das pro Gerät, einen globalen
Schalter gibt es unter Wayland nicht; `install.sh` fragt deshalb KWin nach
den angeschlossenen Zeigern und stellt jeden auf das Profil *flat*.

**Login-Screen** — SDDM mit dem Theme `silent` ([SilentSDDM][4]), siehe unten.

**Configs** — siehe unten.

[1]: https://github.com/jaxparrow07/nothing-kde-widgets
[2]: https://github.com/ccatterina/plasmusic-toolbar
[3]: https://github.com/Letaryat/poor-nothing-kde-widgets
[4]: https://github.com/uiriansan/SilentSDDM
[5]: https://vercel.com/font
[6]: https://helium.computer

## Wie Configs deployed werden

Zwei Wege, weil KDE sich nicht wie ein normales Programm verhält:

**Symlink** (`~/.config/X` → Repo) für App-Configs: `alacritty`, `micro`,
`fastfetch` und `zed`. Änderungen daran landen sofort im Repo und tauchen in
`git status` auf — kein Zurückkopieren nötig.

Vom Helium-Profil (`~/.config/net.imput.helium`) liegt bewusst nichts im
Repo: dort stecken Cookies, Verlauf und Logins. Was Helium an Einrichtung
braucht — Bitwarden-Extension, Standardbrowser, Platz in der Taskleiste —
setzt `install.sh` bzw. die KDE-Configs.

Zwei Dinge aus dem Profil setzt `install.sh` trotzdem gezielt: den
Neuer-Tab-Hintergrund (`wallpapers/Static/cubes-teal-magenta.jpg` →
`background.jpg`) und `Ctrl+Shift+L` für Bitwardens Autofill. Bitwarden
schlägt die Taste zwar vor, Helium lässt sie aber leer. Weil Helium seine
`Preferences` beim Beenden neu schreibt, passiert das nur bei geschlossenem
Browser — sonst gibt es eine Warnung und der nächste Lauf holt es nach.
`save` holt einen geänderten Hintergrund zurück ins Repo.

Ein Symlink ersetzt das ganze Verzeichnis. Hat die Live-Fassung Dateien, die
im Repo fehlen, wären die danach weg — das Script zählt sie deshalb vorher
und nennt sie beim Namen, bevor es etwas anfasst.

Die Shell kommt aus demselben Grund als einzelne Datei statt als
Verzeichnis: in `~/.config/fish` liegen auch `fish_variables` und alles, was
`fisher` dort installiert. Verlinkt wird nur `config.fish`.

Die fastfetch-Config nutzt das Distributions-Logo, das fastfetch selbst
erkennt, in dessen normalen Farben — angepasst ist nur das Layout der Module
rechts daneben (Baumstruktur, Reihenfolge, Format-Strings). Die Icons darin
sind bewusst klassische Font-Awesome-Symbole statt Material-Design-Icons:
Letztere liegen seit Nerd Fonts v3 in einem eigenen Codepoint-Bereich und
rendern in vielen Terminals doppelbreit bzw. gar nicht — die alten Symbole
gibt es seit Nerd Fonts v1 und sitzen zuverlässig in einer Zelle.

**Kopie** für KDE- und GTK-Dateien: `kdeglobals`, `kwinrc`, `plasmarc`,
`plasmashellrc`, `ksplashrc`, `kcminputrc`, die Panel-Layout-Datei
`plasma-org.kde.plasma.desktop-appletsrc`, `dolphinrc`, `konsolerc`,
`kglobalshortcutsrc`, `kscreenlockerrc`, `gtk-3.0`/`gtk-4.0/settings.ini`,
`xsettingsd.conf` und `autostart/bitwarden.desktop`.
Plasma und `kde-gtk-config` schreiben diese Dateien beim Beenden über
temp+rename neu — ein Symlink wäre danach kaputt. Der Rückweg ist deshalb
explizit:

```bash
./install.sh save   # System → Repo
git diff            # prüfen
git commit -am "…"
```

Bevor eine abweichende Datei überschrieben wird, landet sie unter
`~/.local/state/sencium/backup/<zeitstempel>/`.

### Panels

Die Panel-Config wird nicht unter dem laufenden `plasmashell` ausgetauscht.
Der hält seine Panels im Speicher und schreibt sie beim Beenden zurück —
KConfig ersetzt die Datei dabei nicht, sondern mischt die eigenen Einträge
hinein. Ergebnis wäre das neue Panel *und* die alten daneben. `install.sh`
beendet `plasmashell` deshalb, bevor es
`plasma-org.kde.plasma.desktop-appletsrc`, `plasmashellrc` oder `plasmarc`
schreibt, und startet ihn direkt danach wieder. Die alten Panels sind damit
weg, die aus dem Repo stehen da.

Ob `plasmashell` angefasst werden darf, ist standardmäßig ja
(`--no-restart-plasma` schaltet es ab). Ein Nein heißt: Panel-Config bleibt
außen vor — schreiben ohne Neustart würde genau den Zustand herstellen, den
der Umweg verhindern soll.

Im Repo steht ein Panel unten (Kickoff, Icon-Tasks, plasmusic-toolbar,
Systray, Uhr — angepinnt sind Systemeinstellungen, Konsole, Dolphin,
Bitwarden, Discord, Helium, Zed und Feishin) und für jeden Desktop das Wallpaper
`wallpapers/crashed-spaceship-dark.jpeg`. Aktuellen Stand vom System ins Repo holen:
`./install.sh save`.

### Globale Tastenkürzel

`kglobalshortcutsrc` gehört `kglobalaccel` — genau wie `plasmashell` bei den
Panels hält der Dienst die Kürzel im Speicher, ein reines Überschreiben der
Datei reicht also nicht (z.B. blieb `Meta+V` für den Clipboard-Verlauf sonst
auf dem alten Stand hängen). `install.sh` startet `plasma-kglobalaccel`
deshalb nach dem Schreiben per `systemctl --user try-restart` neu; klappt
das nicht, hilft nur Ab- und Anmelden — deshalb auch hier `NEEDS_RELOGIN`.

### Pfad-Platzhalter

In `plasmarc` und der Panel-Config stecken Wallpaper-Pfade. Im Repo steht
dafür `__SENCIUM_DIR__`; beim Deployen wird der echte Repo-Pfad eingesetzt,
bei `save` wieder zurückersetzt. Dadurch funktioniert das Repo auch unter
einem anderen Pfad oder Benutzernamen.

## Login-Screen

`themes/sddm/silent` ist [SilentSDDM][4], Preset *default*, aus dem
Upstream-Repo vendored — aber getrimmt auf genau das eine Preset: von den 16
mitgelieferten Farbvarianten liegt nur `configs/default.conf` bei, von den
Hintergründen nur `smoky.jpg` (+ `default.jpg` als Fallback, falls das erste
Bild nicht lädt), keine der drei Video-Presets (`ken.mp4`, `rei.mp4`,
`silvia.mp4`). Macht aus 42 MB Upstream-Repo 2,9 MB im Repo. `components/`,
`icons/` und `fonts/` (Red Hat Display) liegen komplett bei, die braucht das
Theme unabhängig vom gewählten Preset.

Anders als das vorherige Theme lädt SilentSDDM seine Schrift nicht aus dem
eigenen Ordner, sondern über den Fontnamen `RedHatDisplay` — SDDM läuft ohne
Benutzer-Session, `~/.local/share/fonts` erreicht es nicht. `install.sh`
kopiert `themes/sddm/silent/fonts/` deshalb zusätzlich nach
`/usr/share/fonts/sencium-sddm/` und baut den Font-Cache neu.

Ein anderes Preset nehmen: `metadata.desktop` im Theme-Ordner anpassen
(`ConfigFile=configs/…`) und das gewünschte `.conf` aus dem
[Upstream-Repo][4] nach `themes/sddm/silent/configs/` legen — Hintergrund
und Fonts sind ja schon da.

**Achtung, das ist ein Systemeingriff.** Plasma 6.7 bringt
`plasma-login-manager` mit, der keine SDDM-Themes kennt. `install.sh`
installiert deshalb SDDM, legt Theme und Fonts unter `/usr/share/` ab,
schreibt `/etc/sddm.conf.d/10-sencium.conf` (Theme-Auswahl plus
`InputMethod=qtvirtualkeyboard`, ohne das findet die virtuelle Tastatur des
Themes ihren Stil nicht) und stellt den Login-Manager ohne Rückfrage um —
ohne den Wechsel wäre das Theme wirkungslos. Zusammen mit der
Bitwarden-Extension-Policy (siehe oben) sind das die einzigen Schritte
außerhalb von `$HOME`; beide brauchen root und bleiben mit
`--skip-packages` aus. Lässt sich SDDM nicht aktivieren, wird `plasmalogin`
sofort wiederhergestellt.

Der Lock-Screen (Sperren/Ruhezustand, ein anderes QML-System als der
SDDM-Greeter) zeigt denselben Hintergrund wie der Login-Screen —
`config/kde/kscreenlockerrc` zeigt auf `smoky.jpg` aus dem Theme, damit
beide zusammenpassen. Die restliche Optik (Uhr, Passwortfeld) bleibt
Plasma-Standard, das müsste man in Plasmas eigenem Look-and-Feel-Format
nachbauen — das QML des SDDM-Themes lässt sich nicht direkt wiederverwenden.

Vorher anschauen, ohne irgendwas umzustellen:

```bash
sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/silent
```

Zurück auf den KDE-Greeter:

```bash
sudo systemctl disable sddm && sudo systemctl enable plasmalogin
```

Wenn nach einem Neustart gar kein Login-Screen kommt: mit `Strg+Alt+F2` auf
eine TTY wechseln und obigen Befehl absetzen.

## SSH-Keys aus Bitwarden

Der SSH-Agent kommt vom Bitwarden-Desktop, es liegen also keine privaten
Keys auf der Platte. Das Script verdrahtet den Socket
`~/.bitwarden-ssh-agent.sock` an zwei Stellen:

| Stelle | deckt ab |
| --- | --- |
| `config/environment.d/10-bitwarden-ssh-agent.conf` | systemd-User-Session → alle GUI-Programme, IDEs, Git-Tools |
| `~/.ssh/config` → `IdentityAgent` | ssh und git, unabhängig von Umgebungsvariablen |
| `config/autostart/bitwarden.desktop` | startet Bitwarden beim Anmelden — ohne laufende App gibt es den Socket gar nicht |

Die Shell bleibt dabei unangetastet — `ssh` liest den `IdentityAgent` aus
seiner Config, ein `SSH_AUTH_SOCK` im Terminal braucht es dafür nicht.

Der `~/.ssh/config`-Eintrag steht in einem Marker-Block am Dateiende; eigene
`Host`-Einträge darüber bleiben unangetastet und gewinnen weiterhin, weil ssh
pro Option den ersten Treffer nimmt.

**Einmalig manuell** (geht nur per GUI, `data.json` ist der verschlüsselte
Tresor und wird vom Script nicht angefasst):

1. Bitwarden → Einstellungen → **SSH-Agent aktivieren**
2. SSH-Key als Eintrag vom Typ *SSH-Key* im Tresor anlegen bzw. importieren

Den Autostart setzt das Script; der Schalter *beim Anmelden starten* in
Bitwarden schreibt dieselbe Datei und darf angehakt bleiben.

Danach prüfen: `ssh-add -l` muss die Keys aus dem Tresor zeigen.
`./install.sh status` meldet, ob Socket und Config-Eintrag stehen.

## Fremde Widgets aktualisieren

Die drei Widget-Repos liegen **vendored** in `widgets/` — also als normale
Dateien ohne eigenes `.git`, damit ein einfacher Clone alles enthält. Die
Upstream-URLs stehen in `widgets/upstream.tsv`.

Beim Start fragt das Script, ob es frische Stände von Upstream ziehen soll
(Default: nein). Mit `--update-widgets` gleich ohne Rückfrage. Die neuen
Dateien landen im Working Tree — also danach `git status` prüfen und
committen, wenn es passt.

## Nicht im Repo

* **Icon-Themes** (Tela-black ~107 MB, Flat-Remix ~1.8 GB) kommen aus dem
  AUR statt als Blob ins Repo. Flat-Remix ist aktuell nicht in Benutzung und
  wird nicht mitinstalliert.
* **Miku-Cursor** via AUR (`miku-cursor-theme`).

Der aktive Cursor `volantes_light_cursors` liegt dagegen fertig im Repo
(2,8 MB): dessen AUR-Build rendert die Cursor mit Inkscape und stirbt ohne
D-Bus-Session an einem `Gio::DBus::Error`.
* Alles Maschinenspezifische: WLAN-Profile, Konten, Caches, `kwalletrc`.

## Geplant

Wallpaper-/Config-/Theme-Switcher mit [Quickshell](https://quickshell.outfoxxed.me/).
Noch offen, deshalb bisher keine Struktur im Repo dafür — nur als Merkposten
hier.

## Manuell nach dem ersten Lauf

* Einmal ab- und wieder anmelden — Farbschema, Cursor und Fensterdeko
  greifen erst dann vollständig.
* Wetter-Widget: Standort in den Widget-Einstellungen setzen.
* NordVPN, Bitwarden, Spotify & Co. wollen einen Login.
