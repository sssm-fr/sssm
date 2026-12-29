#!/usr/bin/env bash
# Teste le schéma sur un Postgres jetable. Usage : lancer.sh [fichier.sql à ajouter après les migrations]
#   NEUF=1      imite un projet Supabase neuf, sans partition temps réel     PARTITION=1  la partition du jour existe
#   Les tests tournent sous la protection safeupdate, comme l'API de Supabase. SANS_PROTECTION=1 la retire (éditeur SQL).
#   API=fichier.py  lance en plus ce scénario à travers un vrai PostgREST
#   MIGRATIONS=1  s'arrête à la première migration      TESTS=fichier  autre fichier de tests
set -euo pipefail
R="$(cd "$(dirname "$0")/../.." && pwd)"; . "$R/tests/local/outils_api.sh"; B="$(ls -d /usr/lib/postgresql/*/bin | tail -1)"; D="$(mktemp -d)"; P=$((20000 + RANDOM % 20000))
U=""; if [ "$(id -u)" = 0 ]; then chown postgres "$D"; U="runuser -u postgres --"; fi
trap '[ -n "${S:-}" ] && kill "$S" 2>/dev/null; $U "$B/pg_ctl" -D "$D/d" -m immediate stop >/dev/null 2>&1; rm -rf "$D"' EXIT
$U "$B/initdb" -D "$D/d" -U chef -A trust -E UTF8 --locale=C.UTF-8 >/dev/null; $U "$B/pg_ctl" -D "$D/d" -o "-p $P -k $D" -w start >/dev/null
export PGOPTIONS="-c client_min_messages=${NIVEAU:-error}"
q() { psql -h "$D" -p "$P" -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
q -U chef -f "$R/tests/local/faux_supabase.sql"
q -U chef -f "$R/tests/local/api_reelle.sql"
[ -n "${NEUF:-}" ] && { q -U chef -f "$R/tests/local/projet_neuf.sql"; q -U chef -c "alter function public.rls_auto_enable() owner to proprietaire"; }
[ -n "${PARTITION:-}" ] && q -U chef -c "do \$\$ declare j date := (now() at time zone 'utc')::date; begin execute format('create table realtime.%I partition of realtime.messages for values from (%L) to (%L)', 'messages_' || to_char(j, 'YYYY_MM_DD'), j, j + 1); end \$\$"
# WINDOWS=1 : chaque fichier arrive avec des fins de ligne Windows, comme depuis l'éditeur SQL de Supabase ouvert sous Windows (2 : sauf le fichier de tests)
envoi() { if [ -n "${WINDOWS:-}" ] && [ -f "$1" ]; then mkdir -p "$D/w"; local s="$D/w/$RANDOM-$(basename "$1")"; sed 's/\r$//; s/$/\r/' "$1" > "$s"; chmod 644 "$s"; echo "$s"; else echo "$1"; fi; }
n=0; for f in "$R"/migrations/*.sql; do n=$((n+1)); [ -n "${MIGRATIONS:-}" ] && [ "$n" -gt "$MIGRATIONS" ] && break; q -U proprietaire -At -F ' | ' -f "$(envoi "$f")"; done
[ $# -gt 0 ] && q -U proprietaire -At -F ' | ' -f "$(envoi "$1")"
if [ -n "${API:-}" ]; then
  export JETON=essai-local-uniquement-0123456789abcdef PORT=$((P + 1)) BASE="host=$D port=$P dbname=postgres user=proprietaire"
  PGOPTIONS= PGRST_DB_URI="postgres://authenticator@/postgres?host=$D&port=$P" PGRST_DB_SCHEMAS=public PGRST_DB_ANON_ROLE=anon PGRST_JWT_SECRET=$JETON PGRST_SERVER_PORT=$PORT PGRST_LOG_LEVEL=crit "$O/postgrest" >/dev/null 2>&1 & S=$!
  python3 "$API"; exit $?
fi
[ -z "${SANS_PROTECTION:-}" ] && q -U chef -c "alter role proprietaire set session_preload_libraries = 'safeupdate'"
q -U proprietaire -At -F ' | ' -f "$([ "${WINDOWS:-}" = 2 ] && WINDOWS=; envoi "${TESTS:-$R/tests/securite.sql}")" | tail -n "${LIGNES:-40}" | grep -vE '^$'
