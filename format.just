# Format shell, TOML and YAML files.
format-config:
    files=$(git ls-files -co --exclude-standard -- '*.sh' | while IFS= read -r f; do [ -e "$f" ] && printf '%s\n' "$f"; done); [ -z "$files" ] || shfmt -w $files
    taplo fmt
    yamlfmt -gitignore_excludes .

# Fail if shell, TOML or YAML files need formatting.
format-config-check:
    files=$(git ls-files -co --exclude-standard -- '*.sh' | while IFS= read -r f; do [ -e "$f" ] && printf '%s\n' "$f"; done); [ -z "$files" ] || shfmt -d $files
    taplo fmt --check
    yamlfmt -lint -gitignore_excludes .
