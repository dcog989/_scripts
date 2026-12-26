#!/usr/bin/env bash
# Behaviour test for opencode-maintenance.sh against a throwaway database:
# rows for a dead project directory go, rows for a live one stay, a project
# with live sessions survives a dead worktree, and a missing root prunes
# nothing. Never touches the user's database.
set -euo pipefail

script=$(cd "$(dirname "$0")/../backends" && pwd)/opencode-maintenance.sh
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# The script must believe OpenCode is stopped, or it skips every DB write.
mkdir -p "$work/bin"
printf '#!/bin/sh\nexit 1\n' >"$work/bin/pgrep"
chmod +x "$work/bin/pgrep"

new_db() { # <db path>
  sqlite3 "$1" <<'SQL'
PRAGMA foreign_keys = ON;
CREATE TABLE project (id TEXT PRIMARY KEY, worktree TEXT);
CREATE TABLE project_directory (project_id TEXT, directory TEXT, type TEXT);
CREATE TABLE worktree (project_id TEXT, directory TEXT);
CREATE TABLE session (id TEXT PRIMARY KEY, project_id TEXT, directory TEXT, time_updated INTEGER);
CREATE TABLE session_v2 (
    id TEXT PRIMARY KEY, project_id TEXT, directory TEXT, time_updated INTEGER,
    FOREIGN KEY (project_id) REFERENCES project (id) ON DELETE CASCADE
);
CREATE TABLE session_message (
    id TEXT PRIMARY KEY, session_id TEXT,
    FOREIGN KEY (session_id) REFERENCES session_v2 (id) ON DELETE CASCADE
);
CREATE TABLE automation (id TEXT PRIMARY KEY, session_id TEXT, directory TEXT);
SQL
}

run_maintenance() { # <oc dir> <state dir> <roots> <log>
  if ! ROOTS="$3" OC_DIR="$1" OC_STATE="$2" SNAP_DIR="$2/snap" \
    BACKUP=0 DEAD_GRACE_DAYS=0 SESSION_MAX_AGE_DAYS=0 DO_VACUUM=0 LOG_MAX_MB=0 \
    PATH="$work/bin:$PATH" \
    bash "$script" >"$4" 2>&1; then
    printf 'FAIL: opencode-maintenance.sh exited non-zero\n' >&2
    cat "$4" >&2
    exit 1
  fi
}

check() { # <db> <sql> <expected> <what>
  local got
  got=$(sqlite3 "$1" "$2")
  if [ "$got" != "$3" ]; then
    printf 'FAIL: %s: expected %s, got %s\n' "$4" "$3" "$got" >&2
    exit 1
  fi
}

# --- dead paths lose their rows, live paths keep theirs ----------------------
oc="$work/oc"
state="$work/state"
db="$oc/opencode.db"
mkdir -p "$oc" "$state" "$work/roots/live"
new_db "$db"
sqlite3 "$db" <<SQL
INSERT INTO project (id, worktree) VALUES
  ('p-live', '$work/roots/live'),
  ('p-dead', '$work/roots/gone'),
  ('p-keep', '$work/roots/oldhome');
INSERT INTO project_directory (project_id, directory, type) VALUES
  ('p-live', '$work/roots/live', 'root'),
  ('p-dead', '$work/roots/gone', 'root');
INSERT INTO worktree (project_id, directory) VALUES
  ('p-live', '$work/roots/live'),
  ('p-dead', '$work/roots/gone');
INSERT INTO session_v2 (id, project_id, directory, time_updated) VALUES
  ('s-live', 'p-live', '$work/roots/live', 0),
  ('s-dead', 'p-dead', '$work/roots/gone', 0),
  ('s-keep', 'p-keep', '$work/roots/live', 0);
-- legacy mirror: the legacy step drops this row, never the session_v2 one
INSERT INTO session (id, project_id, directory, time_updated) VALUES
  ('s-live', 'p-live', '$work/roots/live', 0);
INSERT INTO session_message (id, session_id) VALUES
  ('m-live', 's-live'), ('m-dead', 's-dead'), ('m-keep', 's-keep');
INSERT INTO automation (id, session_id, directory) VALUES
  ('a-live', 's-live', '$work/roots/live'),
  ('a-dead', 's-dead', '$work/roots/gone');
SQL

run_maintenance "$oc" "$state" "$work/roots" "$work/run1.log"

check "$db" "SELECT count(*) FROM session_v2 WHERE id = 's-live'" 1 "live session kept"
check "$db" "SELECT count(*) FROM session_v2 WHERE id = 's-dead'" 0 "dead session pruned"
check "$db" "SELECT count(*) FROM session_message WHERE id = 'm-live'" 1 "live message kept"
check "$db" "SELECT count(*) FROM session_message WHERE id = 'm-dead'" 0 "dead message cascaded"
check "$db" "SELECT count(*) FROM automation WHERE id = 'a-live'" 1 "live automation kept"
check "$db" "SELECT count(*) FROM automation WHERE id = 'a-dead'" 0 "dead automation swept"
check "$db" "SELECT count(*) FROM session WHERE id = 's-live'" 0 "legacy mirror dropped"
check "$db" "SELECT count(*) FROM project WHERE id = 'p-dead'" 0 "dead project dropped"
check "$db" "SELECT count(*) FROM project WHERE id = 'p-keep'" 1 "project with live sessions kept"
check "$db" "SELECT count(*) FROM session_v2 WHERE id = 's-keep'" 1 "session outside the dead worktree kept"

# --- a missing root means "not mounted", not "deleted" ----------------------
oc2="$work/oc2"
state2="$work/state2"
db2="$oc2/opencode.db"
mkdir -p "$oc2" "$state2"
new_db "$db2"
sqlite3 "$db2" <<SQL
INSERT INTO project (id, worktree) VALUES ('p-off', '$work/offline/proj');
INSERT INTO session_v2 (id, project_id, directory, time_updated) VALUES
  ('s-off', 'p-off', '$work/offline/proj', 0);
SQL
run_maintenance "$oc2" "$state2" "$work/offline" "$work/run2.log"
check "$db2" "SELECT count(*) FROM session_v2 WHERE id = 's-off'" 1 "session under a missing root kept"

# the root is back, the project directory is not: now the path really is gone
mkdir -p "$work/offline"
run_maintenance "$oc2" "$state2" "$work/offline" "$work/run3.log"
check "$db2" "SELECT count(*) FROM session_v2 WHERE id = 's-off'" 0 "session pruned once the root is back"

# --- dry run exits 1 when cleanup is pending, without changing state --------
oc3="$work/oc3"
state3="$work/state3"
db3="$oc3/opencode.db"
mkdir -p "$oc3" "$state3"
new_db "$db3"
sqlite3 "$db3" <<SQL
INSERT INTO project (id, worktree) VALUES ('p-gone', '$work/roots/live/gone');
INSERT INTO session_v2 (id, project_id, directory, time_updated) VALUES
  ('s-gone', 'p-gone', '$work/roots/live/gone', 0);
SQL
set +e
ROOTS="$work/roots" OC_DIR="$oc3" OC_STATE="$state3" SNAP_DIR="$state3/snap" \
  BACKUP=0 DEAD_GRACE_DAYS=0 SESSION_MAX_AGE_DAYS=0 DO_VACUUM=0 LOG_MAX_MB=0 \
  DRY_RUN=1 PATH="$work/bin:$PATH" \
  bash "$script" >"$work/run4.log" 2>&1
rc=$?
set -e
if [ "$rc" -ne 1 ]; then
  printf 'FAIL: dry run with pending cleanup exited %s, expected 1\n' "$rc" >&2
  cat "$work/run4.log" >&2
  exit 1
fi
check "$db3" "SELECT count(*) FROM session_v2 WHERE id = 's-gone'" 1 "dry run leaves rows untouched"
[ ! -e "$state3/maintenance/dead_paths.tsv" ] || {
  printf 'FAIL: dry run wrote the dead-path state file\n' >&2
  exit 1
}

# --- dry run exits 0 when there is nothing to do -----------------------------
oc4="$work/oc4"
state4="$work/state4"
db4="$oc4/opencode.db"
mkdir -p "$oc4" "$state4"
new_db "$db4"
now_ms=$(($(date +%s) * 1000))
sqlite3 "$db4" <<SQL
INSERT INTO project (id, worktree) VALUES ('p-live', '$work/roots/live');
INSERT INTO session_v2 (id, project_id, directory, time_updated) VALUES
  ('s-live', 'p-live', '$work/roots/live', $now_ms);
SQL
if ! ROOTS="$work/roots" OC_DIR="$oc4" OC_STATE="$state4" SNAP_DIR="$state4/snap" \
  BACKUP=0 DEAD_GRACE_DAYS=0 SESSION_MAX_AGE_DAYS=0 DO_VACUUM=0 LOG_MAX_MB=0 \
  DRY_RUN=1 PATH="$work/bin:$PATH" \
  bash "$script" >"$work/run5.log" 2>&1; then
  printf 'FAIL: clean dry run exited non-zero\n' >&2
  cat "$work/run5.log" >&2
  exit 1
fi

printf 'ok: opencode-maintenance behaviour\n'
