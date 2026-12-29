#!/usr/bin/env bash
# Démarre Postgres jetable + serveur, puis exécute un essai. Usage : lancer.sh parcours.py
set -euo pipefail
I="$(cd "$(dirname "$0")" && pwd)"; R="$(cd "$I/../.." && pwd)"; B="$(ls -d /usr/lib/postgresql/*/bin | tail -1)"; D="$(mktemp -d)"; P=$((20000 + RANDOM % 20000))
U=""; if [ "$(id -u)" = 0 ]; then chown postgres "$D"; U="runuser -u postgres --"; fi
trap 'kill ${S:-0} 2>/dev/null; $U "$B/pg_ctl" -D "$D/d" -m immediate stop >/dev/null 2>&1; rm -rf "$D"' EXIT
$U "$B/initdb" -D "$D/d" -U chef -A trust -E UTF8 --locale=C.UTF-8 >/dev/null; $U "$B/pg_ctl" -D "$D/d" -o "-p $P -k $D" -w start >/dev/null
q() { psql -h "$D" -p "$P" -d postgres -v ON_ERROR_STOP=1 -q "$@"; }
q -U chef -f "$R/tests/local/faux_supabase.sql"; for f in "$R"/migrations/*.sql; do [ -n "${SANS_PHOTOS:-}" ] && [[ "$f" == *photos* ]] && continue; q -U proprietaire -o /dev/null -f "$f"; done
q -U proprietaire -c "create function realtime.annonce() returns trigger language plpgsql security definer as \$\$ begin if new.payload is not null then perform pg_notify('banc', json_build_object('topic', new.topic, 'event', new.event, 'payload', new.payload)::text); end if; return new; end \$\$; create trigger annonce after insert on realtime.messages for each row execute function realtime.annonce();"
. "$R/tests/local/outils_api.sh"; q -U chef -c "alter role proprietaire set session_preload_libraries = 'safeupdate'" # même protection que l'API de Supabase
[ -d "$I/node_modules" ] || (cd "$I" && npm i --no-audit --no-fund >/dev/null 2>&1)
CAPTCHA=1 node "$I/serveur.mjs" "postgres://proprietaire@localhost:$P/postgres" 8787 "$(dirname "$R")" & S=$!; sleep 2
python3 "$1"
