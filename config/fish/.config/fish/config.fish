# sencium — fish config
# Base setup, extend to taste

if status is-interactive
    fastfetch
end

# --- Aliases ---
alias ll "ls -lah"
alias update "paru -Syu"

# --- Environment variables ---
set -gx EDITOR nvim
