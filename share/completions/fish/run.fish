function __run_config_args
    set -l tokens (commandline -opc)
    for i in (seq (count $tokens))
        if contains -- $tokens[$i] -f --file
            set -l next (math $i + 1)
            if test $next -le (count $tokens)
                printf '%s\n' --file $tokens[$next]
            end
        else if string match -q -- '--file=*' $tokens[$i]
            printf '%s\n' $tokens[$i]
        end
    end
end

function __run_targets
    run (__run_config_args) --targets 2>/dev/null
end

function __run_has_target
    set -l tokens (commandline -opc)
    set -l skip 0
    for token in $tokens[2..-1]
        if test $skip -eq 1
            set skip 0
            continue
        end
        switch $token
            case -f --file -s --set --install-completions
                set skip 1
            case '-*'
            case '*'
                return 0
        end
    end
    return 1
end

complete -c run -f
complete -c run -s n -l dry-run -d 'Show commands without executing'
complete -c run -s l -l list -d 'List variables and targets'
complete -c run -l targets -d 'Print targets and commands, tab separated'
complete -c run -s f -l file -rF -d 'Use this run.toml'
complete -c run -s s -l set -x -d 'Override a variable (NAME=VALUE)'
complete -c run -l init -d 'Create a starter run.toml in the current directory'
complete -c run -l disable-log -d 'Disable file logging'
complete -c run -l trust -d 'Trust the project file without asking, then run it'
complete -c run -s c -l gen-config -d 'Generate default config'
complete -c run -l install-completions -xa 'bash fish zsh nu all detect' -d 'Select completions to install or update'
complete -c run -s i -l install -d 'Install binary, man page, detected completions'
complete -c run -s r -l reinstall -d 'Reinstall binary, man page, selected completions'
complete -c run -s u -l update -d 'Update changed binary, man page, selected completions'
complete -c run -s x -l uninstall -d 'Remove binary, man page, completions'
complete -c run -s p -l purge -d 'Remove binary, man page, completions, and config'
complete -c run -s h -l help -d 'Show manual page'
complete -c run -a '(__run_targets)'
complete -c run -n __run_has_target -F
