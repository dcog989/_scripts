# sysdr implementation: sourced on every `sysdr` call by sysdr.fish, so edits
# take effect in the current shell without reloading the function.

set -g __sysdr_backends "$__sysdr_home/backends"
source "$__sysdr_home/lib/config.fish"

function __sysdr_color --argument-names spec
    set -l seq (set_color $spec)
    if test (count $seq) -eq 0
        echo ''
    else
        echo $seq
    end
end

function __sysdr_palette --description 'set colour globals; empty off a terminal'
    if isatty stdout; and not set -q NO_COLOR
        set -g __sysdr_ok (__sysdr_color green)
        set -g __sysdr_warn (__sysdr_color yellow)
        set -g __sysdr_err (__sysdr_color red)
        set -g __sysdr_dim (__sysdr_color brblack)
        set -g __sysdr_bold (__sysdr_color --bold)
        set -g __sysdr_blue (__sysdr_color blue)
        set -g __sysdr_off (__sysdr_color normal)
    else
        # empty strings, not unset: an unset variable next to a quoted literal
        # drops the whole word in fish
        set -g __sysdr_ok ''
        set -g __sysdr_warn ''
        set -g __sysdr_err ''
        set -g __sysdr_dim ''
        set -g __sysdr_bold ''
        set -g __sysdr_blue ''
        set -g __sysdr_off ''
    end
end

# Backends are plugins: every *.sh / *.fish file in backends/ that starts with
#   # sysdr: SECTION | report|clean | DESCRIPTION
# is listed in the menu. Delete a file and its section vanishes; add one and it
# appears (shell: run via bash; fish: sourced, function named after the file
# called, SYSDR_PHASE in the environment). Unknown sections still need a case in
# __sysdr_run for their own flags.
function __sysdr_plugins --description 'installed backends as section|mode|desc|path'
    for file in (find $__sysdr_backends -maxdepth 1 -type f '(' -name '*.sh' -o -name '*.fish' ')' 2>/dev/null | sort)
        set -l header (string match -r -- '^# sysdr: .*' <$file | head -1)
        test -n "$header"; or continue
        set -l parts (string split -m 3 ' | ' -- (string replace -r '^# sysdr: ' '' -- $header))
        set -l bad 0
        test (count $parts) -eq 3; or set bad 1
        test $bad -eq 0; and not string match -qr '^[a-z][a-z0-9_-]*$' -- $parts[1]; and set bad 1
        test $bad -eq 0; and not contains -- $parts[2] report clean; and set bad 1
        if test $bad -eq 1
            echo "sysdr: bad plugin header: $file" >&2
            continue
        end
        printf '%s|%s|%s|%s\n' $parts[1] $parts[2] $parts[3] $file
    end
end

function __sysdr_plugin_field --argument-names section index
    for line in (__sysdr_plugins)
        set -l parts (string split -m 3 '|' -- $line)
        if test "$parts[1]" = "$section"
            echo $parts[$index]
            return 0
        end
    end
    return 1
end

function __sysdr_sections --description 'installed sections: preferred order, then any others sorted'
    set -l present
    for line in (__sysdr_plugins)
        set -l section (string split -m 3 '|' -- $line)[1]
        contains -- $section $present; or set -a present $section
    end
    set -l ordered
    for section in health pkg git opencode
        contains -- $section $present; and set -a ordered $section
    end
    if set -q present[1]
        for section in (printf '%s\n' $present | sort -u)
            contains -- $section $ordered; or set -a ordered $section
        end
    end
    printf '%s\n' $ordered
end

function __sysdr_section_desc --argument-names section
    __sysdr_plugin_field $section 3
end

function __sysdr_usage
    printf '%s\n' \
        'sysdr - report and clean system, repository, package and OpenCode state' \
        '' \
        'Usage:' \
        '  sysdr                         interactive menu (default)' \
        '  sysdr report [SECTION...]     read-only; exit 1 when something was found' \
        '  sysdr clean [-y] [SECTION...] ask per section, then run that backend' \
        '  sysdr list                    sections, whitelist file, effective whitelist' \
        '' \
        'Sections (installed backends, default: all):'
    for section in (__sysdr_sections)
        printf '  %-9s %-8s %s\n' $section (__sysdr_plugin_field $section 2) (__sysdr_section_desc $section)
    end
    printf '%s\n' \
        '' \
        'Env:' \
        '  SYSDR_WHITELIST  whitelist file (default $XDG_CONFIG_HOME/sysdr/whitelist)' \
        '  NO_COLOR         disable colour'
end

function __sysdr_expand --argument-names value
    path resolve -- (string replace -r '^~(?=/|$)' $HOME -- $value)
end

function __sysdr_values --description 'comma-joined list or a dim none'
    if test (count $argv) -eq 0
        echo $__sysdr_dim'none'$__sysdr_off
    else
        string join ', ' -- $argv
    end
end

function __sysdr_load_backend --description 'source the installed fish backends'
    for line in (__sysdr_plugins)
        set -l file (string split -m 3 '|' -- $line)[4]
        if string match -q '*.fish' -- $file
            source $file; or return 1
        end
    end
end

function __sysdr_sudo_prime --description 'ask for sudo once before the first clean step'
    set -q __sysdr_sudo_primed; and return 0
    command -q sudo; or return 0
    isatty stdin; or return 0
    sudo -n true 2>/dev/null; and set -g __sysdr_sudo_primed 1; and return 0
    echo $__sysdr_dim'sudo password needed for package cleanup'$__sysdr_off
    sudo -v; and set -g __sysdr_sudo_primed 1
end

function __sysdr_confirm --argument-names section
    isatty stdin; or return 1
    read -l ans -P "Clean $section? [y/N] "
    string match -qi 'y*' -- $ans
end

# argv from the whitelist, shared by report and clean
function __sysdr_phase_args
    set -g __sysdr_git_args
    set -g __sysdr_excludes
    for path in $sysdr_paths
        set -a __sysdr_git_args -x (__sysdr_expand $path)
        # opencode compares literal prefixes; strip a trailing glob
        set -a __sysdr_excludes (string replace -r '/\*$' '' -- (__sysdr_expand $path))
    end
    set -g __sysdr_pkg_args
    for term in $sysdr_terms
        set -a __sysdr_pkg_args -x $term
    end
    set -g __sysdr_roots $HOME/Projects
    # health-check ignores its own file; add the whitelist's non-path entries
    set -g __sysdr_health_ignore
    if set -q sysdr_terms[1]
        set -l user_ignore
        if set -q HEALTH_CHECK_IGNORE; and test -n "$HEALTH_CHECK_IGNORE"
            set user_ignore $HEALTH_CHECK_IGNORE
        else
            set -l base $XDG_CONFIG_HOME
            test -n "$base"; or set base $HOME/.config
            set user_ignore $base/health-check/ignore
        end
        if test -f $user_ignore
            set -a __sysdr_health_ignore (cat -- $user_ignore)
        end
        set -a __sysdr_health_ignore $sysdr_terms
    end
end

function __sysdr_run --argument-names phase section
    switch $section
        case health
            if set -q __sysdr_health_ignore[1]
                set -l ignore_file (mktemp)
                printf '%s\n' $__sysdr_health_ignore >$ignore_file
                env HEALTH_CHECK_IGNORE=$ignore_file bash "$__sysdr_backends/health-check.sh"
                set -l rc $status
                rm -f -- $ignore_file
                return $rc
            end
            bash "$__sysdr_backends/health-check.sh"
        case pkg
            __sysdr_load_backend; or return 2
            test $phase = clean; and __sysdr_sudo_prime
            if test $phase = report
                repository-clean --report $__sysdr_pkg_args
            else
                repository-clean --yes $__sysdr_pkg_args
            end
        case git
            __sysdr_load_backend; or return 2
            if test $phase = report
                git-maintenance -n $__sysdr_git_args
            else
                git-maintenance -u $__sysdr_git_args
            end
        case opencode
            set -lx ROOTS (string join ' ' -- $__sysdr_roots)
            set -lx EXCLUDES (string join ' ' -- $__sysdr_excludes)
            # declared outside the if: fish scopes `set -l` to the block
            set -lx DRY_RUN 0
            set -lx ASSUME_YES 0
            set -l backup 1
            set -q BACKUP; and test -n "$BACKUP"; and set backup $BACKUP
            set -lx BACKUP $backup
            set -l dead_grace 7
            set -q DEAD_GRACE_DAYS; and test -n "$DEAD_GRACE_DAYS"; and set dead_grace $DEAD_GRACE_DAYS
            set -lx DEAD_GRACE_DAYS $dead_grace
            set -l max_age 0
            set -q SESSION_MAX_AGE_DAYS; and test -n "$SESSION_MAX_AGE_DAYS"; and set max_age $SESSION_MAX_AGE_DAYS
            set -lx SESSION_MAX_AGE_DAYS $max_age
            set -l do_vacuum 1
            set -q DO_VACUUM; and test -n "$DO_VACUUM"; and set do_vacuum $DO_VACUUM
            set -lx DO_VACUUM $do_vacuum
            if test $phase = report
                set -x DRY_RUN 1
            else
                # sysdr already confirmed the section
                set -x ASSUME_YES 1
            end
            bash "$__sysdr_backends/opencode-maintenance.sh"
        case '*'
            # generic plugin: .sh run through bash, .fish sourced and the
            # function named after the file called; SYSDR_PHASE is set
            set -l file (__sysdr_plugin_field $section 4)
            if test -z "$file"
                echo "sysdr: no backend for section: $section" >&2
                return 2
            end
            set -lx SYSDR_PHASE $phase
            if string match -q '*.sh' -- $file
                bash $file
            else if string match -q '*.fish' -- $file
                __sysdr_load_backend; or return 2
                set -l fn (string replace -r '\.fish$' '' -- (path basename $file))
                $fn
            else
                echo "sysdr: unsupported backend: $file" >&2
                return 2
            end
    end
end

function __sysdr_phase --argument-names phase
    set -l wanted $argv[2..-1]
    set -l all (__sysdr_sections)

    if test (count $wanted) -gt 0
        for section in $wanted
            if not contains -- $section $all
                echo "sysdr: unknown section: $section" >&2
                echo "sections: $all" >&2
                return 2
            end
        end
    else
        set wanted $all
        if test $phase = clean
            set -l cleanable
            for section in $wanted
                test (__sysdr_plugin_field $section 2) = clean; and set -a cleanable $section
            end
            set wanted $cleanable
        end
    end

    __sysdr_config_load; or return 2
    __sysdr_phase_args
    __sysdr_palette

    echo
    echo $__sysdr_bold"sysdr $phase"$__sysdr_off"  "(date '+%Y-%m-%d %H:%M %z')
    if not test -f $__sysdr_config
        echo $__sysdr_dim"whitelist: $__sysdr_config (missing; example $__sysdr_home/whitelist.example)"$__sysdr_off
    end

    set -l results
    for section in $wanted
        set -l started (date +%s)
        echo
        echo $__sysdr_dim"-- "$__sysdr_off$__sysdr_bold$__sysdr_blue"$section"$__sysdr_off$__sysdr_dim": "(__sysdr_section_desc $section)$__sysdr_off

        if test $phase = clean; and test (__sysdr_plugin_field $section 2) = report
            echo $__sysdr_dim'read-only; nothing to clean'$__sysdr_off
            set -a results "$section|read-only|0|$__sysdr_dim"
            continue
        end
        if test $phase = clean; and test $__sysdr_assume_yes = 0; and not __sysdr_confirm $section
            echo $__sysdr_dim'skipped'$__sysdr_off
            set -a results "$section|skipped|0|$__sysdr_dim"
            continue
        end

        __sysdr_run $phase $section
        set -l rc $status
        set -l elapsed (math (date +%s) - $started)

        set -l text ok
        set -l colour $__sysdr_ok
        switch $rc
            case 0
                set text ok
            case 1
                set colour $__sysdr_warn
                if test $phase = report
                    set text findings
                else
                    set text failed
                end
            case '*'
                set text "error $rc"
                set colour $__sysdr_err
        end
        set -a results "$section|$text|$elapsed|$colour"
    end

    set -l state 0
    set -l total 0
    echo
    echo $__sysdr_bold'summary'$__sysdr_off
    for entry in $results
        set -l f (string split -m 3 '|' -- $entry)
        printf '  %-9s %s%s%s  %s%ss%s\n' $f[1] $f[4] $f[2] $__sysdr_off $__sysdr_dim $f[3] $__sysdr_off
        set total (math $total + $f[3])
        switch $f[2]
            case ok read-only skipped
            case findings failed
                test $state -lt 1; and set state 1
            case '*'
                set state 2
        end
    end
    echo $__sysdr_dim"  total     "$total"s"$__sysdr_off
    return $state
end

function __sysdr_list --description 'sections, whitelist path, effective whitelist'
    __sysdr_config_load
    __sysdr_palette
    echo $__sysdr_bold'sections'$__sysdr_off
    for section in (__sysdr_sections)
        set -l kind clean
        test (__sysdr_plugin_field $section 2) = report; and set kind read-only
        printf '  %-9s %s%-9s%s %s\n' $section $__sysdr_dim $kind $__sysdr_off (__sysdr_section_desc $section)
    end
    echo
    echo $__sysdr_bold'whitelist'$__sysdr_off" $__sysdr_config"
    if not test -f $__sysdr_config
        echo "  missing; copy $__sysdr_home/whitelist.example or press w in the menu"
        return 0
    end
    printf '  %-8s %s\n' paths (__sysdr_values $sysdr_paths)
    printf '  %-8s %s\n' terms (__sysdr_values $sysdr_terms)
end

function __sysdr_menu_draw --description 'paint the main menu'
    printf '\033[H\033[2J'
    echo $__sysdr_bold"sysdr"$__sysdr_off"  "(hostname)"  kernel "(uname -r)
    echo
    echo $__sysdr_bold"tools"$__sysdr_off
    set -l i 0
    for section in (__sysdr_sections)
        set i (math $i + 1)
        set -l desc (__sysdr_section_desc $section)
        set -l tag ''
        test (__sysdr_plugin_field $section 2) = report; and set tag '  '$__sysdr_warn'(read-only)'$__sysdr_off
        printf '  %s  %s%-9s%s %s%s\n' $__sysdr_ok$i$__sysdr_off $__sysdr_bold $section $__sysdr_off $desc $tag
    end
    echo
    set -l total (math (count $sysdr_paths) + (count $sysdr_terms))
    set -l shown (string replace -- $HOME '~' $__sysdr_config)
    if test -f $__sysdr_config
        printf '  %s  %s\n' $__sysdr_ok"w"$__sysdr_off "whitelist  $shown ($total entry(s))"
    else
        printf '  %s  %s\n' $__sysdr_ok"w"$__sysdr_off "whitelist  $shown (not created)"
    end
    printf '  %s  %s\n' $__sysdr_ok"q"$__sysdr_off quit
end

function __sysdr_tool_draw --argument-names section
    printf '\033[H\033[2J'
    echo $__sysdr_bold"sysdr > "$__sysdr_off$__sysdr_bold$__sysdr_blue"$section"$__sysdr_off"  "(__sysdr_section_desc $section)
    echo
    printf '  %s  %s\n' $__sysdr_ok"1"$__sysdr_off report
    if test (__sysdr_plugin_field $section 2) = clean
        printf '  %s  %s\n' $__sysdr_ok"2"$__sysdr_off clean
    end
    echo
    printf '  %s  %s\n' $__sysdr_ok"b"$__sysdr_off back
    printf '  %s  %s\n' $__sysdr_ok"q"$__sysdr_off quit
end

function __sysdr_tool_run --argument-names action section
    set -g __sysdr_assume_yes 0
    if test $action = clean
        echo
        echo $__sysdr_bold"  clean: $section"$__sysdr_off
        read -n 1 -l ans -P '  run? [y/N] '
        echo
        string match -qi 'y*' -- $ans; or return 1
        set -g __sysdr_assume_yes 1
    end
    printf '\033[H\033[2J'
    __sysdr_phase $action $section
    set -l rc $status
    echo
    echo '  press any key to continue'
    read -n 1 -l dummy
    return $rc
end

function __sysdr_tool_menu --argument-names section
    while true
        __sysdr_tool_draw $section
        read -n 1 -l key -P '  > '
        or return 2
        echo
        switch $key
            case 1 r R
                __sysdr_tool_run report $section
            case 2 c C
                test (__sysdr_plugin_field $section 2) = clean; or continue
                __sysdr_tool_run clean $section
            case b B
                return 0
            case q Q
                return 2
        end
    end
end

function __sysdr_editor --description 'editor from VISUAL/EDITOR, else first installed TUI editor'
    for val in "$VISUAL" "$EDITOR"
        test -n "$val"; or continue
        set -l name (string split ' ' -- $val)[1]
        if command -q $name
            echo $val
            return 0
        end
    end
    for candidate in fresh micro nano vim vi
        if command -q $candidate
            echo $candidate
            return 0
        end
    end
    return 1
end

function __sysdr_menu_whitelist
    if not test -f $__sysdr_config
        mkdir -p (path dirname $__sysdr_config)
        cp "$__sysdr_home/whitelist.example" $__sysdr_config
    end
    set -l editor (__sysdr_editor)
    if test -z "$editor"
        echo "  no editor found (set EDITOR); whitelist is $__sysdr_config"
        sleep 2
        return 1
    end
    printf '\033[H\033[2J'
    set -l cmd (string split ' ' -- $editor)
    command $cmd $__sysdr_config
    __sysdr_config_load
end

function __sysdr_menu --description 'interactive menu'
    __sysdr_config_load
    __sysdr_palette
    set -g __sysdr_assume_yes 0
    while true
        __sysdr_menu_draw
        read -n 1 -l key -P '  > '
        or return 0
        echo
        switch $key
            case 1 2 3 4 5 6 7 8 9
                set -l all (__sysdr_sections)
                test $key -le (count $all); or continue
                __sysdr_tool_menu $all[$key]
                if test $status -eq 2
                    printf '\033[H\033[2J'
                    return 0
                end
            case w W
                __sysdr_menu_whitelist
            case q Q
                printf '\033[H\033[2J'
                return 0
        end
    end
end

function __sysdr_main --description 'implementation entry point; re-sourced on every call'
    if test (count $argv) -eq 0
        if isatty stdin; and isatty stdout
            __sysdr_menu
            return
        end
        __sysdr_usage >&2
        return 2
    end
    set -l cmd $argv[1]
    set -e argv[1]
    set -g __sysdr_assume_yes 0
    switch $cmd
        case report
            __sysdr_phase report $argv
        case clean
            argparse y/yes -- $argv; or return 2
            set -q _flag_yes[1]; and set -g __sysdr_assume_yes 1
            __sysdr_phase clean $argv
        case list
            __sysdr_list
        case help -h --help
            __sysdr_usage
        case '*'
            echo "sysdr: unknown command: $cmd" >&2
            __sysdr_usage >&2
            return 2
    end
end
