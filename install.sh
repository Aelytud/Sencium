#!/usr/bin/env bash
# sencium — install / update script
#
# Ein Befehl für beides: Erstinstallation und Update. Jeder Schritt prüft
# selbst, was schon da ist (Paket installiert? Symlink korrekt? Config
# identisch?) und überspringt oder aktualisiert entsprechend.
#
#   ./install.sh              Setup — installiert bzw. aktualisiert alles
#   ./install.sh save         Aktuellen System-Stand zurück ins Repo holen
#   ./install.sh status       Zeigt, was auseinanderläuft (ändert nichts)
#   ./install.sh help         Optionen
#
# Kein `set -e`: ein fehlgeschlagenes optionales Paket soll nicht den ganzen
# Lauf abbrechen. Fehler werden pro Schritt behandelt und am Ende gesammelt.
set -uo pipefail

SENCIUM_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STATE_DIR="${XDG_STATE_HOME:-$HOME/.local/state}/sencium"
BACKUP_DIR="$STATE_DIR/backup/$(date +%Y%m%d-%H%M%S)"
CACHE_DIR="${XDG_CACHE_HOME:-$HOME/.cache}/sencium"

# --- Optionen ---------------------------------------------------------
ASSUME_YES=0          # keine Rückfragen, Defaults nehmen
# Alles, was das Script fragen könnte, steht als Dreiwert hier:
# -1 = am Anfang fragen, 0 = nein, 1 = ja. Gefragt wird ausschließlich in
# collect_answers(), damit der Rest des Laufs ohne Zuschauen durchgeht.
UPDATE_WIDGETS=-1     # Widget-Quellen vorher von Upstream ziehen?
SYS_UPDATE=-1         # vor dem Installieren paru -Syu?
SET_LOGIN_SHELL=-1    # fish als Login-Shell setzen?
RESTART_PLASMA=-1     # plasmashell beenden und neu starten dürfen?
DO_REBOOT=-1          # am Ende neu starten?
SKIP_APPS=0
SKIP_PACKAGES=0
SKIP_CONFIGS=0
SKIP_WIDGETS=0
DRY_RUN=0

# ======================================================================
# Ausgabe
# ======================================================================
if [[ -t 1 ]]; then
    B=$'\e[1m'; DIM=$'\e[2m'; R=$'\e[0m'
    RED=$'\e[31m'; GRN=$'\e[32m'; YLW=$'\e[33m'; BLU=$'\e[34m'
else
    B=""; DIM=""; R=""; RED=""; GRN=""; YLW=""; BLU=""
fi

WARNINGS=()
CHANGED=()          # was in diesem Lauf tatsächlich verändert wurde
ERRORS=0            # echte Fehler -> Exitcode 1, damit man den Lauf scripten kann
NEEDS_PLASMA_RESTART=0
PLASMA_STOPPED=0    # plasmashell wurde fürs Schreiben beendet -> muss zurück
NEEDS_RELOGIN=0
NEEDS_REBOOT=0      # z.B. nach dem Wechsel des Login-Managers

say()   { printf '%s\n' "$*"; }
step()  { printf '\n%s==>%s %s%s%s\n' "$BLU" "$R" "$B" "$*" "$R"; }
ok()    { printf '  %s✓%s %s\n' "$GRN" "$R" "$*"; }
skip()  { printf '  %s·%s %s\n' "$DIM" "$R" "$*"; }
info()  { printf '  %s→%s %s\n' "$BLU" "$R" "$*"; }
warn()  { printf '  %s!%s %s\n' "$YLW" "$R" "$*"; WARNINGS+=("$*"); }
err()   { printf '  %s✗%s %s\n' "$RED" "$R" "$*" >&2; WARNINGS+=("$*"); ((ERRORS++)); }
note()  { CHANGED+=("$*"); }

ask() {
    # ask "Frage?" default(y|n) -> 0 = ja, 1 = nein
    local prompt="$1" default="${2:-n}" reply hint
    [[ "$default" == "y" ]] && hint="[Y/n]" || hint="[y/N]"
    if (( ASSUME_YES )) || [[ ! -t 0 ]]; then
        [[ "$default" == "y" ]] && return 0 || return 1
    fi
    read -r -p "$(printf '%s?%s %s %s ' "$YLW" "$R" "$prompt" "$hint")" reply
    reply="${reply:-$default}"
    [[ "${reply,,}" == y* ]]
}

# Erklärtext zu einer Rückfrage — entfällt, wenn ohnehin niemand gefragt wird.
explain() {
    (( ASSUME_YES )) && return 0
    [[ -t 0 ]] || return 0
    local line
    printf '\n'
    for line in "$@"; do printf '  %s%s%s\n' "$DIM" "$line" "$R"; done
}

banner() {
    # figlet-Schrift "speed" in voller Breite (figlet -W -f speed SENCIUM).
    printf '\n%s' "$B"
    cat <<'EOF'
  _______________________   ________________________  ________  ___
  __  ___/___  ____/___  | / /__  ____/____  _/__  / / /___   |/  /
  _____ \ __  __/   __   |/ / _  /      __  /  _  / / / __  /|_/ /
  ____/ / _  /___   _  /|  /  / /___   __/ /   / /_/ /  _  /  / /
  /____/  /_____/   /_/ |_/   \____/   /___/   \____/   /_/  /_/
EOF
    printf '%s' "$R"
    printf '%s  dotfiles · CachyOS + KDE Plasma 6%s\n\n' "$DIM" "$R"
}

# ======================================================================
# Paketlisten
# ======================================================================

# Werkzeuge, die dieses Setup selbst braucht (Terminal, Editor, Shell, Fonts,
# und alles, was die mitgelieferten Configs voraussetzen).
PKGS_CORE=(
    alacritty micro fastfetch fish konsole
    eza bat hwinfo expac
    git jq rsync ripgrep wget unzip openssh
    kde-gtk-config xsettingsd kdeplasma-addons
    ttf-meslo-nerd otf-geist noto-fonts noto-fonts-emoji ttf-liberation
    plasma-browser-integration kdeconnect spectacle
)

# Theming: Icons und Cursor kommen aus dem AUR statt als 100-MB-Blob ins Repo.
# volantes-cursors fehlt hier bewusst: dessen AUR-Build rendert die Cursor mit
# Inkscape und stirbt ohne D-Bus-Session an einem Gio::DBus::Error. Es ist
# ausgerechnet der aktive Cursor, also liegt er fertig im Repo (2,8 MB).
# plasma6-wallpapers-smart-video-wallpaper-reborn bringt Unterstützung für
# Video-Wallpaper mit — aktiv genutzt wird aktuell keins (Wallpaper ist ein
# Foto), aber die Option steht damit zur Verfügung.
PKGS_THEME=(
    tela-icon-theme
    miku-cursor-theme
    plasma6-wallpapers-smart-video-wallpaper-reborn
)

# Login-Screen: SDDM plus das, was SilentSDDM selbst als Abhängigkeiten
# nennt (virtuelle Tastatur, Bildformate, Multimedia-Backend für den
# Hintergrund). Plasma 6.7 bringt zwar plasma-login-manager mit, der kennt
# aber keine SDDM-Themes — deshalb der Wechsel.
PKGS_LOGIN=(
    sddm
    qt6-svg qt6-virtualkeyboard qt6-multimedia qt6-multimedia-ffmpeg
    qt6-imageformats
)

# Verzeichnisname unter themes/sddm/ und Wert für Current= in der SDDM-Config.
SDDM_THEME="silent"

# Apps, die auf diesem Setup manuell dazuinstalliert wurden.
PKGS_APPS=(
    firefox helium-browser-bin thunderbird
    vim zed visual-studio-code-electron-bin claude-code
    antigravity-ide antigravity-cli
    obsidian onlyoffice-bin bitwarden
    discord element zapzap
    spotify feishin audacity obs-studio krita
    steam modrinth-app
    nuvio-desktop-bin filezilla
    nordvpn-bin nordvpn-gui-bin
)

# ======================================================================
# Config-Manifest — eine Quelle der Wahrheit für install *und* save
# ======================================================================

# App-Configs: Symlink Repo -> ~/.config. Änderungen landen dadurch direkt
# im Repo und tauchen in `git status` auf.
# Format: "<pfad-im-repo>|<ziel-relativ-zu-$HOME>"
# Die Shell kommt als einzelne Datei statt als ganzes Verzeichnis: in
# ~/.config/fish liegen auch fish_variables und alles, was fisher dort
# installiert — ein Symlink auf das Repo-Verzeichnis würde das verschlucken.
LINKS=(
    "config/alacritty|.config/alacritty"
    "config/micro|.config/micro"
    "config/fastfetch|.config/fastfetch"
    "config/fish/config.fish|.config/fish/config.fish"
    # Ganzes Verzeichnis statt settings.json allein: Zed speichert über
    # temp+rename, ein Symlink auf die Datei wäre danach weg. Innerhalb eines
    # verlinkten Verzeichnisses ist das egal — und keymap.json, tasks.json &
    # Co. landen später automatisch mit im Repo.
    "config/zed|.config/zed"
)

# KDE- und GTK-Configs: kopieren, nicht linken. Plasma und kde-gtk-config
# schreiben diese Dateien über temp+rename neu — ein Symlink wäre danach weg.
# Rückweg: `./install.sh save`.
COPIES=(
    "config/kde/kdeglobals|.config/kdeglobals"
    "config/kde/kdedefaults/kdeglobals|.config/kdedefaults/kdeglobals"
    "config/kde/kwinrc|.config/kwinrc"
    "config/kde/plasmarc|.config/plasmarc"
    "config/kde/plasmashellrc|.config/plasmashellrc"
    "config/kde/ksplashrc|.config/ksplashrc"
    "config/kde/kcminputrc|.config/kcminputrc"
    "config/kde/plasma-org.kde.plasma.desktop-appletsrc|.config/plasma-org.kde.plasma.desktop-appletsrc"
    "config/kde/dolphinrc|.config/dolphinrc"
    "config/kde/konsolerc|.config/konsolerc"
    "config/kde/kglobalshortcutsrc|.config/kglobalshortcutsrc"
    "config/kde/kscreenlockerrc|.config/kscreenlockerrc"
    "config/gtk/gtk-3.0/settings.ini|.config/gtk-3.0/settings.ini"
    "config/gtk/gtk-4.0/settings.ini|.config/gtk-4.0/settings.ini"
    "config/gtk/xsettingsd/xsettingsd.conf|.config/xsettingsd/xsettingsd.conf"
    "config/environment.d/10-bitwarden-ssh-agent.conf|.config/environment.d/10-bitwarden-ssh-agent.conf"
    # Autostart, kein Config im engeren Sinn: die Datei schreibt Bitwarden beim
    # Umschalten des "beim Anmelden starten"-Schalters selbst neu — also kopieren
    # wie die KDE-Dateien, damit `save` den Weg zurück hat.
    "config/autostart/bitwarden.desktop|.config/autostart/bitwarden.desktop"
)

# Bitwarden Desktop bringt einen eigenen SSH-Agent mit. Der Socket-Pfad ist
# fest, der Agent muss aber in der App eingeschaltet werden (GUI, siehe unten).
BW_SSH_SOCK="$HOME/.bitwarden-ssh-agent.sock"

# Dateien, in denen der Repo-Pfad steckt (Wallpaper). Im Repo liegt dafür der
# Platzhalter __SENCIUM_DIR__, beim Deployen wird er ersetzt — so funktioniert
# das Repo auch unter einem anderen Pfad oder Benutzernamen.
TEMPLATED=(
    ".config/plasmarc"
    ".config/plasma-org.kde.plasma.desktop-appletsrc"
    ".config/kscreenlockerrc"
)

# Themes: Repo-Verzeichnis -> Ziel unter ~/.local/share
THEME_ASSETS=(
    "themes/aurorae/MoeDark|.local/share/aurorae/themes/MoeDark"
    "themes/look-and-feel/quarkssplashdarkerp6|.local/share/plasma/look-and-feel/quarkssplashdarkerp6"
    "themes/cursors/volantes_light_cursors|.icons/volantes_light_cursors"
)

# Widget-Quellen: "<repo-verzeichnis>|<glob der plasmoid-ordner>"
WIDGET_SOURCES=(
    "widgets/nothing-kde-widgets|packages/*"
    "widgets/plasmusic-toolbar|src"
    "widgets/poor-nothing-kde-widgets|widgets/*"
)

# ======================================================================
# Helfer
# ======================================================================

is_templated() {
    local target="$1" t
    for t in "${TEMPLATED[@]}"; do [[ "$t" == "$target" ]] && return 0; done
    return 1
}

# Platzhalter ersetzen — bewusst mit Bash-Stringersetzung statt sed: der
# Repo-Pfad ist beliebiger Text und würde als sed-Muster bzw. -Ersetzung an
# Zeichen wie & . * [ | scheitern. Das `printf x`-Anhängsel schützt die
# Zeilenenden, die $( ) sonst abschneidet.
substitute() {
    local file="$1" from="$2" to="$3" content
    content="$(cat "$file"; printf x)"; content="${content%x}"
    printf '%s' "${content//"$from"/$to}"
}

# Repo-Fassung einer Datei so ausgeben, wie sie im System landen soll.
rendered() {
    local repo_file="$1" target="$2"
    if is_templated "$target"; then
        substitute "$repo_file" "__SENCIUM_DIR__" "$SENCIUM_DIR"
    else
        cat "$repo_file"
    fi
}

backup_file() {
    local path="$1" rel="$1"
    [[ -e "$path" || -L "$path" ]] || return 0
    (( DRY_RUN )) && return 0
    # Pfade außerhalb von $HOME behalten ihre Struktur unter _root/
    if [[ "$rel" == "$HOME"/* ]]; then rel="${rel#"$HOME"/}"; else rel="_root${rel}"; fi
    mkdir -p "$BACKUP_DIR/$(dirname "$rel")" \
        && cp -a "$path" "$BACKUP_DIR/$rel" \
        || { err "Backup von $path fehlgeschlagen — überspringe die Datei"; return 1; }
}

widgets_dirty() {
    git -C "$SENCIUM_DIR" rev-parse --git-dir &>/dev/null || return 1
    [[ -n "$(git -C "$SENCIUM_DIR" status --porcelain -- widgets 2>/dev/null)" ]]
}

login_shell_is_fish() {
    command -v fish &>/dev/null || return 0   # ohne fish gibt es nichts zu setzen
    [[ "$(getent passwd "$(id -un)" | cut -d: -f7)" == *fish ]]
}

plasmashell_running() {
    [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] && pgrep -x plasmashell &>/dev/null
}

# plasmashell hält seine Panels im Speicher und schreibt sie beim Beenden
# zurück. KConfig ersetzt die Datei dabei nicht, sondern mischt die eigenen
# Einträge hinein — wer die appletsrc unter dem laufenden plasmashell
# austauscht, hat hinterher das neue Panel *und* die alten daneben. Also
# vorher beenden, dann schreiben, dann wieder starten (restart_plasma).
stop_plasmashell() {
    (( PLASMA_STOPPED || DRY_RUN )) && return 0
    plasmashell_running || return 0

    info "plasmashell beenden, bevor die Panel-Config geschrieben wird"
    kquitapp6 plasmashell &>/dev/null || killall plasmashell &>/dev/null
    # Erst wenn der Prozess weg ist, ist auch sein letzter Schreibvorgang
    # durch — vorher zu schreiben hieße, dagegen anzuschreiben.
    local i
    for i in {1..20}; do
        pgrep -x plasmashell &>/dev/null || break
        sleep 0.5
    done
    if pgrep -x plasmashell &>/dev/null; then
        warn "plasmashell reagiert nicht auf kquitapp6 — wird hart beendet"
        killall -9 plasmashell &>/dev/null
        sleep 1
    fi
    PLASMA_STOPPED=1
}

start_plasmashell() {
    # plasmashell vererbt seine Umgebung an alles, was aus Panel und Menü
    # gestartet wird. Wird das Script aus einer fremden Shell heraus
    # aufgerufen, bekämen sonst alle künftigen Terminals deren $SHELL statt
    # der Login-Shell. Also explizit setzen.
    local login_shell attempt
    login_shell="$(getent passwd "$(id -un)" | cut -d: -f7)"
    [[ -x "$login_shell" ]] || login_shell="$SHELL"

    # Ohne Panels dazustehen ist der schlimmste Ausgang dieses Scripts, also
    # nachsehen und notfalls ein zweites Mal starten.
    for attempt in 1 2; do
        (SHELL="$login_shell" setsid plasmashell &>/dev/null &)
        sleep 2
        if pgrep -x plasmashell &>/dev/null; then
            PLASMA_STOPPED=0
            (( attempt == 1 )) && ok "plasmashell läuft wieder" \
                               || ok "plasmashell läuft wieder (zweiter Anlauf)"
            return 0
        fi
        sleep 3
    done
    err "plasmashell läuft nicht — von Hand starten: plasmashell &"
    return 1
}

# ======================================================================
# Schritt 0 — Vorbedingungen
# ======================================================================
preflight() {
    step "Vorbedingungen"

    if [[ $EUID -eq 0 ]]; then
        err "Nicht als root starten — das Script ruft sudo selbst auf, wo nötig."
        exit 1
    fi
    if ! command -v pacman &>/dev/null; then
        err "Kein pacman gefunden — das Script setzt Arch/CachyOS voraus."
        exit 1
    fi
    grep -qi cachyos /etc/os-release 2>/dev/null \
        || warn "CachyOS nicht erkannt — andere Arch-Derivate sind ungetestet."
    ok "Arch-basiertes System, Repo unter $SENCIUM_DIR"

    if ! command -v paru &>/dev/null; then
        info "paru fehlt — wird aus dem AUR gebaut"
        if (( DRY_RUN )); then skip "dry-run: paru-Build übersprungen"; return; fi
        sudo pacman -S --needed --noconfirm base-devel git || { err "base-devel/git fehlgeschlagen"; exit 1; }
        local tmp; tmp="$(mktemp -d)"
        if git clone --depth 1 https://aur.archlinux.org/paru-bin.git "$tmp/paru-bin" \
           && (cd "$tmp/paru-bin" && makepkg -si --noconfirm); then
            ok "paru installiert"; note "paru installiert"
        else
            err "paru-Installation fehlgeschlagen"; exit 1
        fi
        rm -rf "$tmp"
    else
        ok "paru $(paru --version | head -1 | awk '{print $2}')"
    fi
}

# ======================================================================
# Schritt 1 — Pakete
# ======================================================================
install_packages() {
    step "Pakete"

    local -a wanted=("${PKGS_CORE[@]}" "${PKGS_THEME[@]}" "${PKGS_LOGIN[@]}")
    (( SKIP_APPS )) || wanted+=("${PKGS_APPS[@]}")

    local -a missing=()
    local p
    for p in "${wanted[@]}"; do
        pacman -Qq "$p" &>/dev/null || missing+=("$p")
    done

    # Zuerst updaten, dann installieren. Andersherum zieht pacman gegen eine
    # veraltete lokale DB Dateiversionen an, die auf den Mirrors längst weg
    # sind — das endet in 404 statt in einer Installation.
    if (( ${#missing[@]} && SYS_UPDATE && ! DRY_RUN )); then
        paru -Syu --noconfirm && note "System aktualisiert"
    fi

    if (( ${#missing[@]} == 0 )); then
        skip "alle ${#wanted[@]} Pakete bereits installiert"
    elif (( DRY_RUN )); then
        info "${#missing[@]} fehlend: ${missing[*]}"
        skip "dry-run: keine Installation"
    else
        info "${#missing[@]} fehlend: ${missing[*]}"
        if paru -S --needed --noconfirm "${missing[@]}"; then
            ok "${#missing[@]} Pakete installiert"
            note "${#missing[@]} Pakete installiert"
        else
            # Einzeln nachziehen, damit ein kaputtes AUR-Paket nicht den Rest blockiert.
            warn "Sammel-Installation fehlgeschlagen — versuche es paketweise"
            local failed=()
            for p in "${missing[@]}"; do
                paru -S --needed --noconfirm "$p" &>/dev/null || failed+=("$p")
            done
            if (( ${#failed[@]} )); then
                warn "nicht installiert: ${failed[*]}"
                warn "bei 404 beim Herunterladen: 'paru -Syu' und dann dieses Script erneut"
            else
                ok "paketweise durchgelaufen"; note "${#missing[@]} Pakete installiert"
            fi
        fi
    fi

    # Fish als Login-Shell — die Config im Repo setzt darauf auf.
    # id -un statt $USER: die Variable ist nicht überall gesetzt, und mit
    # `set -u` liefert sie dann still einen leeren Vergleich.
    if ! login_shell_is_fish; then
        # chsh fragt selbst nach dem Passwort — über sudo läuft es mit dem
        # Ticket von oben durch, sonst stünde hier doch wieder eine Rückfrage.
        if (( SET_LOGIN_SHELL && ! DRY_RUN )); then
            if sudo chsh -s "$(command -v fish)" "$(id -un)"; then
                ok "Login-Shell = fish"; note "Login-Shell auf fish gesetzt"; NEEDS_RELOGIN=1
            else
                warn "chsh fehlgeschlagen"
            fi
        fi
    else
        skip "Login-Shell bereits fish"
    fi
}

# ======================================================================
# Schritt 1b — Bitwarden-Extension für Helium erzwingen
# ======================================================================
# Chromium-Bordmittel statt Handarbeit im Browser: Helium ist nicht
# umgebrandet, was Policies angeht — es liest wie Chromium
# /etc/chromium/policies/managed/*.json beim Start und installiert alles in
# ExtensionInstallForcelist automatisch, ohne dass der Nutzer je den
# Chrome Web Store aufrufen muss. Ein installiertes Chromium läse dieselbe
# Datei mit, was hier nicht stört.
BW_EXT_ID="nngceckbapebfimnlniiiahkandclblb"
BW_EXT_UPDATE_URL="https://clients2.google.com/service/update2/crx"
BW_POLICY="/etc/chromium/policies/managed/sencium-bitwarden.json"

install_helium_bitwarden_extension() {
    step "Bitwarden-Extension (Helium)"

    if ! command -v helium-browser &>/dev/null; then
        skip "Helium nicht installiert"
        return
    fi

    local want; want="$(printf '{"ExtensionInstallForcelist": ["%s;%s"]}' "$BW_EXT_ID" "$BW_EXT_UPDATE_URL")"
    if [[ "$(cat "$BW_POLICY" 2>/dev/null)" == "$want" ]]; then
        skip "$BW_POLICY gesetzt"
    elif (( DRY_RUN )); then
        info "dry-run: $BW_POLICY würde Bitwarden-Extension erzwingen"
    elif sudo mkdir -p "$(dirname "$BW_POLICY")" && printf '%s\n' "$want" | sudo tee "$BW_POLICY" >/dev/null; then
        ok "$BW_POLICY"; note "Bitwarden-Extension für Helium erzwungen"
        info "greift beim nächsten Start von Helium"
    else
        err "$BW_POLICY konnte nicht geschrieben werden"
    fi
}

# ======================================================================
# Schritt 1c — Standardanwendungen (Browser, Mail)
# ======================================================================
# xdg-settings kennt nur den Browser; den Mail-Client (und den Browser ein
# zweites Mal, für Programme, die an xdg-settings vorbei direkt die Mimetypes
# aus mimeapps.list lesen) setzt xdg-mime.
set_default_apps() {
    step "Standardanwendungen"

    if command -v helium-browser &>/dev/null; then
        if [[ "$(xdg-settings get default-web-browser 2>/dev/null)" == "helium.desktop" ]]; then
            skip "Helium ist schon Standardbrowser"
        elif (( DRY_RUN )); then
            info "dry-run: Helium würde Standardbrowser werden"
        else
            xdg-settings set default-web-browser helium.desktop
            xdg-mime default helium.desktop text/html x-scheme-handler/http x-scheme-handler/https
            ok "Helium als Standardbrowser gesetzt"; note "Helium als Standardbrowser gesetzt"
        fi
    else
        skip "Helium nicht installiert"
    fi

    if command -v thunderbird &>/dev/null; then
        if [[ "$(xdg-mime query default x-scheme-handler/mailto 2>/dev/null)" == "thunderbird.desktop" ]]; then
            skip "Thunderbird ist schon Standard-Mailclient"
        elif (( DRY_RUN )); then
            info "dry-run: Thunderbird würde Standard-Mailclient werden"
        else
            xdg-mime default thunderbird.desktop x-scheme-handler/mailto message/rfc822
            ok "Thunderbird als Standard-Mailclient gesetzt"; note "Thunderbird als Standard-Mailclient gesetzt"
        fi
    else
        skip "Thunderbird nicht installiert"
    fi
}

# ======================================================================
# Schritt 2 — Widgets von Upstream aktualisieren (optional)
# ======================================================================
refresh_widgets_from_upstream() {
    local manifest="$SENCIUM_DIR/widgets/upstream.tsv"
    [[ -f "$manifest" ]] || { warn "widgets/upstream.tsv fehlt — überspringe Upstream-Update"; return; }

    step "Widgets von Upstream aktualisieren"

    for t in git rsync; do
        command -v "$t" &>/dev/null || { err "$t fehlt — Upstream-Update nicht möglich"; return; }
    done
    mkdir -p "$CACHE_DIR" || { err "Cache-Verzeichnis nicht anlegbar: $CACHE_DIR"; return; }

    # Der Sync überschreibt die Quellen hart. Eigene Änderungen, die noch nicht
    # committet sind, wären danach weg — deshalb vorher nachsehen.
    # Doppelter Boden — abgefragt wird das in collect_answers, bevor der Lauf
    # losgeht. Wer hier landet, hätte gleich Dateien verloren.
    if widgets_dirty; then
        err "widgets/ hat uncommittete Änderungen — Sync abgebrochen"
        return
    fi

    local name url dest
    while IFS=$'\t' read -r name url; do
        [[ -z "${name:-}" || "$name" == \#* ]] && continue
        # Manifest ist zwar unsere eigene Datei, aber ein Tippfehler mit / oder
        # .. würde rsync --delete außerhalb von widgets/ ansetzen.
        if [[ -z "${url:-}" || "$name" == */* || "$name" == *..* ]]; then
            err "unbrauchbare Zeile in upstream.tsv: '$name'"
            continue
        fi
        dest="$SENCIUM_DIR/widgets/$name"
        info "$name ← $url"
        if (( DRY_RUN )); then skip "dry-run"; continue; fi

        rm -rf "${CACHE_DIR:?}/$name"
        if ! git clone --depth 1 --quiet "$url" "$CACHE_DIR/$name"; then
            err "Clone fehlgeschlagen: $url (behalte die Version im Repo)"
            continue
        fi
        rm -rf "$CACHE_DIR/$name/.git"
        # --delete, damit im Upstream entfernte Dateien auch hier verschwinden.
        if rsync -a --delete "$CACHE_DIR/$name/" "$dest/"; then
            ok "$name auf Upstream-Stand"
            note "Widget-Quellen aktualisiert: $name"
        else
            err "rsync fehlgeschlagen: $name"
        fi
        rm -rf "${CACHE_DIR:?}/$name"
    done < "$manifest"

    say ""
    info "Änderungen an den Widget-Quellen liegen jetzt im Working Tree —"
    info "mit ${B}git status${R} prüfen und committen, wenn sie passen."
}

# ======================================================================
# Schritt 3 — Plasmoids installieren
# ======================================================================
install_widgets() {
    step "Plasma-Widgets"

    local tool_missing=0
    for t in kpackagetool6 jq; do
        command -v "$t" &>/dev/null || { warn "$t nicht gefunden — Widgets übersprungen"; tool_missing=1; }
    done
    (( tool_missing )) && return

    local entry dir glob pkg id action out installed count=0 found
    for entry in "${WIDGET_SOURCES[@]}"; do
        dir="${entry%%|*}"; glob="${entry##*|}"
        [[ -d "$SENCIUM_DIR/$dir" ]] || { warn "$dir fehlt im Repo"; continue; }
        found=0

        # shellcheck disable=SC2086  # $glob soll expandieren
        for pkg in "$SENCIUM_DIR/$dir"/$glob; do
            [[ -f "$pkg/metadata.json" ]] || continue
            found=1
            id="$(jq -r '.KPlugin.Id // empty' "$pkg/metadata.json" 2>/dev/null)"
            [[ -n "$id" ]] || { err "keine Plugin-Id in ${pkg#"$SENCIUM_DIR"/}/metadata.json"; continue; }

            # kpackagetool6 kopiert das Paketverzeichnis unverändert. Ist es
            # schon deckungsgleich, sparen wir uns den Aufruf — sonst würde
            # jeder Lauf einen Plasma-Neustart anfordern, obwohl nichts neu ist.
            installed="$HOME/.local/share/plasma/plasmoids/$id"
            if [[ -d "$installed" ]]; then
                if diff -rq "$pkg" "$installed" &>/dev/null; then
                    skip "$id aktuell"
                    continue
                fi
                action="-u"
            else
                action="-i"
            fi

            if (( DRY_RUN )); then
                skip "dry-run: $id ($([[ $action == -i ]] && echo neu || echo update))"
                continue
            fi

            if out="$(kpackagetool6 --type=Plasma/Applet "$action" "$pkg" 2>&1)"; then
                if [[ "$action" == "-i" ]]; then
                    ok "$id installiert"; note "Widget installiert: $id"
                else
                    ok "$id aktualisiert"
                fi
                NEEDS_PLASMA_RESTART=1
                ((count++))
            else
                # Meldung des Tools mitgeben, sonst rät man beim Debuggen.
                err "$id fehlgeschlagen: $(printf '%s' "$out" | tail -1)"
            fi
        done

        # Leeres Quellverzeichnis heißt meist: Vendor-Sync ist schiefgegangen.
        (( found )) || err "$dir/$glob enthält keine Plasmoids — Quellen unvollständig?"
    done
    (( count || DRY_RUN )) || skip "keine Widgets verarbeitet"
}

# ======================================================================
# Schritt 4 — Themes
# ======================================================================
install_themes() {
    step "Themes (Fensterdeko, Splash, Farbschemata)"

    local entry src dst
    for entry in "${THEME_ASSETS[@]}"; do
        src="$SENCIUM_DIR/${entry%%|*}"; dst="$HOME/${entry##*|}"
        [[ -d "$src" ]] || { warn "${entry%%|*} fehlt im Repo"; continue; }
        if [[ -d "$dst" ]] && diff -rq "$src" "$dst" &>/dev/null; then
            skip "$(basename "$dst") aktuell"
            continue
        fi
        if (( DRY_RUN )); then info "dry-run: $(basename "$dst") würde aktualisiert"; continue; fi
        mkdir -p "$(dirname "$dst")"
        if rsync -a --delete "$src/" "$dst/"; then
            ok "$(basename "$dst")"; note "Theme aktualisiert: $(basename "$dst")"
        else
            err "$(basename "$dst") fehlgeschlagen"
        fi
    done

    # Farbschemata (Plasma) und Konsole-Schemata sind Einzeldateien.
    local f dstdir
    for f in "$SENCIUM_DIR"/themes/color-schemes/*.colors; do
        [[ -f "$f" ]] || continue
        dstdir="$HOME/.local/share/color-schemes"
        if cmp -s "$f" "$dstdir/$(basename "$f")"; then skip "$(basename "$f") aktuell"; continue; fi
        (( DRY_RUN )) && { info "dry-run: $(basename "$f")"; continue; }
        mkdir -p "$dstdir"
        if cp -f "$f" "$dstdir/"; then
            ok "$(basename "$f")"; note "Farbschema: $(basename "$f")"
        else
            err "$(basename "$f") fehlgeschlagen"
        fi
    done
    # Nicht nur *.colorscheme: ein Farbschema allein wird von Konsole nie
    # angezeigt: es braucht ein Profil, das es auswählt (Sencium.profile), und
    # konsolerc, das dieses Profil als Default setzt. Beide liegen hier.
    for f in "$SENCIUM_DIR"/themes/konsole/*; do
        [[ -f "$f" ]] || continue
        dstdir="$HOME/.local/share/konsole"
        if cmp -s "$f" "$dstdir/$(basename "$f")"; then skip "$(basename "$f") aktuell"; continue; fi
        (( DRY_RUN )) && { info "dry-run: $(basename "$f")"; continue; }
        mkdir -p "$dstdir"
        if cp -f "$f" "$dstdir/"; then
            ok "$(basename "$f")"; note "Konsole-Schema: $(basename "$f")"
        else
            err "$(basename "$f") fehlgeschlagen"
        fi
    done
}

# ======================================================================
# Schritt 5 — Configs deployen
# ======================================================================
deploy_links() {
    step "App-Configs (Symlinks ins Repo)"

    local entry src dst
    for entry in "${LINKS[@]}"; do
        src="$SENCIUM_DIR/${entry%%|*}"; dst="$HOME/${entry##*|}"
        [[ -e "$src" ]] || { warn "${entry%%|*} fehlt im Repo"; continue; }

        if [[ -L "$dst" && "$(readlink -f "$dst")" == "$(readlink -f "$src")" ]]; then
            skip "${entry##*|} bereits verlinkt"
            continue
        fi
        # Ein Symlink ersetzt das ganze Verzeichnis. Ist die Live-Fassung
        # reicher als die im Repo, verschluckt das Verlinken Dateien — genau so
        # sind hier einmal micros 146 syntax/-Dateien verschwunden. Also vorher
        # nachzählen und Ross und Reiter nennen.
        if [[ -d "$dst" && ! -L "$dst" && -d "$src" ]]; then
            local rel; local -a extra=()
            while IFS= read -r rel; do
                [[ -e "$src/$rel" ]] || extra+=("$rel")
            done < <(cd "$dst" && find . -type f -printf '%P\n' 2>/dev/null)
            if (( ${#extra[@]} )); then
                warn "${entry##*|}: ${#extra[@]} Datei(en) nur im System, nicht im Repo"
                warn "  z.B. ${extra[*]:0:3}"
                warn "  → liegen im Backup; ins Repo übernehmen, sonst sind sie weg"
            fi
        fi

        if (( DRY_RUN )); then info "dry-run: ${entry##*|} → Symlink"; continue; fi

        if [[ -e "$dst" || -L "$dst" ]]; then
            # Ohne funktionierendes Backup wird hier nichts gelöscht.
            backup_file "$dst" || continue
            rm -rf "$dst"
            info "vorhandene ${entry##*|} gesichert"
        fi
        mkdir -p "$(dirname "$dst")"
        if ln -s "$src" "$dst"; then
            ok "${entry##*|} → ${entry%%|*}"; note "verlinkt: ${entry##*|}"
        else
            err "Symlink fehlgeschlagen: $dst"
        fi
    done
}

deploy_copies() {
    step "KDE-/GTK-Configs (Kopie)"

    local entry src dst target tmp
    for entry in "${COPIES[@]}"; do
        src="$SENCIUM_DIR/${entry%%|*}"; target="${entry##*|}"; dst="$HOME/$target"
        [[ -f "$src" ]] || { warn "${entry%%|*} fehlt im Repo"; continue; }

        tmp="$(mktemp)"
        rendered "$src" "$target" > "$tmp"

        if cmp -s "$tmp" "$dst"; then
            skip "$target identisch"
            rm -f "$tmp"; continue
        fi
        # Diese drei gehören dem laufenden plasmashell — siehe stop_plasmashell.
        case "$target" in
            .config/plasma-org.kde.plasma.desktop-appletsrc|.config/plasmashellrc|.config/plasmarc)
                if (( ! RESTART_PLASMA )) && plasmashell_running; then
                    warn "$target übersprungen — ohne Plasma-Neustart stünden"
                    warn "  hinterher die alten Panels neben den neuen"
                    rm -f "$tmp"; continue
                fi
                NEEDS_PLASMA_RESTART=1
                stop_plasmashell ;;
        esac

        if (( DRY_RUN )); then
            info "dry-run: $target würde überschrieben"
            rm -f "$tmp"; continue
        fi

        local mode=600
        if [[ -f "$dst" ]]; then
            backup_file "$dst" || { rm -f "$tmp"; continue; }
            warn "$target weicht ab — Backup angelegt, wird überschrieben"
            # Rechte der vorhandenen Datei behalten, statt sie umzubiegen.
            mode="$(stat -c '%a' "$dst" 2>/dev/null)" || mode=600
        fi
        mkdir -p "$(dirname "$dst")"
        # Panel-Dateien explizit löschen statt nur überschreiben: plasmashell
        # steht bereits (stop_plasmashell oben), das alte Panel soll wirklich
        # weg sein und nicht bloß von install überschrieben werden.
        case "$target" in
            .config/plasma-org.kde.plasma.desktop-appletsrc|.config/plasmashellrc|.config/plasmarc)
                rm -f "$dst" ;;
        esac
        if install -m "$mode" "$tmp" "$dst"; then
            ok "$target"; note "Config gesetzt: $target"
            case "$(basename "$target")" in
                kdeglobals|kwinrc|kcminputrc) NEEDS_RELOGIN=1 ;;
                kglobalshortcutsrc)
                    # kglobalaccel hält Shortcuts im Speicher wie plasmashell
                    # die Panels — ohne Neustart bleibt z.B. Meta+V (Clipboard-
                    # Verlauf) auf dem alten Stand. try-restart ist ein No-Op,
                    # falls der Dienst gerade nicht läuft.
                    systemctl --user try-restart plasma-kglobalaccel.service &>/dev/null
                    NEEDS_RELOGIN=1 ;;
            esac
        else
            err "$target fehlgeschlagen"
        fi
        rm -f "$tmp"
    done
}

# ======================================================================
# Schritt 5b — Login-Screen (SDDM)
# ======================================================================
# Der einzige Schritt außerhalb von $HOME: Theme nach /usr/share/sddm/themes,
# Auswahl nach /etc/sddm.conf.d, und der Wechsel weg von plasma-login-manager.
install_sddm_theme() {
    step "Login-Screen (SDDM)"

    local src="$SENCIUM_DIR/themes/sddm/$SDDM_THEME"
    [[ -d "$src" ]] || { warn "themes/sddm/$SDDM_THEME fehlt im Repo"; return; }

    if ! command -v sddm &>/dev/null; then
        warn "sddm nicht installiert — Login-Theme übersprungen"
        return
    fi

    # --- Theme-Dateien ---
    # Gelesen wird ohne sudo, sonst fragt schon ein dry-run nach dem Passwort.
    local dst="/usr/share/sddm/themes/$SDDM_THEME"
    if diff -rq "$src" "$dst" &>/dev/null; then
        skip "$SDDM_THEME aktuell"
    elif (( DRY_RUN )); then
        info "dry-run: $SDDM_THEME → $dst"
    elif sudo rsync -a --delete "$src/" "$dst/"; then
        ok "$SDDM_THEME → $dst"; note "SDDM-Theme installiert: $SDDM_THEME"
    else
        err "Kopieren nach $dst fehlgeschlagen"
        return
    fi

    # --- Fonts ---
    # SilentSDDM lädt "RedHatDisplay" nicht relativ aus dem Theme-Ordner,
    # sondern per Fontfamilie — die muss also systemweit installiert sein.
    # SDDM läuft ohne Benutzer-Session, ~/.local/share/fonts erreicht es nicht.
    local fdst="/usr/share/fonts/sencium-sddm"
    if diff -rq "$src/fonts" "$fdst" &>/dev/null; then
        skip "Schrift aktuell"
    elif (( DRY_RUN )); then
        info "dry-run: Schrift → $fdst"
    elif sudo rsync -a --delete "$src/fonts/" "$fdst/" && sudo fc-cache -f "$fdst" &>/dev/null; then
        ok "Schrift → $fdst"; note "SDDM-Schrift installiert"
    else
        warn "Schrift-Installation fehlgeschlagen — Theme zeigt dann eine Fallback-Schrift"
    fi

    # --- Theme auswählen ---
    # InputMethod/GreeterEnvironment sind kein Nice-to-have: ohne sie findet
    # Qt Virtual Keyboard seinen Stil unter components/ nicht, siehe
    # SilentSDDMs eigenes install.sh (apply_theme).
    local conf="/etc/sddm.conf.d/10-sencium.conf"
    local want="[Theme]
Current=$SDDM_THEME

[General]
InputMethod=qtvirtualkeyboard
GreeterEnvironment=QML2_IMPORT_PATH=$dst/components/,QT_IM_MODULE=qtvirtualkeyboard"
    if [[ "$(cat "$conf" 2>/dev/null)" == "$want" ]]; then
        skip "$conf gesetzt"
    elif (( DRY_RUN )); then
        info "dry-run: $conf würde auf $SDDM_THEME gesetzt"
    elif sudo mkdir -p /etc/sddm.conf.d && printf '%s\n' "$want" | sudo tee "$conf" >/dev/null; then
        ok "$conf"; note "SDDM-Theme aktiviert: $SDDM_THEME"
    else
        err "$conf konnte nicht geschrieben werden"
    fi

    # --- Display-Manager umstellen ---
    local current_dm=""
    [[ -L /etc/systemd/system/display-manager.service ]] \
        && current_dm="$(basename "$(readlink -f /etc/systemd/system/display-manager.service)")"

    # Ohne SDDM als Login-Manager wäre das Theme wirkungslos — also ohne
    # Rückfrage. Zurück geht es mit dem Befehl, der unten ausgegeben wird.
    if [[ "$current_dm" == "sddm.service" ]]; then
        skip "SDDM ist bereits der Login-Manager"
    elif (( DRY_RUN )); then
        info "dry-run: Wechsel von ${current_dm:-?} auf sddm.service"
    else
        sudo systemctl disable plasmalogin.service &>/dev/null
        if sudo systemctl enable sddm.service &>/dev/null; then
            ok "SDDM aktiviert — greift beim nächsten Neustart"
            info "zurück: sudo systemctl disable sddm && sudo systemctl enable plasmalogin"
            note "Login-Manager auf SDDM umgestellt"
            NEEDS_REBOOT=1
        else
            # Lieber der alte Login-Screen als gar keiner.
            err "SDDM ließ sich nicht aktivieren — stelle plasmalogin wieder her"
            sudo systemctl enable plasmalogin.service &>/dev/null
        fi
    fi
}

# ======================================================================
# Schritt 5c — Zeigerbeschleunigung & Scrollrichtung
# ======================================================================
# Der Zeiger soll der Hand folgen, nicht der Geschwindigkeit: Profil "flat"
# statt "adaptiv". Das Touchpad soll zusätzlich natürlich scrollen (Inhalt
# folgt den Fingern, wie auf dem Handy). KDE kennt dafür keinen globalen
# Schalter — die Einstellung hängt unter Wayland an Hersteller-ID, Produkt-ID
# und Gerätenamen. Eine Geräteliste im Repo wäre also nur für genau diese
# Maschine richtig, deshalb fragen wir KWin zur Laufzeit nach den tatsächlich
# angeschlossenen Zeigern.
#
# Geschrieben wird bewusst doppelt: kwriteconfig6 für die Datei, D-Bus für die
# laufende Sitzung. KWin schreibt zwar selbst nach kcminputrc, aber nur wenn
# sich der Wert ändert — nach dem Deploy der Repo-Fassung kann der Eintrag also
# fehlen, obwohl KWin ihn längst anwendet, und wäre nach dem Abmelden weg.
kwin_input_prop() {
    # <sysname> <property> -> nackter Wert, ohne die gdbus-Verpackung "(<x>,)"
    local raw
    raw="$(gdbus call --session --dest org.kde.KWin \
             --object-path "/org/kde/KWin/InputDevice/$1" \
             --method org.freedesktop.DBus.Properties.Get \
             org.kde.KWin.InputDevice "$2" 2>/dev/null)" || return 1
    raw="${raw#\(<}"; raw="${raw%>,\)}"
    raw="${raw#uint32 }"; raw="${raw#\'}"; raw="${raw%\'}"
    printf '%s' "$raw"
}

apply_pointer_settings() {
    step "Zeigerbeschleunigung & Scrollrichtung"

    if [[ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
        skip "keine laufende Sitzung — greift beim nächsten Lauf im Desktop"
        return
    fi
    local t
    for t in gdbus kwriteconfig6; do
        command -v "$t" &>/dev/null || { warn "$t nicht gefunden — Zeiger unverändert"; return; }
    done

    local list
    list="$(gdbus call --session --dest org.kde.KWin \
              --object-path /org/kde/KWin/InputDevice \
              --method org.kde.KWin.InputDeviceManager.ListPointers 2>/dev/null)" \
        || { warn "KWin nicht erreichbar — Zeigerbeschleunigung unverändert"; return; }

    local -a devs=()
    mapfile -t devs < <(printf '%s' "$list" | grep -o "'[^']*'" | tr -d "'")
    (( ${#devs[@]} )) || { warn "KWin meldet keine Zeigergeräte"; return; }

    local dev name vendor product touched=0 seen=0
    for dev in "${devs[@]}"; do
        # Tastaturen und Consumer-Control-Geräte hängen mit an der Zeigerliste,
        # können aber gar nicht beschleunigen.
        [[ "$(kwin_input_prop "$dev" supportsPointerAccelerationProfileFlat)" == true ]] || continue
        name="$(kwin_input_prop "$dev" name)"
        ((seen++))

        # Nur fürs Touchpad — bei einer Maus liefe das Mausrad sonst verkehrt
        # herum, das will hier niemand.
        local is_touchpad=0
        [[ "$name" == *[Tt]ouchpad* && "$(kwin_input_prop "$dev" supportsNaturalScroll)" == true ]] && is_touchpad=1

        if (( DRY_RUN )); then
            if [[ "$(kwin_input_prop "$dev" pointerAccelerationProfileFlat)" == true ]]; then
                skip "$name: schon ohne Beschleunigung"
            else
                info "dry-run: $name → ohne Beschleunigung"
            fi
            if (( is_touchpad )); then
                if [[ "$(kwin_input_prop "$dev" naturalScroll)" == true ]]; then
                    skip "$name: scrollt schon natürlich"
                else
                    info "dry-run: $name → natürliche Scrollrichtung"
                fi
            fi
            continue
        fi

        vendor="$(kwin_input_prop "$dev" vendor)"
        product="$(kwin_input_prop "$dev" product)"
        kwriteconfig6 --file kcminputrc \
            --group Libinput --group "$vendor" --group "$product" --group "$name" \
            --key PointerAccelerationProfile 1

        if [[ "$(kwin_input_prop "$dev" pointerAccelerationProfileFlat)" == true ]]; then
            skip "$name: schon ohne Beschleunigung"
        elif gdbus call --session --dest org.kde.KWin \
             --object-path "/org/kde/KWin/InputDevice/$dev" \
             --method org.freedesktop.DBus.Properties.Set \
             org.kde.KWin.InputDevice pointerAccelerationProfileFlat "<true>" &>/dev/null; then
            ok "$name: Beschleunigung aus"
            note "Zeigerbeschleunigung aus: $name"
            ((touched++))
        else
            err "$name: Beschleunigung ließ sich nicht abschalten"
        fi

        (( is_touchpad )) || continue
        kwriteconfig6 --file kcminputrc \
            --group Libinput --group "$vendor" --group "$product" --group "$name" \
            --key NaturalScroll true
        if [[ "$(kwin_input_prop "$dev" naturalScroll)" == true ]]; then
            skip "$name: scrollt schon natürlich"
        elif gdbus call --session --dest org.kde.KWin \
             --object-path "/org/kde/KWin/InputDevice/$dev" \
             --method org.freedesktop.DBus.Properties.Set \
             org.kde.KWin.InputDevice naturalScroll "<true>" &>/dev/null; then
            ok "$name: natürliche Scrollrichtung"
            note "Natürliche Scrollrichtung: $name"
            ((touched++))
        else
            err "$name: Scrollrichtung ließ sich nicht umstellen"
        fi
    done

    (( seen )) || skip "kein Zeigergerät, das Beschleunigung kennt"
    if (( touched )); then
        info "Die Geräteeinträge stehen jetzt in ~/.config/kcminputrc —"
        info "  ./install.sh save holt sie ins Repo."
    fi
}

# ======================================================================
# Schritt 5d — Plasma neu starten
# ======================================================================
restart_plasma() {
    (( PLASMA_STOPPED || NEEDS_PLASMA_RESTART )) || return 0
    step "Plasma neu starten"

    if (( DRY_RUN )); then
        info "dry-run: plasmashell würde beendet, dann neu gestartet"
        return
    fi

    # Widgets bringen eigene Fonts mit (ndot, ntype82) — vor dem Start, sonst
    # zeichnet die frische Shell noch mit dem alten Bestand.
    command -v fc-cache &>/dev/null && fc-cache -f &>/dev/null && ok "Font-Cache aktualisiert"

    # Wurde plasmashell fürs Schreiben der Panel-Config beendet, führt kein Weg
    # daran vorbei: ohne Start bleibt der Desktop leer.
    if (( ! PLASMA_STOPPED )); then
        if ! plasmashell_running; then
            skip "keine laufende Plasma-Sitzung"
            return
        fi
        if (( ! RESTART_PLASMA )); then
            info "Neue Widgets greifen nach: kquitapp6 plasmashell && (plasmashell &)"
            return
        fi
        stop_plasmashell
    fi

    (( PLASMA_STOPPED )) && start_plasmashell
}

# ======================================================================
# Schritt 6 — Wallpaper
# ======================================================================
apply_wallpaper() {
    step "Wallpaper"

    # Welches Bild aktiv sein soll, steht in der appletsrc im Repo.
    local wp
    wp="$(grep -m1 '^Image=' "$SENCIUM_DIR/config/kde/plasma-org.kde.plasma.desktop-appletsrc" 2>/dev/null \
          | sed -e 's/^Image=//' -e 's|^file://||' -e "s|__SENCIUM_DIR__|$SENCIUM_DIR|g")"

    if [[ -z "$wp" || ! -f "$wp" ]]; then
        skip "kein Wallpaper im Repo hinterlegt"
        return
    fi
    if (( DRY_RUN )); then info "dry-run: $(basename "$wp")"; return; fi

    if command -v plasma-apply-wallpaperimage &>/dev/null && [[ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]]; then
        if plasma-apply-wallpaperimage "$wp" &>/dev/null; then
            ok "$(basename "$wp")"
        else
            warn "Wallpaper konnte nicht gesetzt werden — greift spätestens nach dem Plasma-Neustart"
        fi
    else
        skip "keine laufende Plasma-Sitzung — Wallpaper kommt aus der appletsrc"
    fi
}

# ======================================================================
# Schritt 7 — SSH-Agent von Bitwarden
# ======================================================================
# Zwei Stellen, weil keine davon allein reicht:
#   config/environment.d/…  -> systemd-User-Session, also alle GUI-Programme
#   ~/.ssh/config           -> greift auch dort, wo die Variable nicht ankommt
# Die Shell selbst bleibt bewusst unangetastet; ssh liest den IdentityAgent
# aus der Config, dafür braucht es SSH_AUTH_SOCK im Terminal nicht.
# Der Agent selbst wird in der Bitwarden-App eingeschaltet, das geht nur per
# GUI — data.json ist der verschlüsselte Tresor und wird hier nicht angefasst.
setup_ssh_agent() {
    step "SSH-Agent (Bitwarden)"

    local cfg="$HOME/.ssh/config"
    local begin="# >>> sencium: bitwarden ssh agent >>>"
    local end="# <<< sencium: bitwarden ssh agent <<<"
    local block tmp
    block="$begin
# SSH-Keys liegen im Bitwarden-Tresor. Der Block steht bewusst am Ende:
# ssh nimmt pro Option den ersten Treffer, spezifischere Host-Einträge
# weiter oben gewinnen also weiterhin.
Host *
    IdentityAgent $BW_SSH_SOCK
$end"

    if (( DRY_RUN )); then
        info "dry-run: IdentityAgent-Block in ~/.ssh/config"
    else
        mkdir -p "$HOME/.ssh" && chmod 700 "$HOME/.ssh"
        # Eine Datei, die es vorher nicht gab, muss auch nicht gesichert werden.
        local existed=1
        [[ -f "$cfg" ]] || { : > "$cfg"; chmod 600 "$cfg"; existed=0; }

        if grep -qF "$begin" "$cfg"; then
            # Block ist schon da — Inhalt zwischen den Markern erneuern,
            # alles andere in der Datei bleibt unangetastet.
            tmp="$(mktemp)"
            awk -v b="$begin" -v e="$end" -v blk="$block" '
                $0 == b { inblk = 1; print blk; next }
                $0 == e { inblk = 0; next }
                !inblk  { print }
            ' "$cfg" > "$tmp"
            if cmp -s "$tmp" "$cfg"; then
                skip "~/.ssh/config bereits eingerichtet"
            else
                backup_file "$cfg"
                cat "$tmp" > "$cfg"
                ok "~/.ssh/config aktualisiert"; note "SSH-Agent in ~/.ssh/config"
            fi
            rm -f "$tmp"
        else
            (( existed )) && { backup_file "$cfg" || return 1; }
            [[ -s "$cfg" ]] && printf '\n' >> "$cfg"
            printf '%s\n' "$block" >> "$cfg"
            chmod 600 "$cfg"
            ok "IdentityAgent in ~/.ssh/config eingetragen"; note "SSH-Agent in ~/.ssh/config"
        fi
    fi

    if [[ -S "$BW_SSH_SOCK" ]]; then
        ok "Agent-Socket erreichbar"
    else
        warn "Kein Agent-Socket — in Bitwarden unter Einstellungen → SSH-Agent einschalten"
        NEEDS_RELOGIN=1
    fi
}

# ======================================================================
# Schritt 7b — Helium: Autofill-Shortcut & Hintergrund
# ======================================================================
# Beides lebt im Profil statt in einer Config-Datei. Helium schreibt
# Preferences beim Beenden komplett neu — eine Änderung unter dem laufenden
# Browser wäre gleich wieder weg, also nur bei geschlossenem Helium.
# Bitwarden schlägt Ctrl+Shift+L für Autofill vor, Helium übernimmt den
# Vorschlag aber nicht und lässt die Taste leer. Unter Linux schützt Chromium
# diese Einträge nicht per MAC (Secure Preferences), direkt setzen geht also.
HELIUM_PROFILE="$HOME/.config/net.imput.helium/Default"
HELIUM_BG="wallpapers/Static/cubes-teal-magenta.jpg"
HELIUM_AUTOFILL_KEY="linux:Ctrl+Shift+L"

helium_prefs_ok() {
    jq -e --arg id "$BW_EXT_ID" --arg key "$HELIUM_AUTOFILL_KEY" '
        .ntp.custom_background_local_to_device == true
        and (.extensions.commands[$key] // {} | .command_name == "autofill_login" and .extension == $id)
        and ([.extensions.commands // {} | .[] | select(.extension == $id and .command_name == "autofill_login")] | length == 1)
    ' "$HELIUM_PROFILE/Preferences" &>/dev/null
}

# Preferences so ausgeben, wie sie nach dem Schritt aussehen soll: eine
# eventuell anders belegte Autofill-Taste fliegt raus, Ctrl+Shift+L kommt rein.
helium_prefs_filter() {
    jq -c --arg id "$BW_EXT_ID" --arg key "$HELIUM_AUTOFILL_KEY" '
        .ntp.custom_background_local_to_device = true
        | .extensions.commands = ((.extensions.commands // {})
            | with_entries(select(.value.extension != $id or .value.command_name != "autofill_login"))
            | .[$key] = {command_name: "autofill_login", extension: $id, global: false})
    ' "$HELIUM_PROFILE/Preferences"
}

setup_helium_profile() {
    step "Helium (Autofill-Shortcut, Hintergrund)"

    if ! command -v helium-browser &>/dev/null; then
        skip "Helium nicht installiert"; return
    fi
    if [[ ! -f "$HELIUM_PROFILE/Preferences" ]]; then
        skip "noch kein Helium-Profil — Helium einmal starten, dann ./install.sh erneut"
        return
    fi
    command -v jq &>/dev/null || { warn "jq fehlt — Helium-Profil unverändert"; return; }

    local src="$SENCIUM_DIR/$HELIUM_BG" bg_ok=1 prefs_ok=1 tmp
    [[ -f "$src" ]] || { warn "$HELIUM_BG fehlt im Repo"; return; }
    cmp -s "$src" "$HELIUM_PROFILE/background.jpg" || bg_ok=0
    helium_prefs_ok || prefs_ok=0

    if (( bg_ok && prefs_ok )); then
        skip "Ctrl+Shift+L und Hintergrund bereits gesetzt"; return
    fi
    if (( DRY_RUN )); then
        (( bg_ok ))    || info "dry-run: Hintergrund würde gesetzt"
        (( prefs_ok )) || info "dry-run: Ctrl+Shift+L → Bitwarden-Autofill"
        return
    fi
    if pgrep -x helium &>/dev/null; then
        warn "Helium läuft — Profil unverändert. Helium schließen, dann ./install.sh erneut"
        return
    fi

    if (( ! bg_ok )); then
        backup_file "$HELIUM_PROFILE/background.jpg" || return
        if install -m 600 "$src" "$HELIUM_PROFILE/background.jpg"; then
            ok "Hintergrund gesetzt"; note "Helium-Hintergrund gesetzt"
        else
            err "Helium-Hintergrund konnte nicht kopiert werden"
        fi
    fi
    if (( ! prefs_ok )); then
        backup_file "$HELIUM_PROFILE/Preferences" || return
        tmp="$(mktemp)"
        if helium_prefs_filter > "$tmp" && [[ -s "$tmp" ]] \
           && install -m 600 "$tmp" "$HELIUM_PROFILE/Preferences"; then
            ok "Ctrl+Shift+L → Bitwarden-Autofill"; note "Helium: Ctrl+Shift+L für Bitwarden-Autofill"
        else
            err "Helium-Preferences konnten nicht geschrieben werden"
        fi
        rm -f "$tmp"
    fi
}

# ======================================================================
# Schritt 8 — Nachbereitung
# ======================================================================
finish() {
    step "Nachbereitung"

    # --- Zusammenfassung ---
    printf '\n%s%s%s\n' "$B" "─── Zusammenfassung ───────────────────────────────" "$R"
    if (( ${#CHANGED[@]} == 0 )); then
        ok "Nichts zu tun — System war schon auf dem Stand des Repos."
    else
        say "Geändert (${#CHANGED[@]}):"
        local c
        for c in "${CHANGED[@]}"; do printf '  %s•%s %s\n' "$GRN" "$R" "$c"; done
    fi

    if (( ${#WARNINGS[@]} )); then
        printf '\n%sWarnungen (%d):%s\n' "$YLW" "${#WARNINGS[@]}" "$R"
        local w
        for w in "${WARNINGS[@]}"; do printf '  %s!%s %s\n' "$YLW" "$R" "$w"; done
    fi

    [[ -d "$BACKUP_DIR" ]] && { printf '\n'; info "Backups überschriebener Dateien: $BACKUP_DIR"; }

    if (( NEEDS_RELOGIN )); then
        printf '\n'
        info "Für Farbschema, Cursor und Fensterdeko einmal ab- und wieder anmelden."
    fi
    if (( NEEDS_REBOOT )); then
        printf '\n'
        info "Der neue Login-Screen erscheint erst nach einem Neustart."
    fi

    printf '\n'
    say "${DIM}Lokale Änderungen zurück ins Repo holen: ./install.sh save${R}"

    offer_reboot
}

# Ganz am Schluss, damit vorher alles ausgegeben ist. Gefragt wurde am Anfang
# (collect_answers); hier läuft nur noch der Countdown, damit der Neustart
# niemanden überfährt, der zwischendurch die Meinung geändert hat.
offer_reboot() {
    (( DRY_RUN || ! DO_REBOOT )) && return
    (( ${#CHANGED[@]} )) || { info "Nichts geändert — kein Neustart nötig."; return; }

    printf '\n'
    info "Neustart in 10s — Strg+C bricht ab."
    sleep 10
    systemctl reboot
}

# ======================================================================
# Modus: save — System → Repo
# ======================================================================
mode_save() {
    banner
    step "Aktuellen System-Stand ins Repo holen"

    local entry src dst target tmp f changed=0

    # Kopierte Configs zurücklesen (Symlinks brauchen nichts — die zeigen
    # ohnehin schon ins Repo).
    for entry in "${COPIES[@]}"; do
        dst="$SENCIUM_DIR/${entry%%|*}"; target="${entry##*|}"; src="$HOME/$target"
        if [[ ! -f "$src" ]]; then
            skip "$target existiert im System nicht"
            continue
        fi
        tmp="$(mktemp)"
        # Rückweg der Templates: absoluter Repo-Pfad -> Platzhalter.
        if is_templated "$target"; then
            substitute "$src" "$SENCIUM_DIR" "__SENCIUM_DIR__" > "$tmp"
        else
            cp "$src" "$tmp"
        fi
        if cmp -s "$tmp" "$dst"; then
            skip "$target unverändert"
        elif (( DRY_RUN )); then
            info "dry-run: $target würde ins Repo übernommen"
        else
            mkdir -p "$(dirname "$dst")"
            install -m 644 "$tmp" "$dst" && { ok "$target"; ((changed++)); }
        fi
        rm -f "$tmp"
    done

    # Themes zurücklesen
    for entry in "${THEME_ASSETS[@]}"; do
        dst="$SENCIUM_DIR/${entry%%|*}"; src="$HOME/${entry##*|}"
        [[ -d "$src" ]] || continue
        if diff -rq "$src" "$dst" &>/dev/null; then
            skip "$(basename "$dst") unverändert"
        elif (( DRY_RUN )); then
            info "dry-run: $(basename "$dst") würde übernommen"
        else
            rsync -a --delete "$src/" "$dst/" && { ok "$(basename "$dst")"; ((changed++)); }
        fi
    done

    # Farb- und Konsole-Schemata: nur die pflegen, die das Repo schon kennt —
    # sonst landet jedes ausprobierte Store-Theme ungefragt im Repo.
    local pair
    for pair in "themes/color-schemes/*.colors|.local/share/color-schemes" \
                "themes/konsole/*|.local/share/konsole"; do
        # shellcheck disable=SC2086  # der Glob soll expandieren
        for f in "$SENCIUM_DIR"/${pair%%|*}; do
            [[ -f "$f" ]] || continue
            src="$HOME/${pair##*|}/$(basename "$f")"
            [[ -f "$src" ]] || continue
            cmp -s "$src" "$f" && continue
            (( DRY_RUN )) && { info "dry-run: $(basename "$f")"; continue; }
            cp -f "$src" "$f" && { ok "$(basename "$f")"; ((changed++)); }
        done
    done

    # Helium-Hintergrund: liegt im Profil, nicht in einer Config-Datei.
    src="$HELIUM_PROFILE/background.jpg"; dst="$SENCIUM_DIR/$HELIUM_BG"
    if [[ -f "$src" ]] && ! cmp -s "$src" "$dst"; then
        if (( DRY_RUN )); then
            info "dry-run: Helium-Hintergrund würde übernommen"
        else
            cp -f "$src" "$dst" && { ok "Helium-Hintergrund"; ((changed++)); }
        fi
    fi

    printf '\n'
    if (( changed )); then
        ok "$changed Dateien ins Repo übernommen."
        info "Jetzt prüfen und committen: git -C $SENCIUM_DIR status"
    else
        ok "Repo war bereits auf dem Stand des Systems."
    fi
    printf '\n'
    say "${DIM}Hinweis: verlinkte Configs (alacritty, micro, fastfetch, fish, zed)"
    say "liegen ohnehin im Repo und brauchen kein save.${R}"
}

# ======================================================================
# Modus: status
# ======================================================================
mode_status() {
    banner
    DRY_RUN=1

    step "Pakete"
    local -a wanted=("${PKGS_CORE[@]}" "${PKGS_THEME[@]}" "${PKGS_APPS[@]}")
    local p entry src dst target tmp dir glob pkg id want
    local -a missing=()
    for p in "${wanted[@]}"; do pacman -Qq "$p" &>/dev/null || missing+=("$p"); done
    if (( ${#missing[@]} )); then
        warn "fehlend (${#missing[@]}): ${missing[*]}"
    else
        ok "alle ${#wanted[@]} Pakete installiert"
    fi

    step "Symlinks"
    for entry in "${LINKS[@]}"; do
        src="$SENCIUM_DIR/${entry%%|*}"; dst="$HOME/${entry##*|}"
        if [[ -L "$dst" && "$(readlink -f "$dst")" == "$(readlink -f "$src")" ]]; then
            ok "${entry##*|}"
        else
            warn "${entry##*|} nicht verlinkt"
        fi
    done

    step "KDE-/GTK-Configs"
    for entry in "${COPIES[@]}"; do
        src="$SENCIUM_DIR/${entry%%|*}"; target="${entry##*|}"; dst="$HOME/$target"
        [[ -f "$src" ]] || { warn "${entry%%|*} fehlt im Repo"; continue; }
        tmp="$(mktemp)"; rendered "$src" "$target" > "$tmp"
        if cmp -s "$tmp" "$dst"; then ok "$target"; else warn "$target weicht ab"; fi
        rm -f "$tmp"
    done

    step "Themes"
    local tsrc tdst
    for entry in "${THEME_ASSETS[@]}"; do
        tsrc="$SENCIUM_DIR/${entry%%|*}"; tdst="$HOME/${entry##*|}"
        if [[ -d "$tdst" ]] && diff -rq "$tsrc" "$tdst" &>/dev/null; then
            ok "$(basename "$tdst")"
        elif [[ -d "$tdst" ]]; then
            warn "$(basename "$tdst") weicht ab"
        else
            warn "$(basename "$tdst") nicht installiert"
        fi
    done
    for entry in "$SENCIUM_DIR"/themes/color-schemes/*.colors \
                 "$SENCIUM_DIR"/themes/konsole/*; do
        [[ -f "$entry" ]] || continue
        case "$entry" in
            *.colors) tdst="$HOME/.local/share/color-schemes/$(basename "$entry")" ;;
            *)        tdst="$HOME/.local/share/konsole/$(basename "$entry")" ;;
        esac
        cmp -s "$entry" "$tdst" && ok "$(basename "$entry")" || warn "$(basename "$entry") weicht ab / fehlt"
    done

    step "Zeigerbeschleunigung"
    if [[ -z "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ]] || ! command -v gdbus &>/dev/null; then
        skip "keine laufende Sitzung — nicht prüfbar"
    else
        local -a devs=()
        mapfile -t devs < <(gdbus call --session --dest org.kde.KWin \
              --object-path /org/kde/KWin/InputDevice \
              --method org.kde.KWin.InputDeviceManager.ListPointers 2>/dev/null \
            | grep -o "'[^']*'" | tr -d "'")
        local dev name found=0
        for dev in "${devs[@]}"; do
            [[ "$(kwin_input_prop "$dev" supportsPointerAccelerationProfileFlat)" == true ]] || continue
            found=1
            name="$(kwin_input_prop "$dev" name)"
            if [[ "$(kwin_input_prop "$dev" pointerAccelerationProfileFlat)" == true ]]; then
                ok "$name"
            else
                warn "$name: Beschleunigung noch an"
            fi
        done
        (( found )) || skip "kein Zeigergerät, das Beschleunigung kennt"
    fi

    step "Login-Screen (SDDM)"
    if ! command -v sddm &>/dev/null; then
        warn "sddm nicht installiert"
    else
        diff -rq "$SENCIUM_DIR/themes/sddm/$SDDM_THEME" "/usr/share/sddm/themes/$SDDM_THEME" &>/dev/null \
            && ok "Theme $SDDM_THEME installiert" || warn "Theme $SDDM_THEME fehlt / weicht ab"
        diff -rq "$SENCIUM_DIR/themes/sddm/$SDDM_THEME/fonts" "/usr/share/fonts/sencium-sddm" &>/dev/null \
            && ok "Schrift installiert" || warn "Schrift fehlt / weicht ab"
        grep -qx "Current=$SDDM_THEME" /etc/sddm.conf.d/*.conf /etc/sddm.conf 2>/dev/null \
            && ok "Theme ausgewählt" || warn "Theme nicht ausgewählt (Current=)"
    fi
    if [[ -L /etc/systemd/system/display-manager.service ]] \
       && [[ "$(basename "$(readlink -f /etc/systemd/system/display-manager.service)")" == "sddm.service" ]]; then
        ok "SDDM ist der Login-Manager"
    else
        warn "Login-Manager ist nicht SDDM"
    fi

    step "Bitwarden-Extension (Helium)"
    if ! command -v helium-browser &>/dev/null; then
        skip "Helium nicht installiert"
    else
        want="$(printf '{"ExtensionInstallForcelist": ["%s;%s"]}' "$BW_EXT_ID" "$BW_EXT_UPDATE_URL")"
        [[ "$(cat "$BW_POLICY" 2>/dev/null)" == "$want" ]] \
            && ok "erzwungen" || warn "Policy fehlt / weicht ab"
    fi

    step "Helium"
    if ! command -v helium-browser &>/dev/null; then
        skip "Helium nicht installiert"
    elif [[ ! -f "$HELIUM_PROFILE/Preferences" ]]; then
        warn "noch kein Helium-Profil"
    else
        helium_prefs_ok && ok "Ctrl+Shift+L → Bitwarden-Autofill" \
            || warn "Ctrl+Shift+L nicht auf Bitwarden-Autofill"
        cmp -s "$SENCIUM_DIR/$HELIUM_BG" "$HELIUM_PROFILE/background.jpg" \
            && ok "Hintergrund wie im Repo" || warn "Hintergrund weicht ab"
    fi

    step "SSH-Agent (Bitwarden)"
    if grep -qF "IdentityAgent $BW_SSH_SOCK" "$HOME/.ssh/config" 2>/dev/null; then
        ok "~/.ssh/config zeigt auf den Bitwarden-Agent"
    else
        warn "~/.ssh/config ohne IdentityAgent-Eintrag"
    fi
    if [[ -S "$BW_SSH_SOCK" ]]; then
        ok "Agent-Socket erreichbar"
    else
        warn "Agent-Socket fehlt — in Bitwarden unter Einstellungen → SSH-Agent einschalten"
    fi

    step "Widgets"
    for entry in "${WIDGET_SOURCES[@]}"; do
        dir="${entry%%|*}"; glob="${entry##*|}"
        # shellcheck disable=SC2086
        for pkg in "$SENCIUM_DIR/$dir"/$glob; do
            [[ -f "$pkg/metadata.json" ]] || continue
            id="$(jq -r '.KPlugin.Id // empty' "$pkg/metadata.json" 2>/dev/null)"
            if [[ -d "$HOME/.local/share/plasma/plasmoids/$id" ]]; then ok "$id"; else warn "$id nicht installiert"; fi
        done
    done

    printf '\n'
    if (( ${#WARNINGS[@]} )); then
        say "${YLW}${#WARNINGS[@]} Abweichung(en) — ./install.sh gleicht sie an,"
        say "./install.sh save übernimmt stattdessen den System-Stand ins Repo.${R}"
        # Wie `git diff --exit-code`: Abweichung -> Exitcode 1, damit man
        # den Aufruf in eigene Scripte hängen kann.
        ERRORS=1
    else
        say "${GRN}System und Repo sind deckungsgleich.${R}"
    fi
}

# ======================================================================
# Modus: setup (Standard)
# ======================================================================
# Nur noch eine echte Rückfrage: ob am Ende neu gestartet wird. Alles andere
# läuft mit sinnvollem Default durch, ohne zu fragen — per CLI-Flag lässt
# sich jeder dieser Defaults weiterhin vorab überschreiben (siehe usage()).
collect_answers() {
    (( UPDATE_WIDGETS == -1 )) && UPDATE_WIDGETS=0
    if (( UPDATE_WIDGETS == 1 )) && widgets_dirty; then
        warn "widgets/ hat uncommittete Änderungen — Upstream-Sync übersprungen"
        UPDATE_WIDGETS=0
    fi

    if (( SYS_UPDATE == -1 )); then
        (( SKIP_PACKAGES )) && SYS_UPDATE=0 || SYS_UPDATE=1
    fi

    if (( SET_LOGIN_SHELL == -1 )); then
        if (( SKIP_PACKAGES )) || login_shell_is_fish; then
            SET_LOGIN_SHELL=0
        else
            SET_LOGIN_SHELL=1
        fi
    fi

    (( RESTART_PLASMA == -1 )) && RESTART_PLASMA=1

    if (( DO_REBOOT == -1 )); then
        explain "Login-Screen und eine geänderte Login-Shell greifen erst nach" \
                "einem Neustart. Vor dem Neustart läuft ein Countdown."
        if ask "Am Ende neu starten?" n; then
            DO_REBOOT=1
        else
            DO_REBOOT=0
        fi
    fi
}

mode_setup() {
    banner
    preflight
    collect_answers

    # sudo-Ticket einmal vorne holen und für die Laufzeit warmhalten.
    # Ohne Paketschritt wird gar kein root gebraucht — dann auch nicht fragen.
    if ! (( DRY_RUN || SKIP_PACKAGES )); then
        sudo -v || { err "sudo wird gebraucht."; exit 1; }
        while true; do sudo -n true; sleep 60; kill -0 "$$" 2>/dev/null || exit; done 2>/dev/null &
        SUDO_KEEPALIVE=$!
        trap 'kill "$SUDO_KEEPALIVE" 2>/dev/null' EXIT
    fi

    (( SKIP_PACKAGES )) || install_packages
    (( SKIP_PACKAGES || SKIP_APPS )) || install_helium_bitwarden_extension
    (( SKIP_PACKAGES || SKIP_APPS )) || set_default_apps
    (( UPDATE_WIDGETS == 1 )) && refresh_widgets_from_upstream
    (( SKIP_WIDGETS )) || install_widgets
    if ! (( SKIP_CONFIGS )); then
        install_themes
        deploy_links
        deploy_copies
        apply_pointer_settings
    fi
    # Muss vor allem stehen, was plasmashell braucht (das Wallpaper spricht
    # ihn per D-Bus an): deploy_copies beendet ihn, wenn Panels im Spiel sind.
    restart_plasma
    if ! (( SKIP_CONFIGS )); then
        # Einziger Schritt, der root braucht — ohne Paketschritt gibt es kein
        # sudo-Ticket, dann bleibt auch der Login-Screen außen vor.
        (( SKIP_PACKAGES )) || install_sddm_theme
        apply_wallpaper
        setup_ssh_agent
        setup_helium_profile
    fi
    finish
}

usage() {
    cat <<EOF
sencium — install / update

  ./install.sh                Installiert bzw. aktualisiert alles
  ./install.sh save           Holt den System-Stand zurück ins Repo
  ./install.sh status         Zeigt Abweichungen, ändert nichts
  ./install.sh help           Diese Übersicht

Läuft ohne Zuschauen durch — einzige Rückfrage ist am Ende, ob neu
gestartet wird. Jede der sonst automatisch gesetzten Defaults lässt sich
vorab per Flag überschreiben:

  -y, --yes                   Auch die Reboot-Frage nicht stellen (Default: nein)
      --update-widgets        Widget-Quellen vorher von Upstream ziehen
      --no-update-widgets     Repo-Stand verwenden (Default)
      --sys-update            Vorher 'paru -Syu' (Default)
      --no-sys-update         Ohne Systemupdate installieren
      --login-shell           Fish als Login-Shell setzen (Default)
      --no-login-shell        Login-Shell in Ruhe lassen
      --restart-plasma        plasmashell im Lauf neu starten (Default)
      --no-restart-plasma     plasmashell nicht anfassen; die Panel-Config
                              bleibt dann außen vor
      --reboot                Am Ende neu starten
      --no-reboot             Nicht neu starten, ohne zu fragen

Weitere Optionen:
      --skip-apps             Nur Core + Theming, keine Anwendungen
      --skip-packages         Paketschritt aus; läuft dann ganz ohne sudo,
                              lässt damit aber auch den Login-Screen aus
      --skip-configs          Keine Configs/Themes deployen
      --skip-widgets          Keine Plasmoids installieren
  -n, --dry-run               Nur zeigen, was passieren würde

Ablauf beim Update: einfach 'git pull && ./install.sh'. Jeder Schritt ist
idempotent — Pakete via --needed, Plasmoids via kpackagetool6 -u, Configs
nur bei Unterschied. Überschriebene Dateien landen vorher unter
~/.local/state/sencium/backup/<zeitstempel>/.

Exitcode: 0 wenn alles glattlief, 1 bei Fehlern. 'status' meldet 1, sobald
Repo und System auseinanderlaufen — brauchbar für eigene Scripte.
EOF
}

# ======================================================================
# Argumente
# ======================================================================
MODE="setup"
while (( $# )); do
    case "$1" in
        save)                 MODE="save" ;;
        status)               MODE="status" ;;
        help|-h|--help)       usage; exit 0 ;;
        -y|--yes)             ASSUME_YES=1 ;;
        --update-widgets)     UPDATE_WIDGETS=1 ;;
        --no-update-widgets)  UPDATE_WIDGETS=0 ;;
        --sys-update)         SYS_UPDATE=1 ;;
        --no-sys-update)      SYS_UPDATE=0 ;;
        --login-shell)        SET_LOGIN_SHELL=1 ;;
        --no-login-shell)     SET_LOGIN_SHELL=0 ;;
        --restart-plasma)     RESTART_PLASMA=1 ;;
        --no-restart-plasma)  RESTART_PLASMA=0 ;;
        --reboot)             DO_REBOOT=1 ;;
        --no-reboot)          DO_REBOOT=0 ;;
        --skip-apps)          SKIP_APPS=1 ;;
        --skip-packages)      SKIP_PACKAGES=1 ;;
        --skip-configs)       SKIP_CONFIGS=1 ;;
        --skip-widgets)       SKIP_WIDGETS=1 ;;
        -n|--dry-run)         DRY_RUN=1 ;;
        *) err "Unbekanntes Argument: $1"; say ""; usage; exit 1 ;;
    esac
    shift
done

case "$MODE" in
    save)   mode_save ;;
    status) mode_status ;;
    *)      mode_setup ;;
esac

# Exitcode 1, wenn etwas schiefging (bei `status`: wenn Repo und System
# auseinanderlaufen). Reine Warnungen zählen nicht.
(( ERRORS )) && exit 1
exit 0
