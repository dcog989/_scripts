#!/usr/bin/env bash
# sysdr: opencode | clean | DB rows, snapshots, log rotation, VACUUM
# opencode-maintenance.sh - periodic maintenance for OpenCode
#
# `DRY_RUN=1 bash ~/Projects/_scripts/src/sysdr/backends/opencode-maintenance.sh`
# `bash ~/Projects/_scripts/src/sysdr/backends/opencode-maintenance.sh`
#
#  1. Prune OpenCode SQLite rows whose project directory no longer exists
#     (prevents "Failed to send prompt / Unable to retrieve session").
#     A path must be missing for DEAD_GRACE_DAYS before it is pruned.
#  2. Drop the frozen legacy session rows that OpenCode migrated to session_v2
#     (only rows whose id also exists in session_v2, so no history is lost).
#  3. Back up the DB (gzipped) to ~/Downloads before anything is written.
#  4. Optionally prune sessions with no activity for SESSION_MAX_AGE_DAYS.
#  5. Sweep rows no cascading FK covers: legacy message/part, todo, job,
#     automation and content-addressed blobs left behind by the deletes above.
#  6. Delete snapshot/<project-id>/ git dirs for projects no longer in the DB.
#  7. Rotate/truncate opencode.log and this script's own maintenance.log when
#     they grow past LOG_MAX_MB.
#  8. VACUUM the DB.
#
# Run from a terminal it asks four questions up front (backup, dead-path grace,
# session age, VACUUM) and Enter accepts the default. With no tty - cron or
# systemd --user - it runs unattended: VACUUM on, backup on, no age prune unless
# SESSION_MAX_AGE_DAYS is set. Every variable below still overrides its prompt,
# so a timer can pin any choice.
#
# Safe from cron / systemd --user. DB writes are skipped while OpenCode is
# running; snapshot and log cleanup still run.
#
# Overrides (env):
#   BACKUP=1            back up the DB first (default; also unattended)
#   BACKUP_DIR=$HOME/Downloads   where backups go
#   BACKUP_KEEP=3       gzipped backups to keep, oldest removed
#   DEAD_GRACE_DAYS=7   days a path must stay missing before pruning
#   SESSION_MAX_AGE_DAYS=0  inactive days before a session is eligible (0 = off)
#   ASSUME_YES=0        set 1 to delete ripe sessions without confirming
#   LOG_MAX_MB=50       rotate the log above this size (0 disables)
#   LOG_KEEP=3          number of .gz archives to keep
#   DO_VACUUM=1         VACUUM the DB each run (0 = skip; needs OpenCode closed)
#   ROOTS=...           space-separated whitelist of path roots; dead-path and
#                       age pruning both ignore sessions outside it
#   EXCLUDES=...        space-separated paths never pruned, even inside ROOTS
#   SNAP_DIR=...        snapshot store (default $OC_DIR/snapshot)
#   DRY_RUN=1           report only, never prompts; exits 1 when cleanup is pending
set -euo pipefail
umask 077 # the DB is 0600; keep the backup and state files private too

OC_DIR="${OC_DIR:-$HOME/.local/share/opencode}"
DB="${OC_DB:-$OC_DIR/opencode.db}"
LOG="${OC_LOG:-$OC_DIR/log/opencode.log}"
SNAP_DIR="${SNAP_DIR:-$OC_DIR/snapshot}"
STATE_DIR="${OC_STATE:-$HOME/.local/state/opencode}/maintenance"
STATE_FILE="$STATE_DIR/dead_paths.tsv"
MAINT_LOG="$STATE_DIR/maintenance.log"

# Prompt-backed settings start empty so the choices block can tell "unset" from
# "chosen"; the rest have fixed defaults.
DEAD_GRACE_DAYS="${DEAD_GRACE_DAYS:-}"
SESSION_MAX_AGE_DAYS="${SESSION_MAX_AGE_DAYS:-}"
DO_VACUUM="${DO_VACUUM:-}"
BACKUP="${BACKUP:-}"
ASSUME_YES="${ASSUME_YES:-0}"
LOG_MAX_MB="${LOG_MAX_MB:-50}"
LOG_KEEP="${LOG_KEEP:-3}"
BACKUP_DIR="${BACKUP_DIR:-$HOME/Downloads}"
BACKUP_KEEP="${BACKUP_KEEP:-3}"
DRY_RUN="${DRY_RUN:-0}"
read -ra ROOTS <<<"${ROOTS:-$HOME/Projects}"
read -ra EXCLUDES <<<"${EXCLUDES:-}"

mkdir -p "$STATE_DIR"

# shift archives, gzip the current file, truncate in place (copytruncate keeps
# an app's open fd valid, so this is safe while something is writing to it)
rotate_log() {
  local f="$1" keep="$2" i
  i=$keep
  while [ "$i" -gt 1 ]; do
    [ -f "$f.$((i - 1)).gz" ] && mv -f "$f.$((i - 1)).gz" "$f.$i.gz"
    i=$((i - 1))
  done
  cp -a "$f" "$f.1" && gzip -f "$f.1"
  : >"$f"
}

# Colour is for a real terminal only: once tee owns stdout it is a pipe, and a
# cron/systemd run must not carry escape codes. The terminal copy keeps them;
# the transcript on disk is stripped as it is written, so it stays greppable.
if [ -t 1 ] && [ -z "${NO_COLOR:-}" ]; then
  C_OFF=$'\033[0m' C_DIM=$'\033[90m' C_OK=$'\033[32m'
  C_WARN=$'\033[33m' C_ERR=$'\033[1;31m' C_DRY=$'\033[36m'
else
  C_OFF='' C_DIM='' C_OK='' C_WARN='' C_ERR='' C_DRY=''
fi

exec > >(tee >(sed -u 's/\x1b\[[0-9;]*m//g' >>"$MAINT_LOG")) 2>&1
# process substitution is not waited for: close the pipe so tee flushes the last
# lines into the transcript before the script (or a systemd scope) goes away
trap 'exec 1>&- 2>&-; wait' EXIT

# one line per event: dim timestamp, then the message in its severity colour
_emit() { printf '%s%s%s %s%s\n' "$C_DIM" "$(date '+%Y-%m-%dT%H:%M:%S%z')" "$C_OFF" "$*" "$C_OFF"; }
log() { _emit "$*"; }         # neutral: choices, counts, notes
ok() { _emit "$C_OK$*"; }     # something was done
warn() { _emit "$C_WARN$*"; } # skipped or degraded
err() { _emit "$C_ERR$*"; }   # failed
dry() { _emit "$C_DRY$*"; }   # dry-run plan: would have done this

# This transcript only grows a line or two per run, but it is still unbounded;
# cap it with the same thresholds as opencode's own log.
findings=0
maint_mb=0
if [ "$LOG_MAX_MB" -gt 0 ] && [ -f "$MAINT_LOG" ]; then
  maint_mb=$(($(stat -c %s "$MAINT_LOG") / 1048576))
fi
if [ "$maint_mb" -gt 0 ] && [ "$maint_mb" -ge "$LOG_MAX_MB" ]; then
  if [ "$DRY_RUN" = "1" ]; then
    dry "DRY RUN - would rotate maintenance log (${maint_mb}MB >= ${LOG_MAX_MB}MB)"
    findings=1
  else
    rotate_log "$MAINT_LOG" "$LOG_KEEP"
    ok "rotated maintenance log (${maint_mb}MB) -> $(basename "$MAINT_LOG").1.gz"
  fi
fi

# human-readable bytes; dir_bytes sizes a tree, db page stats come from python
hr() { awk -v b="${1:-0}" 'BEGIN{split("B KiB MiB GiB TiB",u," ");i=1;while(b>=1024&&i<5){b/=1024;i++}printf (i==1?"%d %s":"%.1f %s"),b,u[i]}'; }
dir_bytes() { du -sb -- "$1" 2>/dev/null | cut -f1; }

ask_num() { # ask_num VAR label default
  local v
  while :; do
    printf '%s [%s] ' "$2" "$3"
    read -r v || v=""
    v="${v:-$3}"
    case "$v" in *[!0-9]*) printf '  whole number, please\n' ;; *) break ;; esac
  done
  printf -v "$1" '%s' "$v"
}

ask_yn() { # ask_yn VAR label default(y/n)
  local v="" d="${3:-y}" hint
  case "$d" in y | Y | yes | YES) hint="Y/n" ;; *) hint="y/N" ;; esac
  printf '%s [%s] ' "$2" "$hint"
  read -r v || v=""
  case "${v:-$d}" in y | Y | yes | YES) printf -v "$1" 1 ;; *) printf -v "$1" 0 ;; esac
}

backup_db() {
  local tmp="$TMPD/backup.db" dest old
  dest="$BACKUP_DIR/opencode-db-$(date +%Y%m%d-%H%M%S).db.gz"
  if ! sqlite3 "$DB" ".backup '$tmp'"; then
    err "backup failed - aborting before any write"
    exit 1
  fi
  if ! gzip -c "$tmp" >"$dest"; then
    rm -f "$dest"
    err "backup failed - no space in $BACKUP_DIR? aborting before any write"
    exit 1
  fi
  ok "backup: $dest ($(hr "$(stat -c %s "$dest")"))"
  # shellcheck disable=SC2012 # backup names are generated by this script; no spaces
  while IFS= read -r old; do
    rm -f -- "$old"
    log "backup: removed old $(basename "$old")"
  done < <(ls -1t "$BACKUP_DIR"/opencode-db-*.db.gz 2>/dev/null | tail -n +$((BACKUP_KEEP + 1)))
}

db_size_before=0 db_size_after=0
db_reclaim=0 snap_bytes=0 log_bytes=0

# single instance
exec 9>"$STATE_DIR/.lock"
flock -n 9 || {
  warn "another run in progress"
  exit 0
}

# scratch space for the pre-write DB copy and the prune lists; cleared on exit,
# including Ctrl-C, but deliberately not /tmp - that is tmpfs here and the copy
# is DB-sized.
TMPD=$(mktemp -d -p "$STATE_DIR" maint.XXXXXX)
trap 'rm -rf "$TMPD"; exec 1>&- 2>&-; wait' EXIT

# argv[0] is the command as typed, so a TUI started as `opencode` (or
# `opencode --standalone`, which runs its own server) never appears as a path.
# Match the bare name and any path form, plus both desktop bundle names.
oc_running() {
  pgrep -f '(^|/)(opencode|opencode-cli)( |$)|opencode-desktop|ai\.opencode\.desktop' >/dev/null
}

is_excluded() {
  local p="$1" e
  for e in "${EXCLUDES[@]}"; do
    [ -n "$e" ] || continue
    case "$p" in "$e" | "$e"/*) return 0 ;; esac
  done
  return 1
}

# A root that is not mounted says nothing about whether its paths still exist,
# so its paths never count as dead.
under_roots() {
  local p="$1" r
  for r in "${ROOTS[@]}"; do
    [ -d "$r" ] || continue
    case "$p" in
    "$r" | "$r"/*)
      is_excluded "$p" && return 1
      return 0
      ;;
    esac
  done
  return 1
}

# table_exists <name> - false when the table is absent (schema changes between
# OpenCode versions)
table_exists() {
  [ "$(sqlite3 "$DB" "SELECT count(*) FROM pragma_table_info('$1');")" -gt 0 ]
}

# column_exists <table> <column> - false when either is absent
column_exists() {
  [ "$(sqlite3 "$DB" "SELECT count(*) FROM pragma_table_info('$1') WHERE name='$2';")" -gt 0 ]
}

# ------------------------------------------------------------------- choices
if [ -t 0 ] && [ "$DRY_RUN" != "1" ]; then
  if oc_running; then warn "warning: OpenCode is running - DB backup, prune and VACUUM will be skipped"; fi
  [ -n "$BACKUP" ] || ask_yn BACKUP "Back up the DB to $BACKUP_DIR (keep $BACKUP_KEEP)" y
  [ -n "$DEAD_GRACE_DAYS" ] || ask_num DEAD_GRACE_DAYS "Days a missing project path must stay gone before pruning" 7
  [ -n "$SESSION_MAX_AGE_DAYS" ] || ask_num SESSION_MAX_AGE_DAYS "Prune sessions inactive longer than (days, 0 = never)" 60
  [ -n "$DO_VACUUM" ] || ask_yn DO_VACUUM "VACUUM the DB at the end" y
fi
# Unattended defaults; a dry run mirrors the interactive ones so it still shows
# the full plan.
if [ "$DRY_RUN" = "1" ]; then
  BACKUP="${BACKUP:-1}"
  SESSION_MAX_AGE_DAYS="${SESSION_MAX_AGE_DAYS:-60}"
else
  BACKUP="${BACKUP:-1}"
  SESSION_MAX_AGE_DAYS="${SESSION_MAX_AGE_DAYS:-0}"
fi
DEAD_GRACE_DAYS="${DEAD_GRACE_DAYS:-7}"
DO_VACUUM="${DO_VACUUM:-1}"
log "choices: backup=$BACKUP grace=${DEAD_GRACE_DAYS}d age-prune=${SESSION_MAX_AGE_DAYS}d vacuum=$DO_VACUUM"

# ------------------------------------------------------------------ log rotation
if [ "$LOG_MAX_MB" -gt 0 ] && [ -f "$LOG" ]; then
  size_mb=$(($(stat -c %s "$LOG") / 1048576))
  if [ "$size_mb" -ge "$LOG_MAX_MB" ]; then
    if [ "$DRY_RUN" = "1" ]; then
      dry "DRY RUN - would rotate log (${size_mb}MB >= ${LOG_MAX_MB}MB)"
      findings=1
    else
      log_bytes=$((size_mb * 1048576))
      rotate_log "$LOG" "$LOG_KEEP"
      ok "rotated log (${size_mb}MB) -> $(basename "$LOG").1.gz"
    fi
  else
    log "log ${size_mb}MB < ${LOG_MAX_MB}MB"
  fi
fi

# ------------------------------------------------------------------ db prune
[ -f "$DB" ] || {
  warn "no db at $DB"
  exit 0
}
db_size_before=$(stat -c %s "$DB")
skip_db=0
if oc_running; then
  warn "OpenCode running - skipping DB prune"
  skip_db=1
fi

# ---------------------------------------------------------------- db backup
if [ "$BACKUP" = "1" ]; then
  if [ "$skip_db" = 1 ]; then
    warn "backup skipped - OpenCode running"
  elif [ "$DRY_RUN" = "1" ]; then
    dry "DRY RUN - would back up $DB to $BACKUP_DIR"
  else
    mkdir -p "$BACKUP_DIR"
    backup_db
  fi
fi

tmp="$TMPD/dead_paths"
ripe="$TMPD/ripe"
newstate="$TMPD/newstate"

for r in "${ROOTS[@]}"; do
  [ -d "$r" ] || warn "root missing, its paths are not treated as dead: $r"
done

for pair in "session directory" "session_v2 directory" "project worktree" "project_directory directory" "worktree directory" "automation directory"; do
  read -r table column <<<"$pair"
  # columns come and go between OpenCode versions; skip a pair that no longer exists
  grep -qx 1 < <(sqlite3 "$DB" "SELECT 1 FROM pragma_table_info('$table') WHERE name='$column';") || continue
  sqlite3 "$DB" "SELECT DISTINCT $column FROM $table WHERE $column IS NOT NULL AND $column<>'';" |
    while IFS= read -r d; do
      [ -n "$d" ] || continue
      under_roots "$d" || continue
      [ -e "$d" ] || printf '%s\n' "$d"
    done
done | sort -u >"$tmp"

now=$(date +%s)
: >"$newstate"
if [ -f "$STATE_FILE" ]; then
  while IFS=$'\t' read -r p first; do
    [ -n "$p" ] || continue
    grep -qxF "$p" "$tmp" && printf '%s\t%s\n' "$p" "$first" >>"$newstate"
  done <"$STATE_FILE"
fi
while IFS= read -r p; do
  [ -n "$p" ] || continue
  grep -qF "$(printf '%s\t' "$p")" "$newstate" || printf '%s\t%s\n' "$p" "$now" >>"$newstate"
done <"$tmp"
if [ "$DRY_RUN" = "1" ]; then
  dry "DRY RUN - would record $(wc -l <"$newstate") dead paths"
  # A dry run never writes the state file, so a fresh state has nothing ripe;
  # list the candidates so the preview still shows what is being tracked.
  if [ -s "$tmp" ]; then
    dry "DRY RUN - missing paths under ROOTS (grace ${DEAD_GRACE_DAYS}d before any is pruned):"
    sed 's/^/  /' "$tmp"
    findings=1
  fi
else
  mv "$newstate" "$STATE_FILE"
fi

cutoff=$((now - DEAD_GRACE_DAYS * 86400))
if [ -f "$STATE_FILE" ]; then
  awk -F'\t' -v c="$cutoff" '$2 <= c {print $1}' "$STATE_FILE" | sort -u >"$ripe"
else
  : >"$ripe"
fi
log "dead candidates: $(wc -l <"$tmp"), ripe: $(wc -l <"$ripe") (grace ${DEAD_GRACE_DAYS}d)"
if [ "$DRY_RUN" = "1" ] && [ -s "$ripe" ]; then
  findings=1
fi

# the dry-run branch only prints, so it may run while OpenCode is open
if [ -s "$ripe" ] && { [ "$DRY_RUN" = 1 ] || [ "$skip_db" = 0 ]; }; then
  if [ "$DRY_RUN" = "1" ]; then
    dry "DRY RUN - would prune paths:"
    sed 's/^/  /' "$ripe"
  else
    sqlite3 "$DB" "PRAGMA wal_checkpoint(TRUNCATE);" >/dev/null
    out=$(
      python3 - "$DB" "$ripe" <<'PY'
import sqlite3, sys
db, listfile = sys.argv[1], sys.argv[2]
paths = [l.rstrip("\n") for l in open(listfile) if l.strip()]
if not paths:
    print("nothing ripe"); sys.exit(0)
q = ",".join("?" * len(paths))
con = sqlite3.connect(db)
con.execute("PRAGMA foreign_keys=ON")
con.execute("BEGIN")
have = {r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type='table'")}
def cols(t): return {r[1] for r in con.execute(f"PRAGMA table_info('{t}')")}
def has(t, *names):
    return t in have and all(n in cols(t) for n in names)
def count(t): return con.execute(f"SELECT count(*) FROM {t}").fetchone()[0]
counted = [t for t in ("session_v2", "session_message", "message", "part") if t in have]
before = {t: count(t) for t in counted}
def run(s): return con.execute(s, paths).rowcount
deleted = {}
for t in ("session", "session_v2", "project_directory", "worktree"):
    if has(t, "directory"):
        deleted[t] = run(f"DELETE FROM {t} WHERE directory IN ({q})")
sessions = [t for t in ("session", "session_v2") if has(t, "project_id")]
if has("project", "worktree", "id") and sessions:
    keep = " UNION ".join(f"SELECT DISTINCT project_id FROM {t}" for t in sessions)
    deleted["project"] = run(f"DELETE FROM project WHERE worktree IN ({q}) AND id NOT IN ({keep})")
after = {t: count(t) for t in counted}
con.commit()
ps = con.execute("PRAGMA page_size").fetchone()[0]
reclaim = con.execute("PRAGMA freelist_count").fetchone()[0] * ps
con.execute("PRAGMA optimize")
print("deleted " + " ".join(f"{t}={n}" for t, n in deleted.items()))
print("cascaded " + " ".join(f"{t}={before[t]-after[t]}" for t in counted))
print(f"reclaim={reclaim}")
con.close()
PY
    )
    rc=$(printf '%s\n' "$out" | sed -n 's/^reclaim=//p')
    # each reading is the running freelist total, so it replaces the previous one
    db_reclaim=${rc:-$db_reclaim}
    ok "$(printf '%s\n' "$out" | grep -v '^reclaim=' | paste -sd'; ' -)"
    awk -F'\t' -v r="$ripe" '
      NR==FNR { dead[$1]=1; next }
      !($1 in dead)' "$ripe" "$STATE_FILE" >"$STATE_FILE.new" && mv "$STATE_FILE.new" "$STATE_FILE"
    ok "db prune complete"
  fi
fi

# --------------------------------------------------------------- legacy tables
# OpenCode migrated session/message/part to session_v2/session_message; the old
# tables are frozen mirrors. Only rows also in session_v2 are dropped, so no
# history is lost. message/part carry no foreign key in either schema, so their
# rows for those sessions are deleted explicitly in the same step.
if [ "$skip_db" = 0 ]; then
  if ! table_exists session || ! table_exists session_v2; then
    log "legacy session tables absent - nothing to drop"
  else
    n_mirror=$(sqlite3 "$DB" "SELECT count(*) FROM session WHERE id IN (SELECT id FROM session_v2);")
    if [ "$n_mirror" -gt 0 ]; then
      if [ "$DRY_RUN" = "1" ]; then
        dry "DRY RUN - would drop $n_mirror legacy session rows mirrored in session_v2"
        findings=1
      else
        # message/part are V1 tables with no FK, so their rows are dropped by
        # explicit statement (before the session row, which the subqueries read).
        legacy_sql="DELETE FROM session WHERE id IN (SELECT id FROM session_v2)"
        if table_exists part; then
          legacy_sql="DELETE FROM part WHERE session_id IN (SELECT id FROM session WHERE id IN (SELECT id FROM session_v2)); $legacy_sql"
        fi
        if table_exists message; then
          legacy_sql="DELETE FROM message WHERE session_id IN (SELECT id FROM session WHERE id IN (SELECT id FROM session_v2)); $legacy_sql"
        fi
        sqlite3 "$DB" "PRAGMA foreign_keys=ON; $legacy_sql;"
        ps=$(sqlite3 "$DB" "PRAGMA page_size;")
        db_reclaim=$(($(sqlite3 "$DB" "PRAGMA freelist_count;") * ps))
        ok "legacy prune: dropped $n_mirror mirrored session rows; $(sqlite3 "$DB" "SELECT count(*) FROM session;") legacy sessions left"
      fi
    else
      log "no legacy session rows to drop"
    fi
  fi
fi

# ------------------------------------------------------------- age-based prune
# Sessions are pruned by last activity (time_updated, epoch ms). Deleting a
# session row cascades to messages, parts, todos, etc. (requires foreign_keys).
# Only sessions whose directory is under ROOTS are eligible, matching the
# allowlist used for dead-path pruning.
age_prune() { # age_prune <count|delete> <cutoff_ms>
  python3 - "$DB" "$1" "$2" "${ROOTS[@]}" -- "${EXCLUDES[@]}" <<'PY'
import sqlite3, sys

db, mode, cutoff = sys.argv[1], sys.argv[2], int(sys.argv[3])
args = sys.argv[4:]
sep = args.index("--") if "--" in args else len(args)
roots = [r for r in args[:sep] if r]
excludes = [e for e in args[sep + 1 :] if e]

con = sqlite3.connect(db)
have = {r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type='table'")}
def cols(t): return {r[1] for r in con.execute(f"PRAGMA table_info('{t}')")}
def has(t, *names):
    return t in have and all(n in cols(t) for n in names)

if not has("session_v2", "time_updated", "directory"):
    if mode == "count":
        print(0)
    sys.exit(0)

where = ["time_updated <= ?"]
params = [cutoff]
if roots:
    where.append("(" + " OR ".join("directory = ? OR directory LIKE ?" for _ in roots) + ")")
    for r in roots:
        params.extend((r, r.rstrip("/") + "/%"))
if excludes:
    where.append("NOT (" + " OR ".join("directory = ? OR directory LIKE ?" for _ in excludes) + ")")
    for e in excludes:
        params.extend((e, e.rstrip("/") + "/%"))
where_sql = " AND ".join(where)

if mode == "count":
    print(con.execute(f"SELECT count(*) FROM session_v2 WHERE {where_sql}", params).fetchone()[0])
    sys.exit(0)

con.execute("PRAGMA foreign_keys=ON")
con.execute("BEGIN")
counted = [t for t in ("session_v2", "session", "session_message", "message", "part") if t in have]
def count(t): return con.execute(f"SELECT count(*) FROM {t}").fetchone()[0]
before = {t: count(t) for t in counted}
deleted = {}
for t in ("session_v2", "session"):
    if has(t, "time_updated", "directory"):
        deleted[t] = con.execute(f"DELETE FROM {t} WHERE {where_sql}", params).rowcount
con.commit()
after = {t: count(t) for t in counted}
ps = con.execute("PRAGMA page_size").fetchone()[0]
reclaim = con.execute("PRAGMA freelist_count").fetchone()[0] * ps
con.execute("PRAGMA optimize")
print("deleted " + ", ".join(f"{t}={n}" for t, n in deleted.items()))
print(f"reclaim={reclaim}")
con.close()
PY
}

if [ "$skip_db" = 0 ] && [ "${SESSION_MAX_AGE_DAYS:-0}" -gt 0 ] 2>/dev/null && column_exists session_v2 time_updated && column_exists session_v2 directory; then
  age_days="$SESSION_MAX_AGE_DAYS"
  now=$(date +%s)
  cutoff_ms=$(((now - age_days * 86400) * 1000))
  n_old=$(age_prune count "$cutoff_ms")
  log "sessions inactive >${age_days}d under ROOTS: $n_old"
  if [ "$n_old" -gt 0 ]; then
    if [ "$DRY_RUN" = "1" ]; then
      dry "DRY RUN - would prune $n_old sessions older than ${age_days}d"
      findings=1
    else
      proceed=1
      if [ "$ASSUME_YES" != "1" ]; then
        if [ -t 0 ]; then
          printf 'Delete %s sessions unused for at least %s days? [y/N] ' "$n_old" "$age_days"
          read -r reply || reply=""
          case "$reply" in y | Y | yes | YES) ;; *) proceed=0 ;; esac
        else
          warn "no tty and ASSUME_YES != 1 - skipping age prune"
          proceed=0
        fi
      fi
      if [ "$proceed" = 1 ]; then
        out=$(age_prune delete "$cutoff_ms")
        rc=$(printf '%s\n' "$out" | sed -n 's/^reclaim=//p')
        db_reclaim=${rc:-$db_reclaim}
        ok "pruned sessions older than ${age_days}d: $(printf '%s\n' "$out" | grep -v '^reclaim=' | paste -sd'; ' -)"
      fi
    fi
  fi
fi

# --------------------------------------------------------------- orphan sweep
# Rows no cascading FK covers: `todo` still points at the legacy session table,
# `job` and `automation` have no FK at all, `blob` is only cascaded *to*
# (deleting a blob_ref does not delete its blob), and legacy message/part have
# no FKs either. One sweep after every delete path keeps all of them from
# accumulating.
# instruction_blob is left alone: nothing references it by column, so the only
# way to tell a live row from a dead one is the JSON inside instruction_entry.
if [ "$skip_db" = 0 ]; then
  sweep=$(
    python3 - "$DB" "$DRY_RUN" <<'PY'
import sqlite3, sys

db, dry = sys.argv[1], sys.argv[2] == "1"
con = sqlite3.connect(db)
tables = {r[0] for r in con.execute("SELECT name FROM sqlite_master WHERE type='table'")}
def cols(t): return {r[1] for r in con.execute(f"PRAGMA table_info('{t}')")}
def has(t, *names): return t in tables and all(n in cols(t) for n in names)

live = " UNION ".join(f"SELECT id FROM {t}" for t in ("session", "session_v2") if t in tables)
targets = []
if live:
    targets += [(t, f"session_id NOT IN ({live})")
                for t in ("todo", "job", "automation", "message", "part") if has(t, "session_id")]
if has("blob", "hash") and has("blob_ref", "hash"):
    targets.append(("blob", "hash NOT IN (SELECT hash FROM blob_ref)"))

found = {}
for t, where in targets:
    n = con.execute(f"SELECT count(*) FROM {t} WHERE {where}").fetchone()[0]
    if n:
        found[t] = n
if dry or not found:
    print(" ".join(f"{t}={n}" for t, n in found.items()) or "none")
    sys.exit(0)
con.execute("PRAGMA foreign_keys=ON")
con.execute("BEGIN")
for t, where in targets:
    con.execute(f"DELETE FROM {t} WHERE {where}")
con.commit()
con.execute("PRAGMA optimize")
print(" ".join(f"{t}={n}" for t, n in found.items()))
con.close()
PY
  )
  if [ "$DRY_RUN" = "1" ]; then
    dry "DRY RUN - would sweep orphan rows: $sweep"
    [ "$sweep" = "none" ] || findings=1
  else
    ok "orphan sweep: $sweep"
  fi
fi

# ------------------------------------------------------------------ vacuum
# On by default. Runs even when nothing was pruned, so freed/reusable pages
# from earlier runs are compacted in one go.
if [ "$DO_VACUUM" = "1" ]; then
  if [ "$skip_db" = 1 ]; then
    warn "VACUUM skipped - OpenCode running (needs an exclusive lock)"
  elif [ "$DRY_RUN" = "1" ]; then
    dry "DRY RUN - would VACUUM $DB"
  elif sqlite3 "$DB" "VACUUM;"; then
    ok "VACUUM complete"
  else
    err "VACUUM failed"
  fi
fi

# WAL pages are not part of the .db file, so fold them back in before measuring.
if [ "$skip_db" = 0 ] && [ "$DRY_RUN" != "1" ]; then
  sqlite3 "$DB" "PRAGMA wal_checkpoint(TRUNCATE);" >/dev/null 2>&1 || true
fi
db_size_after=$(stat -c %s "$DB")

# ------------------------------------------------------------------ snapshots
# snapshot/<project-id>/<snapshot-id>/ are per-project git dirs backing revert.
# A project id is random, never reused, so dirs without a project row are dead.
if [ ! -d "$SNAP_DIR" ]; then
  :
elif ! table_exists project; then
  log "project table absent - snapshot cleanup skipped"
else
  projids="$TMPD/projids"
  orphans="$TMPD/orphans"
  sqlite3 "$DB" "SELECT id FROM project;" | sort -u >"$projids"
  age=()
  [ "$DEAD_GRACE_DAYS" -gt 0 ] && age=(-mtime +"$DEAD_GRACE_DAYS")
  find "$SNAP_DIR" -mindepth 1 -maxdepth 1 -type d "${age[@]}" -printf '%f\n' 2>/dev/null |
    while IFS= read -r name; do
      [ "$name" = "global" ] && continue
      grep -qxF "$name" "$projids" || printf '%s\n' "$SNAP_DIR/$name"
    done >"$orphans"
  if [ -s "$orphans" ]; then
    while IFS= read -r d; do
      s=$(dir_bytes "$d")
      snap_bytes=$((snap_bytes + ${s:-0}))
    done <"$orphans"
    if [ "$DRY_RUN" = "1" ]; then
      dry "DRY RUN - would delete $(wc -l <"$orphans") orphan snapshot dirs ($(hr "$snap_bytes")):"
      sed 's/^/  /' "$orphans"
      findings=1
    else
      while IFS= read -r d; do rm -rf -- "$d"; done <"$orphans"
      ok "deleted $(wc -l <"$orphans") orphan snapshot dirs ($(hr "$snap_bytes"))"
    fi
  else
    log "no orphan snapshot dirs"
  fi
fi

# ------------------------------------------------------------------ summary
db_saved=$((db_size_before - db_size_after))
[ "$db_saved" -lt 0 ] && db_saved=0
# db_reclaim is the pre-VACUUM freelist: reusable, not freed. The file delta is
# the only reclaimed DB space; report the freelist separately.
total_freed=$((db_saved + snap_bytes + log_bytes))
ok "summary: db $(hr "$db_size_before") -> $(hr "$db_size_after") (file saved $(hr "$db_saved"), reusable $(hr "$db_reclaim")); snapshots $(hr "$snap_bytes"); log $(hr "$log_bytes"); total reclaimed $(hr "$total_freed")"

[ "$DRY_RUN" = "1" ] && [ "$findings" = "1" ] && exit 1
exit 0
