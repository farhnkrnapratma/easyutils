# fish completion for hop
set -l __hop_cmds keys help check init switch
set -l __hop_shells bash zsh fish nushell elvish xonsh pwsh tcsh
complete -c hop -f
complete -c hop -n "not __fish_seen_subcommand_from $__hop_cmds" -a keys -d 'list the key bindings'
complete -c hop -n "not __fish_seen_subcommand_from $__hop_cmds" -a help -d 'show the shell guide'
complete -c hop -n "not __fish_seen_subcommand_from $__hop_cmds" -a check -d 'report missing programs'
complete -c hop -n "not __fish_seen_subcommand_from $__hop_cmds" -a init -d 'print the integration for a shell'
complete -c hop -n "not __fish_seen_subcommand_from $__hop_cmds" -a switch -d 'menu for the tcsh integration'
complete -c hop -n '__fish_seen_subcommand_from help' -a 'keys menu programs guide'
complete -c hop -n '__fish_seen_subcommand_from check init' -a "$__hop_shells"
complete -c hop -n '__fish_seen_subcommand_from switch' -a tcsh
complete -c hop -l current -x -a "$__hop_shells" -d 'mark this shell as the current one'
complete -c hop -l config -r -F -d 'read settings from FILE'
complete -c hop -s c -l gen-config -d 'write a default configuration file'
complete -c hop -l color -x -a 'auto always never' -d 'when to use colour'
complete -c hop -l no-color -d 'disable colour'
complete -c hop -l no-log -d 'accepted for consistency'
complete -c hop -l disable-log -d 'accepted for consistency'
complete -c hop -s n -l dry-run -d 'show what would happen'
complete -c hop -l self-update -d 'update easyutils'
complete -c hop -l self-uninstall -d 'remove easyutils'
complete -c hop -l self-purge -d 'remove easyutils and its configuration'
complete -c hop -s V -l version -d 'print the version'
complete -c hop -s h -l help -d 'show help'
