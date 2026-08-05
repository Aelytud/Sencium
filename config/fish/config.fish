source /usr/share/cachyos-fish-config/cachyos-config.fish

# SSH-Keys kommen aus dem Bitwarden-Desktop-Agent. Unbedingt setzen, nicht nur
# wenn der Socket gerade da ist — sonst greift es nicht, wenn Bitwarden erst
# nach dem Terminal startet.
set -gx SSH_AUTH_SOCK $HOME/.bitwarden-ssh-agent.sock

# overwrite greeting
# potentially disabling fastfetch
#function fish_greeting
#    # smth smth
#end
