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

Alle Rückfragen kommen ganz am Anfang, danach läuft der Rest ohne Zuschauen
durch: Upstream-Sync der Widgets, `paru -Syu` vorweg, fish als Login-Shell,
Neustart von plasmashell, Neustart der Maschine am Ende. Jede davon lässt
sich vorab beantworten (`--sys-update`/`--no-sys-update`,
`--restart-plasma`/`--no-restart-plasma`, `--reboot`/`--no-reboot`,
`--login-shell`/`--no-login-shell`, `--update-widgets`), `-y` nimmt überall
den Default. `./install.sh help` zeigt alles.

Nützliche Flags: `-y` (keine Rückfragen), `-n` (dry-run), `--skip-apps`,
`--skip-packages` (läuft dann ganz ohne sudo), `--skip-widgets`,
`--skip-configs`.

Exitcode 0 wenn alles glattlief, 1 bei Fehlern. `status` meldet 1, sobald
Repo und System auseinanderlaufen — wie `git diff --exit-code`.

## Was installiert wird

**Pakete** (`paru`) — Core-Werkzeuge (alacritty, micro, fastfetch, fish,
Nerd-Font …), Theming (`tela-icon-theme`, `volantes-cursors`,
`miku-cursor-theme`) und die Anwendungen: Firefox, Brave, VS Code, Zed,
Antigravity, Claude Code, LM Studio, Obsidian, OnlyOffice, Bitwarden,
Discord, Element, ZapZap, Spotify, Feishin, Audacity, OBS, Krita, Steam,
Modrinth, Stremio, FileZilla, NordVPN.

**Plasma-Widgets** aus `widgets/` — [nothing-kde-widgets][1] (Uhren,
Batterie, Datum, Media, Foto, Wetter), [plasmusic-toolbar][2] und
[poor-nothing-kde-widgets][3] (Audio, Kalender, CPU, RAM, Notizen).

**Themes** aus `themes/` — Aurorae-Fensterdeko *MoeDark*, Splash-Screen
*quarkssplashdarkerp6*, Farbschemata *BlackGlass* und *Mulberry*. Aktiv ist
*BlackGlass* in Plasma und *Sencium* in Konsole — letzteres über das
mitgelieferte Profil *Sencium*, das `konsolerc` als Default setzt. Das
Konsole-Schema ist monochrom: die 16 ANSI-Slots sind eine Helligkeitsleiter,
damit im Terminal keine Farbe auftaucht. `config/alacritty` trägt dieselbe
Leiter, beide Terminals sehen also gleich aus. *Mulberry* liegt als
Plasma-Schema bei, ausgewählt ist es dort nicht.

**Shell** — fish mit dem Pure-Prompt. `config/fish/config.fish` ist die
aufgeräumte Fassung der CachyOS-Shellconfig (Aliasse, `!!`/`!$`, fastfetch
als Begrüßung); `config/fish/conf.d/monochrome.fish` färbt Prompt, Syntax-
Highlighting und Pager in Graustufen. Beides wird verlinkt, sonst käme auf
einer frischen Maschine das bunte Standard-Prompt.

**Zeigerbeschleunigung** — aus. KDE speichert das pro Gerät, einen globalen
Schalter gibt es unter Wayland nicht; `install.sh` fragt deshalb KWin nach
den angeschlossenen Zeigern und stellt jeden auf das Profil *flat*.

**Login-Screen** — SDDM mit dem Theme `sencium-sword`, siehe unten.

**Configs** — siehe unten.

[1]: https://github.com/jaxparrow07/nothing-kde-widgets
[2]: https://github.com/ccatterina/plasmusic-toolbar
[3]: https://github.com/Letaryat/poor-nothing-kde-widgets

## Wie Configs deployed werden

Zwei Wege, weil KDE sich nicht wie ein normales Programm verhält:

**Symlink** (`~/.config/X` → Repo) für App-Configs: `alacritty`, `micro`
und `fastfetch`. Änderungen daran landen sofort im Repo und tauchen in
`git status` auf — kein Zurückkopieren nötig.

Ein Symlink ersetzt das ganze Verzeichnis. Hat die Live-Fassung Dateien, die
im Repo fehlen, wären die danach weg — das Script zählt sie deshalb vorher
und nennt sie beim Namen, bevor es etwas anfasst.

Die Shell kommt aus demselben Grund als zwei einzelne Dateien statt als
Verzeichnis: in `~/.config/fish` liegen auch `fish_variables` und alles, was
`fisher` dort installiert. Verlinkt werden nur `config.fish` und
`conf.d/monochrome.fish`.

Die fastfetch-Config nutzt das Distributions-Logo, das fastfetch selbst
erkennt, nur einfarbig weiß statt bunt.

**Kopie** für KDE- und GTK-Dateien: `kdeglobals`, `kwinrc`, `plasmarc`,
`plasmashellrc`, `ksplashrc`, `kcminputrc`, die Panel-Layout-Datei
`plasma-org.kde.plasma.desktop-appletsrc`, `dolphinrc`, `konsolerc`,
`kglobalshortcutsrc`, `gtk-3.0`/`gtk-4.0/settings.ini`, `xsettingsd.conf`
und `autostart/bitwarden.desktop`.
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

Ob `plasmashell` angefasst werden darf, wird am Anfang gefragt
(`--no-restart-plasma`). Ein Nein heißt: Panel-Config bleibt außen vor —
schreiben ohne Neustart würde genau den Zustand herstellen, den der Umweg
verhindern soll.

Im Repo steht ein Panel unten (Kickoff, Icon-Tasks, plasmusic-toolbar,
Systray, Uhr) und für jeden Desktop das Wallpaper
`wallpapers/sky-blossom.png`. Aktuellen Stand vom System ins Repo holen:
`./install.sh save`.

### Uhr-Widget

Die große Uhr (`digitalclocklarge`) soll immer knapp unter dem oberen Rand
in der Mitte sitzen. Plasma speichert Widget-Positionen aber absolut und pro
Auflösung (`ItemGeometries-1920x1200=…`) — eine feste Zahl im Repo wäre nur
für genau diesen Monitor richtig. `install.sh` rechnet sie deshalb beim
Deployen aus: Bildschirmgröße von KWin holen (`kscreen-doctor`), waagerecht
zentrieren, 80 px von oben. Containment- und Applet-Nummer liest es aus der
Datei, statt sie fest zu verdrahten — Plasma vergibt beide neu, sobald das
Widget einmal neu gesetzt wird.

### Pfad-Platzhalter

In `plasmarc` und der Panel-Config stecken Wallpaper-Pfade. Im Repo steht
dafür `__SENCIUM_DIR__`; beim Deployen wird der echte Repo-Pfad eingesetzt,
bei `save` wieder zurückersetzt. Dadurch funktioniert das Repo auch unter
einem anderen Pfad oder Benutzernamen.

## Login-Screen

`themes/sddm/sencium-sword` ist eine angepasste Fassung des Themes *sword*
aus [qylock](https://github.com/Darkkal44/qylock):

| | |
| --- | --- |
| QML, Layout | qylock *sword* |
| Schrift | `Outfit-Black.ttf` aus qylock *last-of-us* |
| Hintergrundvideo | `bg.mp4` aus qylock *pixel-dusk-city* (2,8 MB statt 42 MB) |

Das Theme lädt seine Schrift per `FolderListModel` aus dem `font/`-Ordner —
die erste `.ttf`/`.otf` darin gewinnt. Austauschen heißt also: Datei
ersetzen, kein QML anfassen. Beim Video genauso, `BackgroundVideo.qml`
zeigt fest auf `bg.mp4`.

**Achtung, das ist ein Systemeingriff.** Plasma 6.7 bringt
`plasma-login-manager` mit, der keine SDDM-Themes kennt. `install.sh`
installiert deshalb SDDM, legt das Theme unter `/usr/share/sddm/themes/` ab,
schreibt `/etc/sddm.conf.d/10-sencium.conf` und stellt den Login-Manager
ohne Rückfrage um — ohne den Wechsel wäre das Theme wirkungslos. Das ist der
einzige Schritt außerhalb von `$HOME` und der einzige, der root braucht; mit
`--skip-packages` bleibt er aus. Lässt sich SDDM nicht aktivieren, wird
`plasmalogin` sofort wiederhergestellt.

Vorher anschauen, ohne irgendwas umzustellen:

```bash
sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/sencium-sword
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

## Manuell nach dem ersten Lauf

* Einmal ab- und wieder anmelden — Farbschema, Cursor und Fensterdeko
  greifen erst dann vollständig.
* Wetter-Widget: Standort in den Widget-Einstellungen setzen.
* NordVPN, Bitwarden, Spotify & Co. wollen einen Login.
