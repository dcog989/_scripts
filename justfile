# --- just conventions ---------------------------------------------------------------
# - One runner per repo: no Makefile; scripts stay in package.json/Cargo.toml; CI calls `just`, never the tool underneath.
# - Same recipe names everywhere; add a recipe instead of typing the raw tool.
# - Stages exist where the project has them; a missing stage is exempt, lint and format never.
# - `install` is the only `sudo` recipe. Optional: dev, run, package, clean, update, release.
# - check mirrors CI, lockfiles included (`cargo test --locked`, `bun install --frozen-lockfile`); jobs may narrow it to `just lint` / `just test`.
# - Forwarding recipes are one body line, never the script body; cross-directory work lives here, not in a `package.json` script that `cd`s away.
# - Recipes hold only unguessable knowledge: flags, ordering, env vars, install prefixes, tool versions; not a `cargo build` alias.
# - POSIX `sh` unless fish is needed; no secrets, no network in `check`, no system mutation outside `install`.
# - No recipe installs or downloads tools: call them from PATH; CI pins and installs them.
# - CI jobs that lack a tool narrow `check`, never add an install step to a recipe.
# - Hooks pass file lists to `*-staged` and argument recipes.
# - Edit this header in `~/Projects/.scaffold/template/_lang_root/*/justfile.jinja` first, then the repos.
# --- end just conventions -----------------------------------------------------------

import? 'format.just'

#----------------------------------------------------------------------
# The Python project lives in src/dicmerge; its recipes run there.
dir := "src/dicmerge"

#----------------------------------------------------------------------
# Verify the repo: lint, format check, tests, scripts, workflows and build.
default: check

#----------------------------------------------------------------------
# Wheel and sdist into src/dicmerge/dist (also attached to GitHub releases).
build:
    cd {{ dir }} && uv build

#----------------------------------------------------------------------
# Print the changelog for a tag (`just changelog v1.2.3`).
changelog at:
    cog changelog --at {{ at }}

#----------------------------------------------------------------------
# Lint, format check, tests, scripts, workflows and build.
check: check-release workflows

#----------------------------------------------------------------------
# Everything a release publishes; workflow lint is a pull-request check.
check-release: lint format-check test test-scripts shell build

#----------------------------------------------------------------------
# Remove build, coverage and tool artifacts. Sources and uv's cache are untouched.
clean:
    # shortcut: known artifact paths; extend when a new tool writes elsewhere.
    rm -rf dist build htmlcov coverage {{ dir }}/dist {{ dir }}/build {{ dir }}/htmlcov {{ dir }}/coverage
    find . -path ./.git -prune -o -type f \( -name coverage.xml -o -name '.coverage*' \) -exec rm -f {} +
    find . -type d \( -name .venv -o -name __pycache__ -o -name .ruff_cache -o -name .mypy_cache -o -name .pytest_cache -o -name '*.egg-info' \) -prune -exec rm -rf {} +

#----------------------------------------------------------------------
# Verify commit messages in a range (`just commits origin/main..HEAD`).
commits range="origin/main..HEAD":
    cog check {{ range }}

#----------------------------------------------------------------------
# Report which tools the recipes need are missing.
doctor:
    #!/bin/sh
    set -u
    missing=0
    for tool in actionlint bash cog fish git just shellcheck sqlite3 uv zizmor shfmt taplo yamlfmt; do
        if command -v "$tool" >/dev/null 2>&1; then
            printf 'ok      %s\n' "$tool"
        else
            printf 'MISSING %s\n' "$tool"
            missing=1
        fi
    done
    exit "$missing"

#----------------------------------------------------------------------
# Rewrite formatting.
format: format-config
    cd {{ dir }} && uv run --locked ruff format src tests ../music
    just --fmt

#----------------------------------------------------------------------
# Fail if anything needs formatting.
format-check: format-config-check format-check-py
    just --fmt --check

#----------------------------------------------------------------------
# Fail if Python files need formatting; no shfmt, taplo or yamlfmt needed.
format-check-py:
    cd {{ dir }} && uv run --locked ruff format --check src tests ../music

#----------------------------------------------------------------------
# Create or refresh the dicmerge environment.
init:
    cd {{ dir }} && uv sync --all-groups --locked

#----------------------------------------------------------------------
# Install the `dicmerge` command with uv; re-running replaces the existing install.
install:
    cd {{ dir }} && uv tool install --force .

#----------------------------------------------------------------------
# Ruff lint (dicmerge and music) and mypy types.
lint:
    cd {{ dir }} && uv run --locked ruff check src tests ../music
    cd {{ dir }} && uv run --locked mypy src/

#----------------------------------------------------------------------
# Bump, commit, tag and push the version from conventional commits.
release:
    cog bump --auto

#----------------------------------------------------------------------
# Run dicmerge from source.
run:
    cd {{ dir }} && uv run dicmerge

#----------------------------------------------------------------------
# Syntax-check and lint every shell and fish script.
shell:
    # shortcut: hidden directories are pruned; add -prune entries for non-hidden build output.
    find src -name '.*' -prune -o -type f -name '*.sh' -exec shellcheck {} +
    find src -name '.*' -prune -o -type f -name '*.sh' -exec bash -n {} \;
    find src -name '.*' -prune -o -type f -name '*.fish' -exec fish -n {} \;
    find src -name '.*' -prune -o -type f -name '*.fish' -exec fish_indent --check {} +

#----------------------------------------------------------------------
# Run the behaviour tests for the shell scripts.
test-scripts:
    bash src/sysdr/tests/opencode-maintenance.test.sh
    bash src/sysdr/tests/config.test.sh
    bash src/sysdr/tests/sysdr.test.sh

#----------------------------------------------------------------------
# Run the dicmerge test suite.
test:
    cd {{ dir }} && uv run --locked pytest

#----------------------------------------------------------------------
# Refresh the dicmerge lockfile to the latest allowed versions.
update:
    cd {{ dir }} && uv lock --upgrade

#----------------------------------------------------------------------
# Lint workflows with actionlint and zizmor (auditor persona).
workflows:
    actionlint
    zizmor --offline --persona=auditor .github/workflows
