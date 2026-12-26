#!/usr/bin/env bash
# Whitelist loader: plain lines split into paths and terms; comments and blank
# lines are ignored.
set -euo pipefail

dir=$(cd "$(dirname "$0")" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cat >"$work/list" <<'CFG'
# comment

~/Projects/scratch/*
/mnt/data/tmp/*
./relative/path
linux-cachyos
ACPI BIOS Error (bug)
CFG

: >"$work/empty"

out=$(SYSDR_WHITELIST="$work/list" fish --no-config "$dir/load.fish")
[ "$out" = "3 2" ] || {
  printf 'list: expected "3 2", got "%s"\n' "$out" >&2
  exit 1
}

out=$(SYSDR_WHITELIST="$work/empty" fish --no-config "$dir/load.fish")
[ "$out" = "0 0" ] || {
  printf 'empty: expected "0 0", got "%s"\n' "$out" >&2
  exit 1
}

out=$(SYSDR_WHITELIST="$work/missing" fish --no-config "$dir/load.fish")
[ "$out" = "0 0" ] || {
  printf 'missing: expected "0 0", got "%s"\n' "$out" >&2
  exit 1
}

echo ok
