#!/usr/bin/env bash
#
# Move Nextcloud from MariaDB to PostgreSQL: the one-time conversion of
# openspec/changes/move-nextcloud-to-postgresql (design.md, "Migration
# Plan"). Rehearsed on yuggoth against a restore of carcosa's backup;
# the timings are in design.md.
#
# Run as root on the host, in a maintenance window, AFTER
# playbooks/cloud.yml has created the empty PostgreSQL database
# (task 2.7) and BEFORE the next run of playbooks/cloud.yml, which then
# replaces gpoddersync's unique indexes (the md5 ones):
#
#   sudo ./convert-to-postgresql.sh            # prompts for the password
#   sudo --preserve-env=NC_PG_PASSWORD ./convert-to-postgresql.sh
#
# The password is that of cloud.postgresql.nextcloud.user. It reaches
# occ and psycopg2 on stdin and through the environment, never as an
# argument, so it does not show in `ps`.
#
# What it does, each step timed:
#   1. refuses unless Nextcloud runs on MariaDB;
#   2. maintenance mode on, notify_push stopped;
#   3. a fresh MariaDB dump and a copy of config.php, for the rollback;
#   4. gpoddersync's episode actions over 500 characters moved aside
#      into a side table and deleted from the source;
#   5. the PostgreSQL database emptied, then
#      `occ db:convert-type --all-apps pgsql ...`, with foreign keys off
#      for Nextcloud's account and core's sequence lookup patched for
#      the length of the run (see there);
#   6. the three gpoddersync columns widened to varchar(1000) in
#      PostgreSQL, the set-aside rows inserted with their ids, the id
#      sequence moved past the highest id, and every table's row count
#      compared between the two databases;
#   7. notify_push started (it reads config.php only at start), and
#      maintenance mode off;
#   8. `occ db:add-missing-indices`, for the indices the converter's
#      schema lacks.
#
# Rollback, while MariaDB is still installed (the source database is
# left as it was apart from step 4):
#   sudo -u www-data php occ maintenance:mode --on
#   mariadb <db> -e 'INSERT INTO oc_gpodder_episode_action
#                    SELECT * FROM nc_pgsql_gpodder_long'
#   install -o www-data -g www-data -m 0640 \
#     /var/backups/nextcloud/config.php.mariadb-<stamp> \
#     /var/www/nextcloud/config/config.php
#   systemctl restart notify_push
#   sudo -u www-data php occ maintenance:mode --off
# Anything written to PostgreSQL after the switch is lost by that.
set -euo pipefail

NC_PATH=${NC_PATH:-/var/www/nextcloud}
DUMP_DIR=${DUMP_DIR:-/var/backups/nextcloud}
PG_HOST=${PG_HOST:-127.0.0.1}
PG_DATABASE=${PG_DATABASE:-nextcloud}
PG_USER=${PG_USER:-nextcloud}
# In MariaDB, beside the source. No app's schema names it, so the
# converter leaves it where it is (it lists it among the tables it
# does not convert), and it stays there for the rollback.
SIDE_TABLE=nc_pgsql_gpodder_long
STAMP=$(date +%Y%m%dT%H%M%S)

occ() {
  (cd "${NC_PATH}" && sudo -u www-data php occ "$@")
}
now() { date +%s.%N; }
t0=$(now)
step_start=${t0}
step() {
  local t
  t=$(now)
  awk -v t="${t}" -v t0="${t0}" -v s="${step_start}" -v m="$*" \
    'BEGIN { printf "[%7.1fs total, %6.1fs step] %s\n", t - t0, t - s, m }'
  step_start=${t}
}

if [[ ${EUID} -ne 0 ]]; then
  echo "run as root" >&2
  exit 1
fi
if [[ -z ${NC_PG_PASSWORD:-} ]]; then
  read -rsp "Password of PostgreSQL account ${PG_USER}: " NC_PG_PASSWORD
  echo
fi
export NC_PG_PASSWORD

# --- 1. preconditions -------------------------------------------------
dbtype=$(occ config:system:get dbtype)
if [[ ${dbtype} != mysql ]]; then
  echo "Nextcloud runs on '${dbtype}', not MariaDB - nothing to convert" >&2
  exit 1
fi
MY_DATABASE=$(occ config:system:get dbname)
PREFIX=$(occ config:system:get dbtableprefix)
GPODDER=${PREFIX}gpodder_episode_action
my() { mariadb --batch --skip-column-names "${MY_DATABASE}" "$@"; }
has_gpodder=$(my -e "SELECT count(*) FROM information_schema.tables
  WHERE table_schema = DATABASE() AND table_name = '${GPODDER}'")
step "preconditions: MariaDB ${MY_DATABASE} -> PostgreSQL ${PG_DATABASE}"

# --- 2. maintenance mode ----------------------------------------------
occ maintenance:mode --on
systemctl stop notify_push
step "maintenance mode on, notify_push stopped"

# --- 3. dump and config copy ------------------------------------------
install -d -m 0700 -o root -g root "${DUMP_DIR}"
(
  umask 077
  mariadb-dump --single-transaction --default-character-set=utf8mb4 \
    "${MY_DATABASE}" | gzip > "${DUMP_DIR}/nextcloud-mariadb-${STAMP}.sql.gz"
  cp "${NC_PATH}/config/config.php" "${DUMP_DIR}/config.php.mariadb-${STAMP}"
)
step "dumped to ${DUMP_DIR}/nextcloud-mariadb-${STAMP}.sql.gz"

# --- 4. set gpoddersync's long rows aside -----------------------------
long='CHAR_LENGTH(podcast) > 500 OR CHAR_LENGTH(episode) > 500
      OR CHAR_LENGTH(guid) > 500'
before=0
aside=0
PGTOOLS=${NC_PATH}/lib/private/DB/PgSqlTools.php
PGTOOLS_ORIG=${DUMP_DIR}/PgSqlTools.php.orig-${STAMP}
pg_super() {
  local sql="$1"
  (cd / && runuser -u postgres -- psql --no-psqlrc --quiet \
    -v ON_ERROR_STOP=1 -d "${PG_DATABASE}" -c "${sql}")
}
# From the first change to MariaDB on, a failure undoes what this
# script did: Nextcloud's own code and its PostgreSQL account settings
# as they were, the set-aside rows back in MariaDB, and maintenance mode
# on (the converter turns it off when it fails). config.php is only
# rewritten by a converter that succeeded; if it says pgsql after a
# failure, the copy taken in step 3 is the rollback.
on_failure() {
  trap - ERR
  set +e
  if [[ -f ${PGTOOLS_ORIG} ]]; then
    cp -p "${PGTOOLS_ORIG}" "${PGTOOLS}"
  fi
  pg_super "ALTER ROLE \"${PG_USER}\" RESET session_replication_role"
  if [[ ${aside} -gt 0 ]]; then
    my -e "INSERT INTO ${GPODDER} SELECT * FROM ${SIDE_TABLE}"
  fi
  occ maintenance:mode --on
  echo "FAILED - MariaDB restored as it was, maintenance mode on;" \
    "config.php says dbtype '$(occ config:system:get dbtype)'" >&2
  exit 1
}
trap on_failure ERR
if [[ ${has_gpodder} == 1 ]]; then
  before=$(my -e "SELECT count(*) FROM ${GPODDER}")
  my -e "DROP TABLE IF EXISTS ${SIDE_TABLE};
         CREATE TABLE ${SIDE_TABLE} AS
           SELECT * FROM ${GPODDER} WHERE ${long};"
  aside=$(my -e "SELECT count(*) FROM ${SIDE_TABLE}")
  my -e "DELETE FROM ${GPODDER} WHERE ${long}"
  step "gpoddersync: ${before} rows, ${aside} over 500 characters set aside"
fi

# --- 5. convert -------------------------------------------------------
# Two things the converter cannot do on its own, both found in the
# rehearsal on 35.0.4:
#
# Foreign keys. It copies table by table in alphabetical order, and
# the Mail app's oc_mail_accounts references oc_mail_mailboxes, which
# comes later - so with the keys enforced the first account row fails
# (SQLSTATE 23503). `replica` skips the triggers that enforce them.
# Only a superuser can set it, and it applies to every new session of
# the account, which is every connection the converter opens.
pg_super "ALTER ROLE \"${PG_USER}\" SET session_replication_role = replica"
#
# An empty target. A failed attempt leaves tables behind, and the
# converter's own --clear-schema cannot drop them: it drops table by
# table without CASCADE and stops at the first one a foreign key
# points to. Everything in the database belongs to Nextcloud's
# account, and step 1 established that Nextcloud does not run on it.
pg_super "DROP OWNED BY \"${PG_USER}\""
#
# Sequences. After copying, PgSqlTools::resynchronizeDatabaseSequences
# moves every sequence past its column's highest value, finding the
# column by its `nextval(...)` default. Four core tables (oc_jobs,
# oc_previews, oc_preview_locations, oc_preview_versions) switched to
# ids made in PHP; their migrations drop the default but leave the
# sequence, so the lookup finds nothing and the converter fails at the
# very end with `SELECT setval('oc_jobs_id_seq', (SELECT MAX() FROM ))`.
# For the length of the run, the lookup skips a sequence no column
# uses - the fix upstream would make - and the file is put back
# byte for byte straight after.
cp -p "${PGTOOLS}" "${PGTOOLS_ORIG}"
python3 -I - "${PGTOOLS}" <<'PY'
import sys

path = sys.argv[1]
src = open(path).read()
needle = "$sequenceInfo = $result->fetchAssociative();\n"
guard = "if ($sequenceInfo === false) { $result->free(); continue; }\n"
if guard not in src:
  if src.count(needle) != 1:
    raise SystemExit(f"{path}: not the PgSqlTools.php this was written for")
  indent = src.split(needle)[0].rsplit("\n", 1)[1]
  open(path, "w").write(src.replace(needle, needle + indent + guard))
PY
#
# The password on stdin, which db:convert-type reads when --password
# is absent - all of stdin, untrimmed, so a trailing newline becomes
# part of the password and authentication fails. Hence printf '%s'.
#
# --no-interaction, because the converter asks "Continue with the
# conversion?" whenever MariaDB holds tables no app's schema names
# (removed apps' leftovers, and the set-aside table above), and that
# question would read the already-consumed stdin and answer no. It
# lists those tables first; they stay in MariaDB and in the dump.
#
printf '%s' "${NC_PG_PASSWORD}" |
  (cd "${NC_PATH}" && runuser -u www-data -- \
    php occ db:convert-type --no-interaction --all-apps \
    pgsql "${PG_USER}" "${PG_HOST}" "${PG_DATABASE}")
# The converter ends by turning maintenance mode off; back on until the
# gpoddersync rows are in.
occ maintenance:mode --on
cp -p "${PGTOOLS_ORIG}" "${PGTOOLS}"
cmp "${PGTOOLS_ORIG}" "${PGTOOLS}"
rm "${PGTOOLS_ORIG}"
pg_super "ALTER ROLE \"${PG_USER}\" RESET session_replication_role"
step "occ db:convert-type done, PgSqlTools.php restored"

# --- 6. widen, re-insert, sequence, count -----------------------------
MY_DATABASE=${MY_DATABASE} PREFIX=${PREFIX} GPODDER=${GPODDER} \
  SIDE_TABLE=${SIDE_TABLE} HAS_GPODDER=${has_gpodder} BEFORE=${before} \
  PG_HOST=${PG_HOST} PG_DATABASE=${PG_DATABASE} PG_USER=${PG_USER} \
  python3 -I - <<'PY'
import os

import MySQLdb
import psycopg2

e = os.environ
table, side = e["GPODDER"], e["SIDE_TABLE"]
my = MySQLdb.connect(
  unix_socket="/run/mysqld/mysqld.sock", db=e["MY_DATABASE"], charset="utf8mb4"
)
mc = my.cursor()
pg = psycopg2.connect(
  host=e["PG_HOST"],
  dbname=e["PG_DATABASE"],
  user=e["PG_USER"],
  password=e["NC_PG_PASSWORD"],
)
with pg, pg.cursor() as c:
  if e["HAS_GPODDER"] == "1":
    mc.execute(f"SELECT * FROM {side} ORDER BY id")
    columns = [d[0] for d in mc.description]
    rows = mc.fetchall()
    c.execute(
      f'ALTER TABLE "{table}"'
      " ALTER COLUMN podcast TYPE varchar(1000),"
      " ALTER COLUMN episode TYPE varchar(1000),"
      " ALTER COLUMN guid TYPE varchar(1000)"
    )
    names = ", ".join(f'"{n}"' for n in columns)
    marks = ", ".join(["%s"] * len(columns))
    c.executemany(f'INSERT INTO "{table}" ({names}) VALUES ({marks})', rows)
    c.execute(
      "SELECT setval(pg_get_serial_sequence(%s, 'id'),"
      f' (SELECT max(id) FROM "{table}"))',
      (table,),
    )
    print(f"gpoddersync: widened to 1000, {len(rows)} rows re-inserted")

  # Every table both databases have, row for row. MariaDB is unchanged
  # since the dump apart from the set-aside rows, which the gpoddersync
  # table is compared against instead.
  c.execute(
    "SELECT tablename FROM pg_tables"
    " WHERE schemaname = current_schema() AND tablename LIKE %s"
    " ORDER BY tablename",
    (e["PREFIX"].replace("_", "\\_") + "%",),
  )
  tables = [r[0] for r in c.fetchall()]
  mc.execute("SHOW TABLES")
  mine = {r[0] for r in mc.fetchall()}
  bad = []
  # oc_migrations is not copied: the converter builds it by running
  # today's migrations. MariaDB also remembers migrations of removed
  # apps and ones upstream has since deleted (60 rows on carcosa's
  # data), so PostgreSQL's must be a subset, not equal.
  migrations = e["PREFIX"] + "migrations"
  c.execute(f'SELECT app, version FROM "{migrations}"')
  pg_migrations = set(c.fetchall())
  mc.execute(f"SELECT app, version FROM `{migrations}`")
  my_migrations = set(mc.fetchall())
  if not pg_migrations <= my_migrations:
    bad.append(f"{migrations}: {sorted(pg_migrations - my_migrations)}")
  print(
    f"{migrations}: {len(my_migrations - pg_migrations)} MariaDB-only rows "
    f"({', '.join(sorted({a for a, _ in my_migrations - pg_migrations}))})"
  )
  for t in tables:
    if t == migrations:
      continue
    c.execute(f'SELECT count(*) FROM "{t}"')
    p = c.fetchone()[0]
    if t == table and e["HAS_GPODDER"] == "1":
      m = int(e["BEFORE"])
    elif t in mine:
      mc.execute(f"SELECT count(*) FROM `{t}`")
      m = mc.fetchone()[0]
    else:
      m = 0
    if p != m:
      bad.append(f"{t}: MariaDB {m}, PostgreSQL {p}")
  print(f"row counts compared over {len(tables)} tables")
  if bad:
    raise SystemExit("row counts differ:\n  " + "\n  ".join(bad))
PY
step "gpoddersync widened and re-inserted, every table's row count matches"
trap - ERR

# --- 7. back in service -----------------------------------------------
dbtype=$(occ config:system:get dbtype)
if [[ ${dbtype} != pgsql ]]; then
  echo "config.php says dbtype '${dbtype}', not pgsql - left in maintenance" >&2
  exit 1
fi
systemctl start notify_push
occ maintenance:mode --off
step "notify_push started, maintenance mode off"

# --- 8. optional indices ----------------------------------------------
# The converter builds the schema from the apps' migrations, which do
# not carry the indices apps add later through `db:add-missing-indices`
# (seven of the Mail app's in the rehearsal), so the admin overview
# reports them missing. Run after maintenance mode, since apps register
# those indices only when they are loaded, and maintenance mode loads
# none. Nextcloud is in service meanwhile.
occ db:add-missing-indices
step "missing indices added - now run playbooks/cloud.yml"
