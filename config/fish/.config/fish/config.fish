# sencium — fish config
# Basis-Setup, nach Geschmack erweitern

if status is-interactive
    fastfetch
end

# --- Aliase ---
alias ll "ls -lah"
alias update "paru -Syu"

# --- Umgebungsvariablen ---
set -gx EDITOR nvim
