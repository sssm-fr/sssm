#!/usr/bin/env bash
# Teste le schéma sur un Postgres jetable. Usage : supabase/tests/local/lancer.sh [fichier.sql à ajouter après le schéma]
set -euo pipefail
R="$(cd "$(dirname "$0")/../.." && pwd)"; B="$(ls -d /usr/lib/postgresql/*/bin | tail -1)"; D="$(mktemp -d)"; P=$((20000 + RANDOM % 20000))
U=""; if [ "$(id -u)" = 0 ]; then chown postgres "$D"; U="runuser -u postgres --"; fi
trap '$U "$B/pg_ctl" -D "$D/d" -m immediate stop >/dev/null 2>&1; rm -rf "$D"' EXIT
$U "$B/initdb" -D "$D/d" -U chef -A trust -E UTF8 --locale=C.UTF-8 >/dev/null; $U "$B/pg_ctl" -D "$D/d" -o "-p $P -k $D" -w start >/dev/null
q() { psql -h "$D" -p "$P" -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
q -U chef -f "$R/tests/local/faux_supabase.sql"
q -U proprietaire -f "$R"/migrations/*.sql
[ $# -gt 0 ] && q -U proprietaire -f "$1"
q -U proprietaire -o /dev/null -c 'select 1'
q -U proprietaire -At -F ' | ' -f "$R/tests/securite.sql" | tail -n "${LIGNES:-40}" | grep -vE '^$'
