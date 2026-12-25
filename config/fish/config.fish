# sencium — fish
#
# Content-wise the CachyOS shell config (/usr/share/cachyos-fish-config/
# cachyos-config.fish), but as a copy instead of a `source`. Two reasons:
# the original aliases force colour (--color=always) even where the output
# goes into a pipe, and the rest of the file has grown over the years. What's
# here is the cleaned-up version.

# ======================================================================
# done — notification when a long-running command finishes
# ======================================================================
# https://github.com/franciscolourenco/done — CachyOS ships it next to the
# shell config rather than in a conf.d that fish reads on its own.
if test -f /usr/share/cachyos-fish-config/conf.d/done.fish
    source /usr/share/cachyos-fish-config/conf.d/done.fish
end
# Global instead of universal (`set -U` in the original): universal variables
# live in fish_variables and stick around long after this file is gone.
set -g done_min_cmd_duration 10000
set -g done_notification_urgency_level low

# ======================================================================
# Environment
# ======================================================================
# The short greeting (four lines); plain `fastfetch` shows the full view.
function fish_greeting
    fastfetch --config ~/.config/fastfetch/compact.jsonc
end

# man pages through bat.
set -x MANROFFOPT -c
set -x MANPAGER "sh -c 'col -bx | bat -l man -p'"

# Fish-compatible counterpart to ~/.profile.
if test -f ~/.fish_profile
    source ~/.fish_profile
end

# fish_add_path is idempotent and prepends, so there are no duplicate entries
# even after the hundredth shell start.
fish_add_path ~/.local/bin ~/.cargo/bin ~/.lmstudio/bin

# ======================================================================
# Functions
# ======================================================================
# !! and !$ like in bash — modelled after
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

# bind only exists in the interactive shell — without this check every
# `fish -c ...` complains on startup.
if status is-interactive
    if test "$fish_key_bindings" = fish_vi_key_bindings
        bind -M insert ! history_previous_command
        bind -M insert '$' history_previous_command_arguments
    else
        bind ! history_previous_command
        bind '$' history_previous_command_arguments
    end
end

# History with timestamps.
function history
    builtin history --show-time='%F %T ' $argv
end

function backup --argument filename
    cp $filename $filename.bak
end

# `copy DIR1 DIR2` copies recursively, otherwise copy behaves like cp.
function copy
    if test (count $argv) -eq 2; and test -d "$argv[1]"
        command cp -r (string trim --right --chars=/ $argv[1]) $argv[2]
    else
        command cp $argv
    end
end

# ======================================================================
# Aliases
# ======================================================================
# ls via eza. Without --color=always/--icons=always: the original forces both
# even into pipes and files, where they only arrive as escape garbage. The
# default (auto) colours the terminal just the same and stays quiet otherwise.
alias ls='eza -al --group-directories-first --icons=auto'
alias la='eza -a --group-directories-first --icons=auto'
alias ll='eza -l --group-directories-first --icons=auto'
alias lt='eza -aT --group-directories-first --icons=auto'
alias l.='eza -ad --icons=auto .*'

# Pacman and system maintenance
alias update='sudo cachyos-rate-mirrors && sudo pacman -Syu'
alias mirror='sudo cachyos-rate-mirrors'
alias grubup='sudo grub-mkconfig -o /boot/grub/grub.cfg'
alias fixpacman='sudo rm /var/lib/pacman/db.lck'
alias cleanup='sudo pacman -Rns (pacman -Qtdq)'
alias big="expac -H M '%m\t%n' | sort -h | nl"
alias gitpkg='pacman -Q | grep -i "-git" | wc -l'
alias rip="expac --timefmt='%Y-%m-%d %T' '%l\t%n %v' | sort | tail -200 | nl"

# Odds and ends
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

# --color=auto stays: it's the tools' default and turns itself off in pipes.
alias grep='grep --color=auto'
alias egrep='grep -E --color=auto'
alias fgrep='grep -F --color=auto'
alias dir='dir --color=auto'
alias vdir='vdir --color=auto'

# Added by LM Studio CLI tool (lms)
set -gx PATH $PATH $HOME/.lmstudio/bin
