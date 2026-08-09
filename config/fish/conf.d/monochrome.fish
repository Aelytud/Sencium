# Monochrome shell theme.
# Nur Graustufen: brblack = gedimmt, white = normal, brwhite = hervorgehoben.
# Zum Deaktivieren: diese Datei loeschen und Shell neu starten.
# Globale Variablen ueberschreiben die universellen aus fish_variables,
# und _pure_set_default ueberspringt bereits gesetzte Werte.

## Pure prompt
set -g pure_color_primary white      # aktuelles Verzeichnis
set -g pure_color_info brblack
set -g pure_color_mute brblack
set -g pure_color_success brblack    # Prompt-Symbol nach Erfolg: gedimmt
set -g pure_color_danger brwhite     # Prompt-Symbol nach Fehler: hell
set -g pure_color_warning brblack    # Kommandodauer
set -g pure_color_normal normal
set -g pure_color_light white
set -g pure_color_dark black

## Syntax-Highlighting
set -g fish_color_normal normal
set -g fish_color_command brwhite --bold
set -g fish_color_keyword brwhite
set -g fish_color_param white
set -g fish_color_option white
set -g fish_color_quote white
set -g fish_color_redirection brwhite
set -g fish_color_operator brwhite
set -g fish_color_escape brwhite
set -g fish_color_end brblack
set -g fish_color_comment brblack
set -g fish_color_autosuggestion brblack
set -g fish_color_cancel brblack
set -g fish_color_error brwhite --underline
set -g fish_color_valid_path --underline
set -g fish_color_match --bold
set -g fish_color_search_match --background=brblack
set -g fish_color_selection white --bold --background=brblack
set -g fish_color_history_current --bold
set -g fish_color_status brwhite
set -g fish_color_user brwhite
set -g fish_color_host white
set -g fish_color_host_remote brwhite
set -g fish_color_cwd white
set -g fish_color_cwd_root brwhite

## Completion-Pager
set -g fish_pager_color_progress brblack
set -g fish_pager_color_prefix brwhite --bold
set -g fish_pager_color_completion white
set -g fish_pager_color_description brblack
set -g fish_pager_color_selected_background --background=brblack
set -g fish_pager_color_selected_completion brwhite
set -g fish_pager_color_selected_description brwhite
