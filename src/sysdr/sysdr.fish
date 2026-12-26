# sysdr - report and clean the system, repositories, packages and OpenCode.
#
# Backends are plugins under backends/: each declares a
# `# sysdr: SECTION | report|clean | DESCRIPTION` header. Delete a file and its
# section disappears from the menu and commands; drop in a new one and it
# appears.
#
# Usage:
#   sysdr                       interactive menu (default)
#   sysdr report [SECTION...]   scriptable read-only run; exit 1 on findings
#   sysdr clean [-y] [SECTION...]  scriptable clean, asks per section
#   sysdr list                  sections, config path, effective whitelist
#
# Sections default to all, in the order above. health is read-only, so clean
# runs it only when named. Exit: 0 clean, 1 findings (report) or failed section
# (clean), 2 usage or backend error.
#
# Whitelist: $XDG_CONFIG_HOME/sysdr/whitelist, a plain list, one entry per line:
#   lines starting with ~ / .   paths to skip (git repos, session paths)
#   anything else               health noise pattern + package name never removed

set -g __sysdr_home (path dirname (path resolve (status filename)))

# Reloads the implementation on every call: fish caches an autoloaded function
# in memory, which otherwise hides edits until the shell restarts.
function sysdr --description 'Report and clean system, repo, package and OpenCode state'
    source "$__sysdr_home/lib/main.fish"; or return 2
    __sysdr_main $argv
end
