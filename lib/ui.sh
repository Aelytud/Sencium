#!/usr/bin/env bash
# sencium/lib/ui.sh — gemeinsame Helper: UI, Logging, Paketinstallation
#
# WICHTIG: Alle Module werden von install.sh *gesourct*. Deshalb darf in
# Modulen niemals `exit` stehen (das würde den gesamten Installer beenden) —
# stattdessen `return`. Siehe module_abort() unten.

# --- Farben ---------------------------------------------------------------
if [[ -t 1 ]]; then
    readonly C_RED=$'\033[38;5;167m'
    readonly C_GRN=$'\033[38;5;108m'
    readonly C_YLW=$'\033[38;5;179m'
    readonly C_WHT=$'\033[38;5;255m'
    readonly C_GRY=$'\033[38;5;244m'
    readonly C_DIM=$'\033[38;5;238m'
    readonly C_OFF=$'\033[0m'
else
    readonly C_RED='' C_GRN='' C_YLW='' C_WHT='' C_GRY='' C_DIM='' C_OFF=''
fi

# --- Logging --------------------------------------------------------------
# Zählt Warnungen und offene Handarbeits-Schritte mit, damit am Ende eine
# Zusammenfassung möglich ist.
SENCIUM_WARNINGS=()
SENCIUM_MANUAL=()

c_ok()   { printf '  %s✓%s %s\n' "$C_GRN" "$C_OFF" "$*"; }
c_info() { printf '  %s→%s %s\n' "$C_GRY" "$C_OFF" "$*"; }
c_step() { printf '  %s·%s %s\n' "$C_DIM" "$C_OFF" "$*"; }
c_err()  { printf '  %s✗%s %s\n' "$C_RED" "$C_OFF" "$*" >&2; }

c_warn() {
    printf '  %s!%s %s\n' "$C_YLW" "$C_OFF" "$*" >&2
    SENCIUM_WARNINGS+=("$*")
}

# Wie c_warn, aber ohne Eintrag in die Zusammenfassung — für Hinweise direkt
# vor einer Rückfrage, die am Ende nicht mehr als offener Punkt gelten.
c_note() { printf '  %s!%s %s\n' "$C_YLW" "$C_OFF" "$*" >&2; }

# Wie c_info, aber für Schritte, die zwingend noch von Hand nachgeholt werden
# müssen (kein Fehler, reiner GUI-Schritt — z.B. "System Settings → Colors").
# Landet zusätzlich in der Abschluss-Zusammenfassung, damit so ein Hinweis
# nicht einfach im Scrollback eines langen Setup-Laufs untergeht.
c_manual() {
    printf '  %s→%s %s\n' "$C_GRY" "$C_OFF" "$*"
    SENCIUM_MANUAL+=("$*")
}

c_title() {
    printf '\n  %s%s%s\n' "$C_WHT" "$*" "$C_OFF"
    printf '  %s%s%s\n' "$C_DIM" "$(printf '─%.0s' $(seq 1 ${#1}))" "$C_OFF"
}

# Bricht ein Modul ab, ohne den gesamten Installer zu killen.
module_abort() {
    c_warn "Modul abgebrochen: $*"
    return 1
}

# --- gum ------------------------------------------------------------------
ensure_gum() {
    command -v gum &>/dev/null && return 0
    c_info "gum wird für die Auswahldialoge benötigt, installiere..."
    if command -v pacman &>/dev/null; then
        sudo pacman -S --needed --noconfirm gum && return 0
    fi
    c_err "gum konnte nicht installiert werden — https://github.com/charmbracelet/gum"
    return 1
}

confirm() { gum confirm "$1"; }

choose_one() {
    local prompt="$1"; shift
    gum choose --header "$prompt" "$@"
}

# Gibt zeilenweise Auswahl zurück. Abbruch (Esc) => leere Ausgabe, kein Fehler.
# --height sorgt dafür, dass auch die grosse App-Liste (10-apps.sh) ohne
# winziges Scroll-Fenster bedienbar ist; bei kürzeren Listen bleibt einfach
# Platz frei.
choose_many() {
    local prompt="$1"; shift
    gum choose --no-limit --height 20 --header "$prompt" "$@" || true
}

# --- Paketinstallation ----------------------------------------------------
# Prüft erst, ob das Paket überhaupt existiert — verhindert, dass ein Tippfehler
# oder ein umbenanntes AUR-Paket den ganzen Lauf abbricht.
try_install() {
    local pkg="$1"
    if pacman -Qi "$pkg" &>/dev/null; then
        c_step "$pkg bereits installiert"
        return 0
    fi
    if ! paru -Si "$pkg" &>/dev/null; then
        c_warn "Paket '$pkg' nicht in den Repos/AUR gefunden — übersprungen"
        return 1
    fi
    if paru -S --needed --noconfirm "$pkg"; then
        c_ok "$pkg installiert"
        return 0
    fi
    c_warn "$pkg: Installation fehlgeschlagen"
    return 1
}

# Mehrere Pakete in einem Rutsch, nicht-existente vorher aussortieren.
try_install_many() {
    local -a valid=()
    local pkg
    for pkg in "$@"; do
        if pacman -Qi "$pkg" &>/dev/null; then
            c_step "$pkg bereits installiert"
        elif paru -Si "$pkg" &>/dev/null; then
            valid+=("$pkg")
        else
            c_warn "Paket '$pkg' nicht gefunden — übersprungen"
        fi
    done
    [[ ${#valid[@]} -eq 0 ]] && return 0
    if paru -S --needed --noconfirm "${valid[@]}"; then
        c_ok "installiert: ${valid[*]}"
    else
        c_warn "Sammelinstallation teilweise fehlgeschlagen — einzeln prüfen: ${valid[*]}"
    fi
}

require_cmd() {
    local cmd="$1" pkg="${2:-$1}"
    command -v "$cmd" &>/dev/null && return 0
    c_info "$cmd fehlt, installiere $pkg..."
    sudo pacman -S --needed --noconfirm "$pkg" &>/dev/null || {
        c_warn "$pkg konnte nicht installiert werden"
        return 1
    }
}

# --- Widget aufs Desktop legen (Plasma Scripting API) ---------------------
# Installierte Plasmoids liegen sonst nur ungenutzt in
# ~/.local/share/plasma/plasmoids — dieser Aufruf platziert sie tatsächlich
# auf dem Desktop, idempotent (fügt nicht doppelt hinzu, falls das Skript
# erneut läuft). Gibt 1 zurück, wenn keine Plasma-Session erreichbar ist oder
# das Hinzufügen fehlschlägt — Aufrufer soll dann auf den manuellen Weg
# (Rechtsklick → Widgets hinzufügen) verweisen.
add_desktop_widget() {
    local plugin_id="$1"
    command -v qdbus6 &>/dev/null || return 1
    pgrep -x plasmashell &>/dev/null || return 1

    local script out
    script=$(cat <<JS
var ds = desktops();
if (ds.length > 0) {
    var d = ds[0];
    var already = false;
    var ws = d.widgets();
    for (var i = 0; i < ws.length; i++) {
        if (ws[i].type == "$plugin_id") { already = true; break; }
    }
    if (!already) { d.addWidget("$plugin_id"); }
    print("ok");
} else {
    print("no-desktop");
}
JS
)
    out=$(qdbus6 org.kde.plasmashell /PlasmaShell org.kde.PlasmaShell.evaluateScript "$script" 2>/dev/null)
    [[ "$out" == *"ok"* ]]
}

# --- Plasmoid-Installation aus einem Git-Repo -----------------------------
# Die Nothing-Widget-Repos haben unterschiedliche Layouts:
#   jaxparrow07/nothing-kde-widgets  → packages/<widget>/metadata.json
#   Letaryat/poor-nothing-kde-widgets → widgets/<widget>/metadata.json
# Deshalb: generisch nach metadata.json suchen statt einen Pfad anzunehmen.
install_plasmoids_from_repo() {
    local repo="$1"
    local name; name=$(basename "$repo" .git)
    local tmp; tmp=$(mktemp -d)
    local installed=0 failed=0 placed=0

    if ! git clone --quiet --depth 1 "$repo" "$tmp" 2>/dev/null; then
        c_warn "$name: Repo nicht erreichbar ($repo)"
        rm -rf "$tmp"
        return 1
    fi

    local meta widget_dir deref plugin_id
    while IFS= read -r meta; do
        widget_dir="$(dirname "$meta")"
        # Repo-Root selbst überspringen (kein Plasmoid)
        [[ "$widget_dir" == "$tmp" ]] && continue

        # WICHTIG: nothing-kde-widgets verlinkt Fonts und NothingColors.qml
        # per *relativem Symlink* nach ../../../1-common/. Diese Ziele liegen
        # ausserhalb des Paketordners — würde kpackagetool6 die Links 1:1
        # kopieren, wären Fonts und Farben nach der Installation tot.
        # Deshalb vorher in ein Temp-Verzeichnis dereferenzieren (macht das
        # package.sh des Repos mit `tar -h` genauso).
        deref=$(mktemp -d)
        cp -rL "$widget_dir/." "$deref/" 2>/dev/null

        if kpackagetool6 --type=Plasma/Applet -i "$deref" &>/dev/null \
        || kpackagetool6 --type=Plasma/Applet -u "$deref" &>/dev/null; then
            c_step "  $(basename "$widget_dir")"
            installed=$((installed+1))

            if command -v jq &>/dev/null; then
                plugin_id=$(jq -r '.KPlugin.Id // empty' "$deref/metadata.json" 2>/dev/null)
                [[ -n "$plugin_id" ]] && add_desktop_widget "$plugin_id" && placed=$((placed+1))
            fi
        else
            failed=$((failed+1))
        fi
        rm -rf "$deref"
    done < <(find "$tmp" -name metadata.json -not -path '*/.git/*' 2>/dev/null)

    rm -rf "$tmp"

    # Für Aufrufer, die entscheiden müssen, ob noch ein manueller Hinweis
    # nötig ist (z.B. weil keine Plasma-Session lief) — siehe add_desktop_widget().
    LAST_PLASMOIDS_INSTALLED=$installed
    LAST_PLASMOIDS_PLACED=$placed

    if [[ $installed -gt 0 ]]; then
        c_ok "$name: $installed Widget(s) installiert$([[ $failed -gt 0 ]] && echo ", $failed fehlgeschlagen")"
        [[ $placed -gt 0 ]] && c_ok "$name: $placed Widget(s) auf dem Desktop platziert"
    else
        c_warn "$name: kein Widget installiert (kpackagetool6 vorhanden? Plasma 6?)"
        return 1
    fi
}

# --- Zusammenfassung ------------------------------------------------------
# Zwei getrennte Listen: echte Warnungen (etwas ist schiefgelaufen) und reine
# GUI-Handarbeitsschritte (nichts kaputt, aber ohne Klicks nicht aktiv). Beide
# würden sonst irgendwo im Scrollback eines langen Setup-Laufs untergehen.
print_summary() {
    printf '\n'

    # Dieselbe Meldung kann aus mehreren Modulen kommen — einmal reicht
    local -a uniq_warn=() uniq_manual=()
    local w seen u
    for w in "${SENCIUM_WARNINGS[@]}"; do
        seen=0
        for u in "${uniq_warn[@]:-}"; do [[ "$u" == "$w" ]] && { seen=1; break; }; done
        [[ $seen -eq 0 ]] && uniq_warn+=("$w")
    done
    for w in "${SENCIUM_MANUAL[@]}"; do
        seen=0
        for u in "${uniq_manual[@]:-}"; do [[ "$u" == "$w" ]] && { seen=1; break; }; done
        [[ $seen -eq 0 ]] && uniq_manual+=("$w")
    done

    if [[ ${#uniq_warn[@]} -eq 0 && ${#uniq_manual[@]} -eq 0 ]]; then
        printf '  %s✓ Alles durchgelaufen, keine offenen Punkte.%s\n\n' "$C_GRN" "$C_OFF"
        return 0
    fi

    if [[ ${#uniq_warn[@]} -gt 0 ]]; then
        printf '  %s%d Punkt(e) brauchen noch Handarbeit (Fehler/Warnungen):%s\n' "$C_YLW" "${#uniq_warn[@]}" "$C_OFF"
        for w in "${uniq_warn[@]}"; do
            printf '  %s·%s %s\n' "$C_DIM" "$C_OFF" "$w"
        done
        printf '\n'
    fi

    if [[ ${#uniq_manual[@]} -gt 0 ]]; then
        printf '  %s%d Schritt(e) noch von Hand erledigen (GUI, kein Fehler):%s\n' "$C_GRY" "${#uniq_manual[@]}" "$C_OFF"
        for w in "${uniq_manual[@]}"; do
            printf '  %s·%s %s\n' "$C_DIM" "$C_OFF" "$w"
        done
        printf '\n'
    fi
}
