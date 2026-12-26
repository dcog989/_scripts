# scripts

A collection of scripts for maintaining Arch/CachyOS, pacman/AUR/git repositories, etc.

## Contents

| Script                                       | Type           | Purpose                                                              |
| -------------------------------------------- | -------------- | -------------------------------------------------------------------- |
| [`src/big-files.fish`](#big-files)           | fish function  | List files above a size threshold, largest first.                    |
| [`src/dicmerge/`](#dicmerge)                 | Python package | Merge custom user dictionaries from multiple Linux apps.             |
| [`src/install-apps.sh`](#install-apps)       | shell script   | Install a fixed set of repo and AUR packages.                        |
| [`src/lact-gaming.sh`](#lact-gaming)         | shell script   | LACT Gaming hook: switch monitor refresh rate and park/restore apps. |
| [`src/last-installed.fish`](#last-installed) | fish function  | List recently installed pacman/AUR apps.                             |
| [`src/long-files.fish`](#long-files)         | fish function  | List text files by line length, grouped by directory.                |
| [`src/music/artists-with-flac.sh`](#music)   | shell script   | List artists under `/mnt/data/Music` that contain FLAC files.        |
| [`src/music/date-fix.py`](#music)            | Python script  | Normalize date tags to a four-digit year.                            |
| [`src/music/flac-conversion.py`](#music)     | Python script  | Cap hi-res FLAC at 16-bit / 48 kHz into a separate target tree.      |
| [`src/old-files.fish`](#old-files)           | fish function  | List files older than a number of days. Use `-d` for directories.    |
| [`src/sysdr/`](#sysdr)                       | fish function  | Report and clean system, repos, packages and OpenCode in one pass.   |

---

## Install Fish Functions

```sh
ln -sf /path/to/src.fish ~/.config/fish/functions/   # symlink to fish functions directory
ln -sf /path/to/src/sysdr/sysdr.fish ~/.config/fish/functions/
```

`sysdr` resolves its own `lib/` and the backends through the symlink target, so the repo checkout must stay in place. Its whitelist is optional and created separately:

```sh
mkdir -p ~/.config/sysdr
cp /path/to/src/sysdr/whitelist.example ~/.config/sysdr/whitelist
```

## Install Shell Scripts

```sh
chmod +x /path/to/src.sh           # mark executable
ln -sf /path/to/src ~/.local/bin/  # symlink to `PATH`. Note: extension not needed here.
```

---

## The Scripts

### sysdr

Interactive menu, one tool at a time, over the backends in `src/sysdr/backends/`:

- `health-check.sh` — failed units, package files, logs, Btrfs, SMART.
- `repository-clean.fish` — orphan packages, pacman/AUR caches, stale downloads.
- `git-maintenance.fish` — gc/repack, remote prune, tracked+ignored files.
- `opencode-maintenance.sh` — DB rows, snapshots, log rotation, VACUUM.

Backends are plugins: each file starts with `# sysdr: section | report|clean | description`. Delete one and its menu entry, `list` row and command vanish; drop in another `.sh` (run with `bash`) or `.fish` (sourced, function named after the file called, `SYSDR_PHASE` set) and it appears.

```sh
sysdr
```

### tools

| option | function  | description                                                  |
| ------ | --------- | ------------------------------------------------------------ |
| 1      | health    | failed units, package files, logs, Btrfs, SMART  (read-only) |
| 2      | pkg       | orphans, pacman cache, stale downloads, AUR cache            |
| 3      | git       | gc/repack, remote prune, tracked+ignored files               |
| 4      | opencode  | DB rows, snapshots, log rotation, VACUUM                     |
| w      | whitelist | edit `~/.config/sysdr/whitelist`                             |
| q      | quit      | leave the menu                                               |

Each tool opens its own screen with `1 report` and, except health, `2 clean`; `b` goes back, `q` quits. Report is read-only and asks no cleanup questions; health-check may still prompt for `sudo` to run privileged checks. Clean asks once per section.

`w` opens `~/.config/sysdr/whitelist`: a plain list, one entry per line, `#` comments. Lines starting with `~`, `/` or `.` are paths (relative paths resolve from the current directory; matching git repos are skipped, matching session paths never pruned); any other line is a health-check noise pattern and an exact package name never removed. `src/sysdr/whitelist.example` shows the shape.

Without the menu: `sysdr report [SECTION...]` (exit 1 on findings) and `sysdr clean [-y] [SECTION...]`. Exit: 0 clean, 1 findings or failed section, 2 usage or backend error.

---

### big-files

Lists files above a size threshold (MB), grouped by enclosing `.git` project, largest first, with a green-to-red colour ramp. Hidden and ignored files included. Requires `fd` and `stat`.

```sh
big-files                # scan the current directory, over 5 MB
big-files /some/dir      # scan a specific directory
big-files 50             # files over 50 MB
big-files 0.5            # decimals are fine
big-files -s 50          # same, via flag
big-files /some/dir 50   # both
```

---

### install-apps

Installs a fixed set of packages: repo apps via `pacman`, AUR apps via `yay` (or `paru` when yay is absent). The repo step is a full `pacman -Syu`, so it never partial-upgrades. Edit the `REPO_APPS` / `AUR_APPS` arrays to change the set.

```sh
./src/install-apps.sh
```

---

### dicmerge

Python package: scans custom user dictionaries from Codebook, Firefox, Thunderbird, Obsidian, LibreOffice, KDE Sonnet, Joto, OpenCode, Vim/Neovim and Gedit, deduplicates case-insensitively, and writes one sorted wordlist. Confirming a run overwrites each source with the merged list, keeping a `.dicmerge.bak` copy first; a source whose app is running is skipped, since the app would save over it.

```sh
just install                        # install the `dicmerge` command
dicmerge                            # preview, then ask to write output and all sources
dicmerge --list-sources             # show discovered files
```

First run creates `~/.config/dicmerge/config.yaml`. Filters and custom sources live there. Requires Python 3.14 and `uv`; the only runtime dependency is PyYAML. Tests, ruff and mypy config are in `src/dicmerge/pyproject.toml`; see `src/dicmerge/README.md`.

---

### lact-gaming

LACT "Gaming" profile hook: monitor refresh switch plus parking background tray apps.

- `on` — records the active refresh mode, stops any running `cliptoo`, KopiaUI (either install: `~/.local/opt/KopiaUI/kopia-ui` or the packaged `/opt/KopiaUI/kopia-ui`) and Cachy-Update systray applet (`/usr/lib/arch-update/arch-update-tray`) instances (recording which), then switches `DP-1` to 240Hz.
- `off` — restores the recorded mode (120Hz fallback if none was captured), then restarts only the apps that were running at activation. Cachy-Update is started again as `cachy-update --tray`. KopiaUI is launched from `~/.local/opt/KopiaUI/kopia-ui` when that build exists, otherwise from `/opt/KopiaUI/kopia-ui`. State lives in `~/.local/state/lact-gaming/state`. Each restarted app is moved into an `app-<desktop-id>-<pid>.scope` under `app.slice` — the cgroup KDE's launcher creates — so System Monitor's Applications view lists it.

Idempotent: an existing state file (a previous `off` never fired) is kept rather than overwritten, so a later `off` still restores the right mode and apps. A failed relaunch keeps the state so a later `off` retries.

```sh
./src/lact-gaming.sh on     # gaming profile activated
./src/lact-gaming.sh off    # gaming profile deactivated
```

Point the LACT Gaming profile hooks at this script:

```yaml
hooks:
  activated: ~/Projects/_scripts/src/lact-gaming.sh on
  deactivated: ~/Projects/_scripts/src/lact-gaming.sh off
```

Requires `kscreen-doctor`, `loginctl`, `busctl` (systemd), `runuser` and `setsid` (util-Linux), plus `pgrep`/`pkill` (procps-ng) and `awk`.

The action runs against the logged-in session owner. It defaults to `SUDO_USER`, then the user of the first non-root `loginctl` session, then the current user; set `SESSION_USER` in the hook environment to pin it.

---

### last-installed

Colorized tail of `/var/log/pacman.log`. Actions are color-coded and labelled `major`, `minor`, `patch`, `build`, `pkgrel` or `epoch`; packages absent from every sync database (AUR/foreign) get a pink `*AUR` marker. Package names are linked (ctrl+click) to their relevant CachyOS package page.

Requires `awk` and `pacman`.

```sh
last-installed         # last 50 transactions
last-installed 100     # last 100
```

---

### long-files

Reports text files over 400 lines (or a custom limit), grouped by enclosing `.git` project, largest first. Files outside any `.git` project group by top-level directory. PDFs and lock files are skipped by extension; other binary detection is by content, so no extension whitelist. Hidden files and `.gitignore` matches are skipped (unlike `big-files`). Requires `fd`, `grep`, `xargs` and `awk`.

```sh
long-files                # scan the current directory, limit 400 lines
long-files /some/dir      # scan a specific directory
long-files 800            # custom line limit
long-files /some/dir 800  # both
```

---

### music

FLAC library tooling under `src/music/`. `flac-conversion.py` caps a library at 16-bit / 48 kHz into a separate tree; see `src/music/README.md` for its `scan` / `convert` / `verify` / `move` workflow, defaults and caveats. Its `move` mode is the only supported way to replace library files: it verifies each output before replacing it.

`date-fix.py` normalizes every date tag to its four-digit year (`2018 2018`, `2018-05-04`, `04/05/2018` → `2018`); a field holding several years keeps the first one. With `--fix` it rewrites the tags; a field with no four-digit year is reported and left alone. Dry run by default; audio is untouched.

`artists-with-flac.sh` prints each artist directory under `/mnt/data/Music` holding at least one FLAC. It hardcodes `/mnt/data/Music`.

```sh
./src/music/artists-with-flac.sh
./src/music/flac-conversion.py move     # replace verified outputs over the library
```

---

### old-files

Lists files not touched for 90 days (or a custom age), one `date`, `age`, `path` line each, sorted by path. Date and age ramp from pale red at 6 months to full red at 5 years and beyond; younger entries stay uncoloured. Prunes `.git`, `.cache`, `.bun`, `node_modules`, `target` and `.venv`, stays on one filesystem, and stops four levels below the base (`find -maxdepth 4`).

With `-d` it lists directories instead of files, reporting only those with no content touched since the cutoff; the date shown is the newest descendant's, and deeper matches collapse into their newest ancestor, so a dormant tree is reported once rather than per directory.

```sh
old-files                # scan the current directory, 90 days
old-files /some/dir      # scan a specific directory
old-files 30             # 30 days
old-files /some/dir 30   # both
old-files -d             # directories rather than files
```

---

## Dev

Every check goes through `just` at the repo root; `check` mirrors CI.

| Command               | Effect                                                                                     |
| --------------------- | ------------------------------------------------------------------------------------------ |
| `just` / `just check` | Lint, format check, tests, script tests, workflow lint and build — what CI runs.           |
| `just lint`           | ruff (dicmerge and `src/music`) plus mypy.                                                 |
| `just format`         | Apply ruff formatting and `just --fmt`; `format-check` reports without writing.            |
| `just test`           | dicmerge pytest suite.                                                                     |
| `just test-scripts`   | Behaviour tests for the shell scripts (`src/sysdr/tests/`).                                |
| `just shell`          | `shellcheck`, `bash -n`, `fish -n` and `fish_indent --check` for every script under `src`. |
| `just build`          | Wheel and sdist into `src/dicmerge/dist`.                                                  |
| `just init`           | Create or refresh the dicmerge uv environment.                                             |
| `just install`        | Install the `dicmerge` command with `uv tool install`; re-running replaces it.             |
| `just run`            | Run dicmerge from source.                                                                  |
| `just update`         | Refresh the dicmerge lockfile to the latest allowed versions.                              |
| `just clean`          | Remove build, coverage and tool artifacts.                                                 |
| `just doctor`         | Report which tools the recipes need are missing.                                           |
| `just workflows`      | actionlint and zizmor on `.github/workflows`.                                              |
| `just release`        | Bump, commit, tag and push from conventional commits (`cog bump --auto`).                  |

dicmerge recipes (`build`, `format`, `init`, `install`, `lint`, `run`, `test`, `update`) run inside `src/dicmerge`.

---

## License

[MIT License](LICENSE).
