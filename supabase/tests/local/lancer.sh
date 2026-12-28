#!/usr/bin/env bash
# Teste le schéma sur un Postgres jetable. Usage : lancer.sh [fichier.sql à ajouter après les migrations]
#   NEUF=1      imite un projet Supabase neuf, sans partition temps réel     PARTITION=1  la partition du jour existe
#   MIGRATIONS=1  s'arrête à la première migration      TESTS=fichier  autre fichier de tests
set -euo pipefail
R="$(cd "$(dirname "$0")/../.." && pwd)"; B="$(ls -d /usr/lib/postgresql/*/bin | tail -1)"; D="$(mktemp -d)"; P=$((20000 + RANDOM % 20000))
U=""; if [ "$(id -u)" = 0 ]; then chown postgres "$D"; U="runuser -u postgres --"; fi
trap '$U "$B/pg_ctl" -D "$D/d" -m immediate stop >/dev/null 2>&1; rm -rf "$D"' EXIT
$U "$B/initdb" -D "$D/d" -U chef -A trust -E UTF8 --locale=C.UTF-8 >/dev/null; $U "$B/pg_ctl" -D "$D/d" -o "-p $P -k $D" -w start >/dev/null
export PGOPTIONS="-c client_min_messages=${NIVEAU:-error}"
q() { psql -h "$D" -p "$P" -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
q -U chef -f "$R/tests/local/faux_supabase.sql"
[ -n "${NEUF:-}" ] && { q -U chef -f "$R/tests/local/projet_neuf.sql"; q -U chef -c "alter function public.rls_auto_enable() owner to proprietaire"; }
[ -n "${PARTITION:-}" ] && q -U chef -c "do \$\$ declare j date := (now() at time zone 'utc')::date; begin execute format('create table realtime.%I partition of realtime.messages for values from (%L) to (%L)', 'messages_' || to_char(j, 'YYYY_MM_DD'), j, j + 1); end \$\$"
n=0; for f in "$R"/migrations/*.sql; do n=$((n+1)); [ -n "${MIGRATIONS:-}" ] && [ "$n" -gt "$MIGRATIONS" ] && break; q -U proprietaire -At -F ' | ' -f "$f"; done
[ $# -gt 0 ] && q -U proprietaire -At -F ' | ' -f "$1"
q -U proprietaire -At -F ' | ' -f "${TESTS:-$R/tests/securite.sql}" | tail -n "${LIGNES:-40}" | grep -vE '^$'
