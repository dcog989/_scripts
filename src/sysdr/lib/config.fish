# sysdr whitelist loader.
#
# The whitelist is a plain list, one entry per line; blank lines and lines
# starting with # are ignored. Lines starting with ~, / or . are paths: matching
# git repos are skipped and matching session paths are never pruned. Any other
# line is a health-check noise pattern and an exact package name never removed.

function __sysdr_config_path --description 'whitelist file path'
    if set -q SYSDR_WHITELIST; and test -n "$SYSDR_WHITELIST"
        path resolve -- $SYSDR_WHITELIST
        return
    end
    set -l base $XDG_CONFIG_HOME
    test -n "$base"; or set base $HOME/.config
    echo $base/sysdr/whitelist
end

function __sysdr_config_load --description 'read the whitelist into path and term lists'
    set -g __sysdr_config (__sysdr_config_path)
    set -g sysdr_paths
    set -g sysdr_terms
    test -f $__sysdr_config; or return 0
    for raw in (cat -- $__sysdr_config)
        set -l line (string trim -- $raw)
        test -z "$line"; and continue
        string match -q '#*' -- $line; and continue
        if string match -qr '^(~|/|\.)' -- $line
            set -a sysdr_paths $line
        else
            set -a sysdr_terms $line
        end
    end
end
