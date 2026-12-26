# Agent Directives

## Project Specifics

- Name: scripts
- Description: Collection of fish functions and shell scripts for maintaining an Arch-based (CachyOS) system and its git repositories.
- Tech: fish shell, bash, python3, pacman/paccache, yay (AUR), git, jq, curl, fd, sqlite3, gzip, kscreen-doctor, ffmpeg, metaflac.

### Environment

- fish is the shell: user-facing commands must be fish-compatible.
- `bun` for JS/TS; `yay` (not paru) for AUR packages.
- `sudo` needs a password: give the exact command for the user to run.

### Key Files

Scripts live in `src/`, with music tooling in `src/music/` and the maintenance front end plus its backends in `src/sysdr/`:

- `src/sysdr/sysdr.fish` — interactive menu plus scriptable report/clean over self-registering backends (`# sysdr:` header); whitelist at `~/.config/sysdr/whitelist` (plain list, template `src/sysdr/whitelist.example`), tests in `src/sysdr/tests/`.
- `src/sysdr/backends/repository-clean.fish` — list then clean pacman/AUR package leftovers (orphans, caches, unneeded deps).
- `src/sysdr/backends/git-maintenance.fish` — safely optimize every git repo under a directory tree; report (and, with `-u`, untrack) tracked+ignored files.
- `src/big-files.fish` — list files above a size threshold (default 5 MB), largest first.
- `src/long-files.fish` — report text files over 400 lines, grouped by project.
- `src/old-files.fish` — list files not touched for 90 days, or directories with `-d`.
- `src/last-installed.fish` — colorized tail of pacman.log with version-diff highlighting.
- `src/install-apps.sh` — install a fixed set of repo and AUR packages.
- `src/lact-gaming.sh` — LACT Gaming hook: switch refresh rate and park/restore tray apps.
- `src/sysdr/backends/opencode-maintenance.sh` — back up, prune (dead-path, legacy, age) and VACUUM the OpenCode DB; clean snapshot dirs; rotate its log.
- `src/sysdr/backends/health-check.sh` — read-only report of system-wide issues (units, packages, logs, Btrfs, SMART).
- `src/music/flac-conversion.py` — scan a FLAC tree, transcode anything above 16-bit/48 kHz into a separate tree, verify the outputs.
- `src/music/artists-with-flac.sh` — list Music artists that contain at least one FLAC.
- `src/music/README.md` — flac-conversion workflow, defaults and caveats.
- `src/dicmerge/` — Python package (uv, hatchling, ruff, mypy, pytest): merge custom user dictionaries from KDE apps; tests in `src/dicmerge/tests/`.
- `README.md` — usage and overview.

### Workflow

#### Commands

- Install (fish): source `src/<name>.fish`, or copy to `~/.config/fish/functions/`.
- Install (shell): `chmod +x src/*.sh src/music/*.sh` and run directly.
- Install (Python): `uv tool install ./src/dicmerge` from the repository root.
- Dev: edit the script; reload fish config or re-source the file.
- Test: `fish -n src/<name>.fish` (fish syntax check) and `bash -n src/<name>.sh` (bash syntax check).
- Test (dicmerge): `just test` (runs `just test` in `src/dicmerge`).
- Check (dicmerge): `just check` (ruff, format check, mypy, pytest); `just lint` alone for ruff + mypy.
- Lint: none configured for the shell scripts; dicmerge via `just lint`.
- Format: `fish_indent src/<name>.fish` for fish; keep shell scripts POSIX/bash-clean; `just format` for dicmerge.
- Build: `just build` (dicmerge wheel + sdist).

#### Script Form

The form follows purpose, not language preference:

- `.fish` (sourced function) — interactive commands run from the user's fish session (report, prompt, colored output). Choose fish because `string`, `math`, `argparse`, `set_color` and `read -P` are cleaner than bash equivalents, and sourcing makes the command available directly in the shell.
- `.sh` (standalone executable) — non-interactive system integration: daemon hooks, provisioning/installers, anything run under `sudo` or by another process. These must not depend on the user's interactive shell.

When adding a script, pick the form from this rule. Don't convert a working script for consistency alone; the boundary is intentional.

### Tools

- File tools (glob, grep, read, write, edit, shell) are called directly, never as `tools.*` inside `execute`, which exposes only `browser.*`, `opencode.*` and `search()` results.

### Patterns

- Interactive/maintenance scripts: print a section header with `set_color`, dry-run report, then prompt, then execute guarded by `if test -n`.
- External dependency check: `command -q <tool>; and set var <tool>` pattern for optional tools (AUR helpers, etc.).
- Shared repo traversal: `find "$base" -name .git -prune` plus `git rev-parse --git-common-dir` to visit linked worktrees once.
- Skip repos with in-progress operations or locks (`index.lock`, `MERGE_HEAD`, rebase markers, …).
- Surface intentional defaults (keep-count, prune behavior) in dry-run output.

### File System Access

- Allowed: project root and below, plus `/tmp/*`.
- Read-only: `.env*`, `.git/`, `.docs/`.
- Everything else needs permission.
- Confirm before: adding or removing dependencies, anything outside the project root, deleting files, any destructive change.

### Verification

- After editing a fish file, run `fish -n src/<name>.fish` to confirm it parses.
- After editing a shell script, run `bash -n src/<name>.sh` to confirm it parses.
- After editing dicmerge, run `cd src/dicmerge && just test` (plus `ruff check` and `mypy src/`).
- Do not run destructive scripts in destructive mode during development unless the user asks.

---

## General Guidelines

### Code Changes

Apply these to code; answer other questions normally.

- Smallest complete change: reuse an existing helper the way the code does; else the stdlib or platform; else an installed dependency; else one line; else the minimum new code. No dependency for a few lines.
- Know the blast radius before editing: what it breaks for users (data it would destroy or expose, callers that stop working), and every caller, test, fixture, config and export it touches. Then finish it.
- Keep the codebase's structure: its layers, interfaces and conventions; improve incrementally, no rewrites; split files over 400 lines that mix concerns.
- When sizes tie, pick the option correct on edge cases; a one-liner that needs decoding is not short.
- For non-trivial work, propose the approach and confirm first, architectural changes included.
- No speculative options, flags, wrappers or "for later" code. Deletion beats addition: if the feature need not exist, say so in one line.
- Bug fix: root cause once in the shared code; moved or merged code keeps its validation and error handling.
- Never cut: input validation at trust boundaries, error handling that prevents data loss, security, accessibility, calibration the hardware needs, anything the user asked for.
- Named constants, no magic numbers; explicit types where the language has them; explicit error types, no suppressed exceptions.
- Comment only the non-obvious why; a known limit gets `shortcut: <the limit>, <when to upgrade>`.
- Docs: update existing ones when a public interface changes; create none unless asked.
- No git mutations (commit, push, reset, rebase, amend) unless instructed.
- KDE HIG; APCA over WCAG; international spelling.

### Testing

- Test only logic worth guarding. No tests for trivial changes or what the environment cannot verify (UI layout, click mapping).
- Risky logic (branching, loops, parsers, money, security, permissions) gets one small test or an assert-based self-check.

### Commits

- Print a conventional commit message in a fenced block on completion. Body only when the why is not obvious. The body is one line with no newlines.

### Style

- One idea per sentence and line. Answer first; at most two lines of support.
- Instructions: numbered, one action each, no recap.
- Essential facts only. A question ends with a one-sentence `TL;DR:`.
- No preamble, restating, hedging, disclaimers, self-reference, closing offers, alternatives, or footers.
- State a risk only with a concrete failure mode and trigger.
- Ask when requirements are ambiguous.
