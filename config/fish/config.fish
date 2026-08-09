# sencium — fish
#
# Inhaltlich die CachyOS-Shellconfig (/usr/share/cachyos-fish-config/
# cachyos-config.fish), hier aber als Kopie statt als `source`. Zwei Gründe:
# die Original-Aliasse erzwingen Farbe (--color=always) auch dort, wo die
# Ausgabe in eine Pipe geht, und der Rest der Datei ist über die Jahre
# gewachsen. Was hier steht, ist die aufgeräumte Fassung.
#
# Die Farben von Prompt und Syntax-Highlighting stehen nicht hier, sondern in
# conf.d/monochrome.fish — die wird vor dieser Datei geladen, damit das
# Pure-Prompt seine eigenen Vorgaben überspringt.

# ======================================================================
# done — Benachrichtigung, wenn ein langer Befehl fertig ist
# ======================================================================
# https://github.com/franciscolourenco/done, liegt bei CachyOS neben der
# Shellconfig statt in einem conf.d, das fish von sich aus liest.
if test -f /usr/share/cachyos-fish-config/conf.d/done.fish
    source /usr/share/cachyos-fish-config/conf.d/done.fish
end
# Global statt universell (`set -U` im Original): universelle Variablen liegen
# in fish_variables und bleiben liegen, auch wenn diese Datei längst weg ist.
set -g done_min_cmd_duration 10000
set -g done_notification_urgency_level low

# ======================================================================
# Umgebung
# ======================================================================
function fish_greeting
    fastfetch
end

# man-Pages durch bat. Die Farbe darf bleiben: die Terminal-Paletten dieses
# Setups (Konsole *Sencium*, alacritty) bilden alle 16 ANSI-Slots auf
# Graustufen ab, farbig wird davon nichts.
set -x MANROFFOPT -c
set -x MANPAGER "sh -c 'col -bx | bat -l man -p'"

# Fish-kompatibles Gegenstück zu ~/.profile.
if test -f ~/.fish_profile
    source ~/.fish_profile
end

# fish_add_path ist idempotent und stellt voran, doppelte Einträge gibt es
# also auch nach dem hundertsten Shellstart nicht.
fish_add_path ~/.local/bin ~/.cargo/bin ~/.lmstudio/bin

# ======================================================================
# Funktionen
# ======================================================================
# !! und !$ wie in bash — nachgebaut nach
# https://github.com/oh-my-fish/plugin-bang-bang
function history_previous_command
    switch (commandline -t)
        case "!"
            commandline -t $history[1]
            commandline -f repaint
        case "*"
            commandline -i !
    end
end

function history_previous_command_arguments
    switch (commandline -t)
        case "!"
            commandline -t ""
            commandline -f history-token-search-backward
        case "*"
            commandline -i '$'
    end
end

# bind gibt es nur in der interaktiven Shell — ohne die Abfrage meckert jedes
# `fish -c ...` beim Start.
if status is-interactive
    if test "$fish_key_bindings" = fish_vi_key_bindings
        bind -M insert ! history_previous_command
        bind -M insert '$' history_previous_command_arguments
    else
        bind ! history_previous_command
        bind '$' history_previous_command_arguments
    end
end

# Verlauf mit Zeitstempel.
function history
    builtin history --show-time='%F %T ' $argv
end

function backup --argument filename
    cp $filename $filename.bak
end

# `copy DIR1 DIR2` kopiert rekursiv, sonst verhält sich copy wie cp.
function copy
    if test (count $argv) -eq 2; and test -d "$argv[1]"
        command cp -r (string trim --right --chars=/ $argv[1]) $argv[2]
    else
        command cp $argv
    end
end

# ======================================================================
# Aliasse
# ======================================================================
# ls über eza. Ohne --color=always/--icons=always: das Original erzwingt beides
# auch in Pipes und Dateien, wo es nur als Escape-Müll ankommt. Die Vorgabe
# (auto) färbt am Terminal genauso und hält sich sonst zurück.
alias ls='eza -al --group-directories-first --icons=auto'
alias la='eza -a --group-directories-first --icons=auto'
alias ll='eza -l --group-directories-first --icons=auto'
alias lt='eza -aT --group-directories-first --icons=auto'
alias l.='eza -ad --icons=auto .*'

# Pacman und Systempflege
alias update='sudo cachyos-rate-mirrors && sudo pacman -Syu'
alias mirror='sudo cachyos-rate-mirrors'
alias grubup='sudo grub-mkconfig -o /boot/grub/grub.cfg'
alias fixpacman='sudo rm /var/lib/pacman/db.lck'
alias cleanup='sudo pacman -Rns (pacman -Qtdq)'
alias big="expac -H M '%m\t%n' | sort -h | nl"
alias gitpkg='pacman -Q | grep -i "-git" | wc -l'
alias rip="expac --timefmt='%Y-%m-%d %T' '%l\t%n %v' | sort | tail -200 | nl"

# Kleinkram
alias tarnow='tar -acf '
alias untar='tar -zxvf '
alias wget='wget -c '
alias psmem='ps auxf | sort -nr -k 4'
alias psmem10='ps auxf | sort -nr -k 4 | head -10'
alias ..='cd ..'
alias ...='cd ../..'
alias ....='cd ../../..'
alias .....='cd ../../../..'
alias hw='hwinfo --short'
alias jctl='journalctl -p 3 -xb'

# --color=auto bleibt: das ist die Vorgabe der Werkzeuge und schaltet sich in
# Pipes von selbst ab.
alias grep='grep --color=auto'
alias egrep='grep -E --color=auto'
alias fgrep='grep -F --color=auto'
alias dir='dir --color=auto'
alias vdir='vdir --color=auto'
