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
            case -f --file -s --set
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
complete -c run -l no-log -d 'Disable file logging'
complete -c run -l disable-log -d 'Disable file logging'
complete -c run -l no-color -d 'Disable colored output'
complete -c run -l trust -d 'Trust the project file without asking, then run it'
complete -c run -s c -l gen-config -d 'Generate default config'
complete -c run -l self-update -d 'update easyutils to the latest release'
complete -c run -l self-uninstall -d 'remove easyutils (keeps config, trust and logs)'
complete -c run -l self-purge -d 'remove easyutils and its data'
complete -c run -s V -l version -d 'Print the version'
complete -c run -s h -l help -d 'Show help'
complete -c run -a '(__run_targets)'
complete -c run -n __run_has_target -F
