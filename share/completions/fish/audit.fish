# fish completion for audit
complete -c audit -s a -l audit-only -d 'report problems; change nothing'
complete -c audit -s n -l dry-run -d 'same as --audit-only'
complete -c audit -l no-color -d 'disable colour'
complete -c audit -s V -l version -d 'print the version'
complete -c audit -s h -l help -d 'show help'
complete -c audit -x -a '(__fish_complete_directories)'
