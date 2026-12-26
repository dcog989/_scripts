#!/usr/bin/env bash
# Behaviour tests for the sysdr front end: whitelist argument plumbing,
# opencode clean defaults, menu selection past four plugins, exit codes and
# reloading newly added fish backends.
set -euo pipefail

repo=$(cd "$(dirname "$0")/../../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

fail() {
  printf 'FAIL: %s\n' "$*" >&2
  exit 1
}

# --- whitelist paths normalise, health ignore follows XDG/env ---------------
mkdir -p "$work/worktree" "$work/xdg/health-check"
printf 'XDG-NOISE\n' >"$work/xdg/health-check/ignore"
printf 'CUSTOM-NOISE\n' >"$work/custom-ignore"
cat >"$work/whitelist" <<'CFG'
# path entries
./worktree/*
/tmp/archive/
linux-cachyos
CFG

cat >"$work/phase.fish" <<'FISH'
set -g SYSDR_WHITELIST "$WORK/whitelist"
set -g XDG_CONFIG_HOME "$WORK/xdg"
if set -q CUSTOM_IGNORE
    set -gx HEALTH_CHECK_IGNORE "$CUSTOM_IGNORE"
end
set -g __sysdr_home "$REPO/src/sysdr"
source "$__sysdr_home/lib/main.fish"
__sysdr_config_load
__sysdr_phase_args
echo "git=$__sysdr_git_args"
echo "excludes=$__sysdr_excludes"
echo "pkg=$__sysdr_pkg_args"
echo "ignore=$__sysdr_health_ignore"
FISH

out=$(cd "$work" && WORK="$work" REPO="$repo" fish --no-config "$work/phase.fish")
grep -Fxq "git=-x $work/worktree/* -x /tmp/archive" <<<"$out" ||
  fail "relative/trailing whitelist paths not normalised: $out"
grep -Fxq "excludes=$work/worktree /tmp/archive" <<<"$out" ||
  fail "opencode excludes not normalised: $out"
grep -Fxq "pkg=-x linux-cachyos" <<<"$out" ||
  fail "whitelist term not passed to package cleanup: $out"
grep -Fxq "ignore=XDG-NOISE linux-cachyos" <<<"$out" ||
  fail "XDG health ignore not merged: $out"

out=$(cd "$work" && WORK="$work" REPO="$repo" CUSTOM_IGNORE="$work/custom-ignore" \
  fish --no-config "$work/phase.fish")
grep -Fxq "ignore=CUSTOM-NOISE linux-cachyos" <<<"$out" ||
  fail "HEALTH_CHECK_IGNORE not preserved: $out"

# --- opencode clean gets non-interactive defaults and keeps env overrides ---
mkdir -p "$work/ocbacks"
cat >"$work/ocbacks/opencode-maintenance.sh" <<'SH'
#!/bin/sh
printf 'BACKUP=%s GRACE=%s AGE=%s VACUUM=%s ASSUME=%s DRY=%s\n' \
  "$BACKUP" "$DEAD_GRACE_DAYS" "$SESSION_MAX_AGE_DAYS" "$DO_VACUUM" "$ASSUME_YES" "$DRY_RUN"
SH
cat >"$work/opencode.fish" <<'FISH'
set -g SYSDR_WHITELIST "$WORK/missing"
set -g __sysdr_home "$REPO/src/sysdr"
source "$__sysdr_home/lib/main.fish"
set -g __sysdr_backends "$WORK/ocbacks"
__sysdr_config_load
__sysdr_phase_args
__sysdr_run clean opencode
FISH

out=$(env -u BACKUP -u DEAD_GRACE_DAYS -u SESSION_MAX_AGE_DAYS -u DO_VACUUM \
  WORK="$work" REPO="$repo" fish --no-config "$work/opencode.fish")
[ "$out" = "BACKUP=1 GRACE=7 AGE=0 VACUUM=1 ASSUME=1 DRY=0" ] ||
  fail "opencode clean defaults wrong: $out"

out=$(env -u BACKUP -u DEAD_GRACE_DAYS -u DO_VACUUM SESSION_MAX_AGE_DAYS=30 \
  WORK="$work" REPO="$repo" fish --no-config "$work/opencode.fish")
[ "$out" = "BACKUP=1 GRACE=7 AGE=30 VACUUM=1 ASSUME=1 DRY=0" ] ||
  fail "opencode clean env override lost: $out"

# --- menu reaches a fifth plugin --------------------------------------------
mkdir -p "$work/home/backends"
for s in a b c d e; do
  printf '# sysdr: %s | report | plugin %s\necho %s-RAN\n' "$s" "$s" "${s^^}" \
    >"$work/home/backends/$s.sh"
done
cat >"$work/menu.fish" <<'FISH'
set -g SYSDR_WHITELIST "$WORK/missing"
set -g __sysdr_home "$REPO/src/sysdr"
source "$__sysdr_home/lib/main.fish"
set -g __sysdr_backends "$WORK/home/backends"
__sysdr_menu
FISH

out=$(printf '51xq' | WORK="$work" REPO="$repo" fish --no-config "$work/menu.fish" 2>&1)
grep -qx 'E-RAN' <<<"$out" || fail "menu digit 5 did not run section e: $out"
grep -qx 'A-RAN' <<<"$out" && fail "menu digit 5 ran wrong section: $out"

# --- report/clean exit codes and failed clean section -----------------------
mkdir -p "$work/exitbacks"
cat >"$work/exitbacks/ok.sh" <<'SH'
# sysdr: ok | report | exits 0
exit 0
SH
cat >"$work/exitbacks/bad.sh" <<'SH'
# sysdr: bad | report | exits 1
exit 1
SH
cat >"$work/exitbacks/cleanbad.sh" <<'SH'
# sysdr: cleanbad | clean | exits 1
exit 1
SH
cat >"$work/main.fish" <<'FISH'
set -g SYSDR_WHITELIST "$WORK/missing"
set -g __sysdr_home "$REPO/src/sysdr"
source "$__sysdr_home/lib/main.fish"
set -g __sysdr_backends "$WORK/exitbacks"
__sysdr_main $argv
FISH

run_main() {
  local rc
  set +e
  WORK="$work" REPO="$repo" fish --no-config "$work/main.fish" "$@" >/dev/null 2>&1
  rc=$?
  set -e
  printf '%s' "$rc"
}

[ "$(run_main report ok)" = 0 ] || fail "report ok exit code wrong"
[ "$(run_main report bad)" = 1 ] || fail "report finding exit code wrong"
[ "$(run_main clean -y cleanbad)" = 1 ] || fail "failed clean exit code wrong"
[ "$(run_main report nope)" = 2 ] || fail "unknown section exit code wrong"

# --- newly added fish backend is picked up without a new shell --------------
mkdir -p "$work/reload"
printf '# sysdr: late | report | added later\nfunction late\n  echo LATE-RAN\nend\n' \
  >"$work/reload/late.tmp"
cat >"$work/reload.fish" <<'FISH'
set -g SYSDR_WHITELIST "$WORK/missing"
set -g __sysdr_home "$REPO/src/sysdr"
source "$__sysdr_home/lib/main.fish"
set -g __sysdr_backends "$WORK/reload/backends"
__sysdr_load_backend
mv "$WORK/reload/late.tmp" "$WORK/reload/backends/late.fish"
__sysdr_load_backend
late
FISH
mkdir -p "$work/reload/backends"
out=$(WORK="$work" REPO="$repo" fish --no-config "$work/reload.fish" 2>&1)
grep -qx 'LATE-RAN' <<<"$out" || fail "new fish backend not sourced on reload: $out"

printf 'ok\n'
